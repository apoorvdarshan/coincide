import Foundation
import FoundationModels

@Generable
enum GeneratedKind {
    case legitimate
    case spam
    case coldPitch
    case scam
    case phishing
}

@Generable
struct GeneratedVerdict {
    @Guide(description: "The classification of the email")
    var verdict: GeneratedKind
    @Guide(description: "One short sentence explaining why")
    var reason: String
}

/// Apple's on-device model. No email leaves the Mac.
public struct AppleIntelligenceClassifier: SpamClassifier {
    public init() {}

    /// Nil when the model can be used, otherwise why it can't.
    public static var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return "this Mac does not support Apple Intelligence"
            case .appleIntelligenceNotEnabled: return "Apple Intelligence is turned off in System Settings"
            case .modelNotReady: return "the model is still downloading"
            @unknown default: return "Apple Intelligence is not available"
            }
        @unknown default:
            return "Apple Intelligence is not available"
        }
    }

    public func classify(_ email: EmailMessage, settings: Settings) async throws -> Verdict {
        if let reason = Self.unavailableReason { throw FilterError.modelUnavailable(reason) }
        // The on-device model reads only a few pages, so the text is cut shorter than for a server.
        let limit = min(Prompt.bodyLimit(for: settings), 3000)
        do {
            return try await ask(email, settings: settings, bodyLimit: limit)
        } catch let error as LanguageModelSession.GenerationError {
            if case .exceededContextWindowSize = error, limit > 600 {
                return try await ask(email, settings: settings, bodyLimit: 600)
            }
            if case .guardrailViolation = error {
                throw FilterError.modelUnavailable("Apple Intelligence declined to read this email")
            }
            throw FilterError.modelUnavailable(error.localizedDescription)
        }
    }

    private func ask(_ email: EmailMessage, settings: Settings, bodyLimit: Int) async throws -> Verdict {
        let session = LanguageModelSession(instructions: Prompt.instructions(for: settings, wantJSON: false))
        let response = try await session.respond(
            to: Prompt.emailText(email, bodyLimit: bodyLimit),
            generating: GeneratedVerdict.self
        )
        let kind: VerdictKind
        switch response.content.verdict {
        case .legitimate: kind = .legitimate
        case .spam: kind = .spam
        case .coldPitch: kind = .coldPitch
        case .scam: kind = .scam
        case .phishing: kind = .phishing
        }
        return Verdict(kind: kind, reason: String(response.content.reason.prefix(300)))
    }
}
