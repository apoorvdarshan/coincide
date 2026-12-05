import Foundation

/// One email, reduced to what a classifier needs.
public struct EmailMessage: Sendable, Equatable {
    public var from: String
    public var to: [String]
    public var subject: String
    /// Selected headers, lowercased names.
    public var headers: [String: String]
    /// Plain text body. Empty when only headers are available or allowed.
    public var body: String

    public init(from: String, to: [String] = [], subject: String, headers: [String: String] = [:], body: String = "") {
        self.from = from
        self.to = to
        self.subject = subject
        self.headers = headers
        self.body = body
    }

    /// The bare address from a From value such as `Name <a@b.com>`.
    public var senderAddress: String {
        SenderRules.bareAddress(from)
    }
}

public enum VerdictKind: String, Codable, Sendable, CaseIterable {
    case legitimate
    /// Bulk junk.
    case spam
    /// An unsolicited sales or outreach message from a stranger.
    case coldPitch = "cold_pitch"
    /// An attempt to trick the person out of money or data.
    case scam
    /// Impersonation to steal sign-in details or deliver something malicious.
    case phishing
}

public struct Verdict: Codable, Sendable, Equatable {
    public var kind: VerdictKind
    public var reason: String

    public init(kind: VerdictKind, reason: String) {
        self.kind = kind
        self.reason = reason
    }

    public var isUnwanted: Bool { kind != .legitimate }
}

public enum FilterError: Error, LocalizedError, Equatable {
    case notConfigured(String)
    case insecureURL(String)
    case http(status: Int, message: String)
    case badResponse(String)
    case modelUnavailable(String)
    case timedOut
    case bothFailed(main: String, fallback: String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured(let what): return "Not set up: \(what)"
        case .insecureURL(let url): return "\(url) must use https. Plain http is allowed only for this Mac and .local names."
        case .http(let status, let message): return "The model server answered HTTP \(status). \(message)"
        case .badResponse(let why): return "The model's answer could not be read: \(why)"
        case .modelUnavailable(let why): return "The model is not available: \(why)"
        case .timedOut: return "The model took too long to answer."
        case .bothFailed(let main, let fallback): return "\(main) The fallback model also failed: \(fallback)"
        }
    }
}

/// Something that decides whether one email is unwanted.
public protocol SpamClassifier: Sendable {
    func classify(_ email: EmailMessage, settings: Settings) async throws -> Verdict
}
