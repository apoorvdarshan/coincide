import CryptoKit
import Foundation

/// Identifiers shared by the Mail extension and the manual scanner. Never count a rescan as new mail.
public enum MailIdentity {
    static func digest(_ fields: [String]) -> String {
        let data = Data(fields.map { "\($0.utf8.count):\($0)" }.joined().utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func key(_ mail: EmailMessage) -> String? {
        let id = Corrections.normalizedMessageID(mail.headers["message-id"] ?? "")
        guard !id.isEmpty else { return nil }
        return digest([id, mail.senderAddress, recipient(mail)])
    }

    static func recipient(_ mail: EmailMessage) -> String {
        SenderRules.bareAddress(mail.headers["delivered-to"] ?? mail.to.first ?? "")
    }
}

public struct MailingList: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let sender: String
    public let recipient: String
    public let listID: String
    public let messageID: String
    public let received: Date
    public let endpoint: URL?
    public var firstSeen: Date
    public var count = 1
    public var protected = false
    public var lastAttempt: Attempt?

    public struct Attempt: Codable, Equatable, Sendable {
        public let date: Date
        public let outcome: String
        public let accepted: Bool
    }

    public var canRequest: Bool {
        endpoint != nil && !protected && lastAttempt?.accepted != true && lastAttempt?.outcome != "Pending"
    }

    public init?(mail: EmailMessage, received: Date, verdict: VerdictKind?) {
        let headers = mail.headers
        let list = headers["list-id"] ?? ""
        let unsubscribe = headers["list-unsubscribe"] ?? ""
        guard !list.isEmpty || !unsubscribe.isEmpty || headers["precedence"]?.lowercased() == "list",
              !mail.senderAddress.isEmpty else { return nil }
        listID = String((list.split(separator: "<").last.map(String.init) ?? "")
            .trimmingCharacters(in: CharacterSet(charactersIn: " >\t")).lowercased().prefix(320))
        recipient = MailIdentity.recipient(mail)
        id = MailIdentity.digest([mail.senderAddress, recipient, listID])
        sender = mail.from
        messageID = (headers["message-id"] ?? "").trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "<>")))
        self.received = received
        firstSeen = received
        endpoint = verdict == .phishing || verdict == .scam ? nil : Self.oneClick(mail)
    }

    /// Only offer a direct request for a single first-party HTTPS destination with one-click
    /// headers and passing delivery checks. Headers are hints, never authority to make a request.
    private static func oneClick(_ mail: EmailMessage) -> URL? {
        let domain = EmailSignals.domain(of: mail.from)
        let auth = mail.headers["authentication-results"]?.lowercased() ?? ""
        guard !EmailSignals.freeMail.contains(domain),
              mail.headers["list-unsubscribe-post"]?.lowercased() == "list-unsubscribe=one-click",
              let field = mail.headers["list-unsubscribe"], field.utf8.count <= 8192,
              auth.range(of: #"(?:^|[;\s])dkim=pass(?:\s|;|$)"#, options: .regularExpression) != nil,
              auth.range(of: #"(?:^|[;\s])dmarc=pass(?:\s|;|$)"#, options: .regularExpression) != nil,
              EmailSignals.authentication(mail)?.isTrustworthy == true else { return nil }

        let urls = field.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.lowercased().hasPrefix("<mailto:") }
        guard urls.count == 1, let part = urls.first, part.hasPrefix("<https://"), part.hasSuffix(">"),
              let url = URL(string: String(part.dropFirst().dropLast()), encodingInvalidCharacters: false),
              isFirstParty(url, domain: domain) else { return nil }
        return url
    }

    private static func isFirstParty(_ url: URL, domain: String) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil, url.port == nil,
              url.fragment == nil, let host = url.host?.lowercased(),
              host == domain || host.hasSuffix("." + domain),
              domain.contains("."), let suffix = host.components(separatedBy: ".").last,
              !["local","localhost","internal","lan","home","arpa","test","invalid","onion"].contains(suffix),
              suffix.range(of: "^[a-z]{2,63}$", options: .regularExpression) != nil else { return false }
        return host.components(separatedBy: ".").allSatisfy {
            !$0.hasPrefix("xn--") && $0.range(of: "^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", options: .regularExpression) != nil
        }
    }

    /// Called only for the destinations shown in the user's confirmation sheet.
    public func unsubscribeRequest() -> URLRequest? {
        guard canRequest, let endpoint, Self.isFirstParty(endpoint, domain: EmailSignals.domain(of: sender)) else { return nil }
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("List-Unsubscribe=One-Click".utf8)
        return request
    }
}
