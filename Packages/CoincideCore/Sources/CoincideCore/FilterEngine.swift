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
                            http: any HTTPClient = URLSessionHTTPClient(),
                            bridgeDirectory: URL = SharedGroup.directory()) -> any SpamClassifier {
        switch settings.provider {
        case .cli: return CLIBridgeClassifier(directory: bridgeDirectory, http: http)
        case .appleIntelligence: return AppleIntelligenceClassifier()
        case .openAICompatible: return OpenAICompatibleClassifier(http: http, keys: keys)
        case .anthropic: return AnthropicClassifier(http: http, keys: keys)
        }
    }

    public static func sourceName(for settings: Settings) -> String {
        switch settings.provider {
        case .appleIntelligence: return "Apple Intelligence"
        case .cli: return settings.model.isEmpty ? settings.cliTool.name : "\(settings.cliTool.name) (\(settings.model))"
        default: return settings.model.isEmpty ? ProviderPreset.matching(settings).name : settings.model
        }
    }
}

/// Decides what to do with one email: the sender lists first, then the model.
/// Any failure keeps the email in the Inbox.
public struct FilterEngine: Sendable {
    let settings: Settings
    let classifier: any SpamClassifier
    let fallback: (any SpamClassifier)?
    let timeout: Double

    public init(settings: Settings, classifier: any SpamClassifier, fallback: (any SpamClassifier)? = nil, timeout: Double = 45) {
        self.settings = settings
        self.classifier = classifier
        self.fallback = fallback
        self.timeout = timeout
    }

    /// The engine for these settings, with the fallback model wired in when one is set.
    public init(settings: Settings, keys: any KeyProviding, http: any HTTPClient = URLSessionHTTPClient()) {
        self.init(
            settings: settings,
            classifier: ClassifierFactory.make(for: settings, keys: keys, http: http),
            fallback: settings.fallbackSettings.map { ClassifierFactory.make(for: $0, keys: keys, http: http) }
        )
    }

    static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    private func ask(_ classifier: any SpamClassifier, _ settings: Settings, _ email: EmailMessage) async throws -> Verdict {
        try await withTimeout(seconds: timeout) {
            try await classifier.classify(email, settings: settings)
        }
    }

    func unwantedOutcome() -> (Outcome, ActionTaken) {
        settings.mode == .moveToJunk ? (.moveToJunk, .movedToJunk) : (.flag, .flagged)
    }

    public func evaluate(_ email: EmailMessage) async -> Decision {
        func entry(_ verdict: VerdictKind?, _ reason: String, _ action: ActionTaken, _ source: String, _ seconds: Double = 0) -> HistoryEntry {
            HistoryEntry(sender: email.from, subject: email.subject, verdict: verdict, reason: reason,
                         action: action, source: source, seconds: seconds,
                         messageID: email.headers["message-id"].map(Corrections.normalizedMessageID).flatMap { $0.isEmpty ? nil : $0 })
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
            if settings.allowedFromJunk.contains(email.senderAddress), EmailSignals.isVerifiedSender(email) {
                return Decision(outcome: .keep, entry: entry(.legitimate, "You moved mail from this sender out of Junk, and this message really is from them.", .kept, "Moved out of Junk"))
            }
        }
        var source = ClassifierFactory.sourceName(for: settings)
        let started = Date()
        do {
            let verdict: Verdict
            do {
                verdict = try await ask(classifier, settings, email)
            } catch {
                // The main model failed, so the fallback gets one try before the email is left alone.
                guard let fallback, let fallbackSettings = settings.fallbackSettings else { throw error }
                let fallbackName = ClassifierFactory.sourceName(for: fallbackSettings)
                do {
                    verdict = try await ask(fallback, fallbackSettings, email)
                    source = "\(fallbackName) (fallback)"
                } catch let second {
                    throw FilterError.bothFailed(main: Self.describe(error), fallback: Self.describe(second))
                }
            }
            let seconds = Date().timeIntervalSince(started)
            if verdict.isUnwanted, verdict.kind != .coldPitch || settings.catchColdPitches {
                let (outcome, action) = unwantedOutcome()
                return Decision(outcome: outcome, entry: entry(verdict.kind, verdict.reason, action, source, seconds))
            }
            return Decision(outcome: .keep, entry: entry(verdict.kind, verdict.reason, .kept, source, seconds))
        } catch {
            let message = Self.describe(error)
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
