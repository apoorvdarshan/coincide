import Foundation

/// Checks done in code and handed to the model as facts, so it does not have to work them out or guess.
public enum EmailSignals {
    static let brands = [
        "paypal", "apple", "icloud", "microsoft", "outlook", "office365", "google", "gmail", "amazon", "netflix",
        "facebook", "instagram", "meta", "whatsapp", "linkedin", "twitter", "github", "stripe", "coinbase", "binance",
        "metamask", "dhl", "fedex", "ups", "usps", "docusign", "dropbox", "adobe", "zoom", "slack", "chase",
        "wells fargo", "bank of america", "hsbc", "citibank", "american express", "visa", "mastercard", "irs",
        "spotify", "ebay", "walmart", "shopify", "wise", "revolut", "venmo", "cash app", "norton", "mcafee",
        "openai", "anthropic", "gitlab", "notion", "figma", "vercel", "cloudflare", "discord", "atlassian", "upwork",
    ]

    static let freeMail: Set<String> = [
        "gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com", "yahoo.com", "ymail.com",
        "aol.com", "icloud.com", "me.com", "proton.me", "protonmail.com", "gmx.com", "mail.com", "zoho.com", "yandex.com",
    ]

    static func domain(of address: String) -> String {
        let bare = SenderRules.bareAddress(address)
        guard let at = bare.lastIndex(of: "@") else { return "" }
        return String(bare[bare.index(after: at)...])
    }

    /// The last two labels of a host, good enough to tell two senders apart.
    static func site(_ host: String) -> String {
        let labels = host.lowercased().split(separator: ".")
        let twoPart: Set<String> = ["co", "com", "org", "net", "ac", "gov", "edu"]
        if labels.count >= 3, labels.last!.count == 2, twoPart.contains(String(labels[labels.count - 2])) {
            return labels.suffix(3).joined(separator: ".")
        }
        return labels.suffix(2).joined(separator: ".")
    }

    /// The registrable name of a host: `tm.openai.com` and `openai.com` both give `openai`.
    /// Used to tell a company's own domain from a look-alike such as `paypal-security.com`.
    static func brandLabel(_ host: String) -> String {
        site(host).split(separator: ".").first.map(String.init) ?? ""
    }

    /// The best-known company named in a display name, matched on whole words, so that
    /// "Verceltics" does not read as "vercel" and "Applebee's" does not read as "apple".
    static func mentionedBrand(in name: String) -> String? {
        let words = name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        return brands.first { brand in
            let parts = brand.split(separator: " ").map(String.init)
            guard parts.count <= words.count else { return false }
            return (0...(words.count - parts.count)).contains { start in
                Array(words[start..<(start + parts.count)]) == parts
            }
        }
    }

    /// What the sending domain's own checks say about this message.
    struct Authentication: Equatable {
        var passed: [String] = []
        var failed: [String] = []

        /// Nothing failed and something passed, so the sender really is who the address says.
        var isTrustworthy: Bool { failed.isEmpty && !passed.isEmpty }

        /// Only DMARC failed while SPF or DKIM still passed. That is how forwarded mail and
        /// mailing services normally look, so it is much weaker evidence than a failed SPF or DKIM.
        var isAlignmentOnly: Bool { failed == ["dmarc"] && !passed.isEmpty }
    }

    static func authentication(_ email: EmailMessage) -> Authentication? {
        let auth = email.headers["authentication-results"]?.lowercased()
        let checks = ["spf", "dkim", "dmarc"]
        var result = Authentication(
            passed: checks.filter { auth?.contains("\($0)=pass") == true },
            failed: checks.filter { auth?.contains("\($0)=fail") == true || auth?.contains("\($0)=softfail") == true }
        )
        // Some servers report SPF only here. A pass is not counted, because the sender can add this header too.
        let spf = email.headers["received-spf"]?.lowercased().trimmingCharacters(in: .whitespaces) ?? ""
        if auth?.contains("spf=") != true, spf.hasPrefix("fail") || spf.hasPrefix("softfail") { result.failed.insert("spf", at: 0) }
        return auth == nil && result.failed.isEmpty ? nil : result
    }

    /// Says it can be unsubscribed from, in a header or in the text.
    static func looksBulk(_ email: EmailMessage) -> Bool {
        if email.headers["list-unsubscribe"] != nil || email.headers["precedence"]?.lowercased() == "bulk" { return true }
        let body = email.body.lowercased()
        return ["unsubscribe", "abmelden", "abbestellen", "désabonner", "desabonner", "darse de baja", "disiscriviti", "afmelden"]
            .contains { body.contains($0) }
    }

    /// Whether the receiving server confirmed that the address in From is real: DMARC passed, or DKIM passed
    /// for the sender's own domain. SPF alone is not enough, because it can pass for a different domain.
    static func isVerifiedSender(_ email: EmailMessage) -> Bool {
        let sender = site(domain(of: email.from))
        guard !sender.isEmpty, var header = email.headers["authentication-results"]?.lowercased() else { return false }
        // Comments can quote text the sender chose, so they never count as results.
        while let comment = header.range(of: "\\([^()]*\\)", options: .regularExpression) {
            header.replaceSubrange(comment, with: " ")
        }
        func value(_ name: String, in result: String) -> String? {
            guard let range = result.range(of: "(?<=\\s\(NSRegularExpression.escapedPattern(for: name))=)[^\\s,]+", options: .regularExpression) else { return nil }
            return result[range].trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }
        let results = header.split(separator: ";").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        func outcomes(_ method: String) -> [(outcome: String, result: String)] {
            results.filter { $0.hasPrefix(method + "=") }.map {
                (String($0.dropFirst(method.count + 1).prefix { $0.isLetter }), $0)
            }
        }
        let dmarc = outcomes("dmarc")
        if dmarc.contains(where: { $0.outcome == "fail" }) { return false }
        if !dmarc.isEmpty, dmarc.allSatisfy({ $0.outcome == "pass" && value("header.from", in: $0.result).map(site) ?? sender == sender }) {
            return true
        }
        return outcomes("dkim").contains { outcome, result in
            guard outcome == "pass", let signer = value("header.d", in: result) ?? value("header.i", in: result) else { return false }
            return site(signer.split(separator: "@").last.map(String.init) ?? "") == sender
        }
    }

