import Foundation

/// Checks done in code and handed to the model as facts, so it does not have to work them out or guess.
public enum EmailSignals {
    static let brands = [
        "paypal", "apple", "icloud", "microsoft", "outlook", "office365", "google", "gmail", "amazon", "netflix",
        "facebook", "instagram", "meta", "whatsapp", "linkedin", "twitter", "github", "stripe", "coinbase", "binance",
        "metamask", "dhl", "fedex", "ups", "usps", "docusign", "dropbox", "adobe", "zoom", "slack", "chase",
        "wells fargo", "bank of america", "hsbc", "citibank", "american express", "visa", "mastercard", "irs",
        "spotify", "ebay", "walmart", "shopify", "wise", "revolut", "venmo", "cash app", "norton", "mcafee",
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

        if !senderDomain.isEmpty {
            if let brand = brands.first(where: { name.contains($0) }),
               !senderDomain.replacingOccurrences(of: "-", with: "").contains(brand.replacingOccurrences(of: " ", with: "")) {
                facts.append("The sender's name mentions \"\(brand)\" but the address is at \(senderDomain), which is not that company's domain.")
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

        if let auth = email.headers["authentication-results"]?.lowercased() {
            let failed = ["spf", "dkim", "dmarc"].filter { auth.contains("\($0)=fail") || auth.contains("\($0)=softfail") }
            let passed = ["spf", "dkim", "dmarc"].filter { auth.contains("\($0)=pass") }
            if !failed.isEmpty {
                facts.append("Sender checks failed: \(failed.joined(separator: ", ").uppercased()). The sender may be forged.")
            } else if passed.count == 3 {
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
        let saysReply = email.subject.lowercased().hasPrefix("re:")
        if isReply {
            facts.append("This is a real reply inside an existing email thread, so the person very likely wrote to this sender first.")
        } else if saysReply, email.headers["message-id"] != nil {
            facts.append("The subject starts with \"Re:\" but the email is not a reply to anything, a common trick to look like a conversation.")
        }

        if email.headers["list-unsubscribe"] != nil {
            facts.append("Has an unsubscribe header, so it was sent in bulk.")
        }
        return facts
    }
}
