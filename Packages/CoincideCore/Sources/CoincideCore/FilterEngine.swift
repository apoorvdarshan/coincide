import Foundation

public enum Outcome: Equatable, Sendable {
    case keep
    case moveToJunk
    case flag
}

public struct Decision: Sendable {
    public var outcome: Outcome
    public var entry: HistoryEntry
}

public enum ClassifierFactory {
    public static func make(for settings: Settings, keys: any KeyProviding,
                            http: any HTTPClient = URLSessionHTTPClient()) -> any SpamClassifier {
        switch settings.provider {
        case .appleIntelligence: return AppleIntelligenceClassifier()
        case .openAICompatible: return OpenAICompatibleClassifier(http: http, keys: keys)
        case .anthropic: return AnthropicClassifier(http: http, keys: keys)
        }
    }

    public static func sourceName(for settings: Settings) -> String {
        switch settings.provider {
        case .appleIntelligence: return "Apple Intelligence"
        default: return settings.model.isEmpty ? ProviderPreset.matching(settings).name : settings.model
        }
    }
}

/// Decides what to do with one email: the sender lists first, then the model.
/// Any failure keeps the email in the Inbox.
public struct FilterEngine: Sendable {
    let settings: Settings
    let classifier: any SpamClassifier
    let timeout: Double

    public init(settings: Settings, classifier: any SpamClassifier, timeout: Double = 45) {
        self.settings = settings
        self.classifier = classifier
        self.timeout = timeout
    }

    func unwantedOutcome() -> (Outcome, ActionTaken) {
        settings.mode == .moveToJunk ? (.moveToJunk, .movedToJunk) : (.flag, .flagged)
    }

    public func evaluate(_ email: EmailMessage) async -> Decision {
        func entry(_ verdict: VerdictKind?, _ reason: String, _ action: ActionTaken, _ source: String, _ seconds: Double = 0) -> HistoryEntry {
            HistoryEntry(sender: email.from, subject: email.subject, verdict: verdict, reason: reason,
                         action: action, source: source, seconds: seconds)
        }
        guard settings.enabled else {
            return Decision(outcome: .keep, entry: entry(nil, "Filtering is paused.", .skipped, "Coincide"))
        }
        switch SenderRules.match(sender: email.from, never: settings.neverSpam, always: settings.alwaysSpam) {
        case .never:
            return Decision(outcome: .keep, entry: entry(.legitimate, "Sender is on your Never Spam list.", .kept, "Never Spam"))
        case .always:
            let (outcome, action) = unwantedOutcome()
            return Decision(outcome: outcome, entry: entry(.spam, "Sender is on your Always Spam list.", action, "Always Spam"))
        case nil:
            break
        }
        let source = ClassifierFactory.sourceName(for: settings)
        let started = Date()
        do {
            let classifier = classifier
            let settings = settings
            let verdict = try await withTimeout(seconds: timeout) {
                try await classifier.classify(email, settings: settings)
            }
            let seconds = Date().timeIntervalSince(started)
            if verdict.isUnwanted {
                let (outcome, action) = unwantedOutcome()
                return Decision(outcome: outcome, entry: entry(verdict.kind, verdict.reason, action, source, seconds))
            }
            return Decision(outcome: .keep, entry: entry(.legitimate, verdict.reason, .kept, source, seconds))
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return Decision(outcome: .keep, entry: entry(nil, message, .failed, source, Date().timeIntervalSince(started)))
        }
    }
}

func withTimeout<T: Sendable>(seconds: Double, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw FilterError.timedOut
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}
