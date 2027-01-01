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
        return try await Self.shorteningIfNeeded(limit) { try await ask(email, settings: settings, bodyLimit: $0) }
    }

    /// Asks once more with less text when the email does not fit in the model.
    static func shorteningIfNeeded(_ limit: Int, _ ask: (Int) async throws -> Verdict) async throws -> Verdict {
        do {
            do {
                return try await ask(limit)
            } catch where limit > 600 && isTooLong(error) {
                return try await ask(600)
            }
        } catch {
            throw readable(error)
        }
    }

    // macOS 27 throws LanguageModelError where macOS 26 throws GenerationError. Xcode 26 does not know the new one.
    private static func isTooLong(_ error: Error) -> Bool {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), case .contextSizeExceeded? = error as? LanguageModelError { return true }
        #endif
        if case .exceededContextWindowSize? = error as? LanguageModelSession.GenerationError { return true }
        return false
    }

    private static func readable(_ error: Error) -> Error {
        let declined = FilterError.modelUnavailable("Apple Intelligence declined to read this email")
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), let error = error as? LanguageModelError {
            if case .guardrailViolation = error { return declined }
            return FilterError.modelUnavailable(error.localizedDescription)
        }
        #endif
        guard let error = error as? LanguageModelSession.GenerationError else { return error }
        if case .guardrailViolation = error { return declined }
        return FilterError.modelUnavailable(error.localizedDescription)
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