    static func displayName(_ from: String) -> String {
        guard let open = from.lastIndex(of: "<") else { return "" }
        return from[..<open].trimmingCharacters(in: CharacterSet(charactersIn: " \"'")).lowercased()
    }

    static func linkHosts(in body: String) -> [String] {
        var hosts: [String] = []
        let patterns = ["\\[link: ([^\\]\\s]+)\\]", "https?://([^/\\s\"'<>\\])]+)"]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                guard let range = Range(match.range(at: 1), in: body) else { continue }
                var host = body[range].lowercased()
                if let at = host.lastIndex(of: "@") { host = String(host[host.index(after: at)...]) }
                if let colon = host.firstIndex(of: ":") { host = String(host[..<colon]) }
                host = host.trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
                if host.contains("."), !hosts.contains(host) { hosts.append(host) }
            }
        }
        return hosts
    }

    public static func describe(_ email: EmailMessage) -> [String] {
        var facts: [String] = []
        let senderDomain = domain(of: email.from)
        let senderSite = site(senderDomain)
        let name = displayName(email.from)
        let auth = authentication(email)

        if !senderDomain.isEmpty {
            if let brand = mentionedBrand(in: name) {
                // The company's own domain, not a look-alike: brandLabel("tm.openai.com") is "openai",
                // while a registered look-alike such as "paypal-security.com" gives "paypal-security".
                let ownsDomain = brandLabel(senderDomain) == brand.replacingOccurrences(of: " ", with: "")
                if !ownsDomain {
                    facts.append("The sender's name mentions \"\(brand)\" but the address is at \(senderDomain), which is not that company's domain.")
                } else if auth?.isTrustworthy == true {
                    facts.append("This really is \(brand): the address is on the company's own domain (\(senderDomain)) and the sender checks pass, so it is not an impersonation.")
                }
            }
            if freeMail.contains(senderDomain) {
                facts.append("Sent from a free personal mail address (\(senderDomain)).")
            }
            if senderDomain.contains("xn--") {
                facts.append("The sender's domain uses look-alike international characters.")
            }
        }

        if let replyTo = email.headers["reply-to"] {
            let replySite = site(domain(of: replyTo))
            if !replySite.isEmpty, !senderSite.isEmpty, replySite != senderSite {
                facts.append("Replies go to a different domain (\(replySite)) than the sender's (\(senderSite)).")
            }
        }

        if let auth {
            if auth.isAlignmentOnly {
                // Forwarding and mailing services break DMARC alignment for real senders every day,
                // so this on its own is not a reason to call the mail forged.
                facts.append("DMARC did not line up, but \(auth.passed.joined(separator: " and ").uppercased()) passed. "
                    + "That is normal for forwarded mail and mailing services, and is weak evidence of forgery on its own.")
            } else if !auth.failed.isEmpty {
                facts.append("Sender checks failed: \(auth.failed.joined(separator: ", ").uppercased()). The sender may be forged.")
            } else if auth.passed.count == 3 {
                facts.append("SPF, DKIM and DMARC all pass, so the mail really comes from \(senderSite).")
            }
        }

        let hosts = linkHosts(in: email.body)
        if !hosts.isEmpty {
            let elsewhere = hosts.filter { site($0) != senderSite }
            if !senderSite.isEmpty, !elsewhere.isEmpty {
                facts.append("Links lead to other sites than the sender's: \(elsewhere.prefix(5).joined(separator: ", ")).")
            } else {
                facts.append("Links lead to the sender's own site.")
            }
            if hosts.contains(where: { $0.contains("xn--") || $0.allSatisfy { $0.isNumber || $0 == "." } }) {
                facts.append("A link uses a raw number address or look-alike characters.")
            }
        }

        let isReply = !(email.headers["in-reply-to"] ?? "").isEmpty || !(email.headers["references"] ?? "").isEmpty
        let isBulk = email.headers["list-unsubscribe"] != nil
        let saysReply = email.subject.lowercased().hasPrefix("re:")
        // A real thread plus an unsubscribe header is how a code host, forum or issue tracker
        // relays somebody else's comment. The words are the commenter's; the person chose to
        // follow the thread, so the message itself is one they asked for.
        if isReply, isBulk {
            facts.append("This is a notification from \(senderSite) about a thread the person takes part in, and the words below were written by somebody else, not by \(senderSite). "
                + "The person chose to follow this thread, so judge whether they deal with \(senderSite), not what the forwarded words are selling.")
        } else if isReply {
            facts.append("This is a real reply inside an existing email thread, so the person very likely wrote to this sender first.")
        } else if saysReply, email.headers["message-id"] != nil {
            facts.append("The subject starts with \"Re:\" but the email is not a reply to anything, a common trick to look like a conversation.")
        }

        if !isReply, looksBulk(email), let auth, auth.passed.isEmpty, auth.failed.contains(where: { $0 != "dmarc" }) {
            facts.append("This is bulk mail and no sender check passed. Real newsletters and shops normally pass, so nothing shows that the person knows this sender or signed up. "
                + "Answer spam unless the message itself proves otherwise.")
        }

        if isBulk, !isReply {
            facts.append("Has an unsubscribe header, so it was sent in bulk.")
        }
        return facts
    }
}
