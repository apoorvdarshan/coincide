import Foundation

public enum ProviderKind: String, Codable, Sendable, CaseIterable {
    /// Apple's on-device model. Nothing leaves the Mac.
    case appleIntelligence
    /// Any server that speaks the OpenAI chat completions API, hosted or local.
    case openAICompatible
    /// Anthropic's Messages API.
    case anthropic
    /// A command-line tool on this Mac, such as Claude Code, run by the app.
    case cli
}

public enum FilterMode: String, Codable, Sendable, CaseIterable {
    /// Flag what would be moved, and move nothing.
    case watchOnly
    /// Move unwanted mail to the account's Junk mailbox.
    case moveToJunk
}

/// One of the person's own rules: a plain sentence the model reads, which can be switched off without deleting it.
public struct CustomRule: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var text: String
    public var enabled: Bool

    public init(id: UUID = UUID(), text: String, enabled: Bool = true) {
        self.id = id
        self.text = text
        self.enabled = enabled
    }

    /// Rules made from the old single text box: one rule per non-empty line.
    public static func fromLegacyText(_ text: String) -> [CustomRule] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { CustomRule(text: $0) }
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var enabled = true
    public var provider: ProviderKind = .appleIntelligence
    /// Base URL of the server, such as `https://api.openai.com/v1`.
    public var baseURL = ""
    public var model = ""
    public var mode: FilterMode = .moveToJunk
    /// Send the message text to the model. When off, only headers are sent.
    public var sendBody = true
    /// Treat unsolicited sales and outreach from strangers as unwanted.
    public var catchColdPitches = true
    public var maxBodyCharacters = 4000
    /// The person's own rules. The ones switched on are added to the instructions.
    public var customRules: [CustomRule] = []
    /// Emails the person said were judged wrongly, oldest first. Recent ones are shown to the model as examples.
    public var corrections: [Correction] = []
    /// Count moving mail into or out of Junk in Mail as a correction. Read by the app, which asks Mail.
    public var learnFromMail = true
    /// Exact addresses whose mail the person moved out of Junk in Mail. Unlike `neverSpam`, an address here
    /// only counts when the message proves it really came from there. See `EmailSignals.isVerifiedSender`.
    public var allowedFromJunk: [String] = []
    /// Addresses or domains that are never judged.
    public var neverSpam: [String] = []
    /// Addresses or domains that are always treated as spam.
    public var alwaysSpam: [String] = []
    /// A second model that is asked when the first one fails.
    public var fallbackEnabled = false
    public var fallbackProvider: ProviderKind = .appleIntelligence
    public var fallbackBaseURL = ""
    public var fallbackModel = ""
    /// Which command-line tool to use when the provider is `.cli`.
    public var cliTool: CLITool = .claude
    public var fallbackCLITool: CLITool = .claude

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        provider = try c.decodeIfPresent(ProviderKind.self, forKey: .provider) ?? d.provider
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? d.baseURL
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? d.model
        mode = try c.decodeIfPresent(FilterMode.self, forKey: .mode) ?? d.mode
        sendBody = try c.decodeIfPresent(Bool.self, forKey: .sendBody) ?? d.sendBody
        catchColdPitches = try c.decodeIfPresent(Bool.self, forKey: .catchColdPitches) ?? d.catchColdPitches
        maxBodyCharacters = try c.decodeIfPresent(Int.self, forKey: .maxBodyCharacters) ?? d.maxBodyCharacters
        if let rules = try c.decodeIfPresent([CustomRule].self, forKey: .customRules) {
            customRules = rules
        } else {
            // Settings saved before 0.1.7 kept every rule in one text box.
            let legacy = try decoder.container(keyedBy: LegacyKeys.self)
            customRules = CustomRule.fromLegacyText(try legacy.decodeIfPresent(String.self, forKey: .customInstructions) ?? "")
        }
        corrections = try c.decodeIfPresent([Correction].self, forKey: .corrections) ?? d.corrections
        learnFromMail = try c.decodeIfPresent(Bool.self, forKey: .learnFromMail) ?? d.learnFromMail
        allowedFromJunk = try c.decodeIfPresent([String].self, forKey: .allowedFromJunk) ?? d.allowedFromJunk
        neverSpam = try c.decodeIfPresent([String].self, forKey: .neverSpam) ?? d.neverSpam
        alwaysSpam = try c.decodeIfPresent([String].self, forKey: .alwaysSpam) ?? d.alwaysSpam
        fallbackEnabled = try c.decodeIfPresent(Bool.self, forKey: .fallbackEnabled) ?? d.fallbackEnabled
        fallbackProvider = try c.decodeIfPresent(ProviderKind.self, forKey: .fallbackProvider) ?? d.fallbackProvider
        fallbackBaseURL = try c.decodeIfPresent(String.self, forKey: .fallbackBaseURL) ?? d.fallbackBaseURL
        fallbackModel = try c.decodeIfPresent(String.self, forKey: .fallbackModel) ?? d.fallbackModel
        cliTool = try c.decodeIfPresent(CLITool.self, forKey: .cliTool) ?? d.cliTool
        fallbackCLITool = try c.decodeIfPresent(CLITool.self, forKey: .fallbackCLITool) ?? d.fallbackCLITool
    }

    private enum LegacyKeys: String, CodingKey {
        case customInstructions
    }

    /// The rules that are switched on, trimmed, without empty ones.
    public var activeRules: [String] {
        customRules.filter(\.enabled)
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// These settings with the fallback model in place of the main one. Nil when no fallback is set.
    public var fallbackSettings: Settings? {
        guard fallbackEnabled else { return nil }
        var s = self
        s.provider = fallbackProvider
        s.baseURL = fallbackBaseURL
        s.model = fallbackModel
        s.cliTool = fallbackCLITool
        s.fallbackEnabled = false
        return s
    }

    /// The name under which the API key for the current server is stored.
    public var keyAccount: String {
        switch provider {
        case .appleIntelligence: return "apple-intelligence"
        case .cli: return "cli"
        case .anthropic: return Endpoint.host(of: baseURL) ?? "api.anthropic.com"
        case .openAICompatible: return Endpoint.host(of: baseURL) ?? "custom"
        }
    }
}

/// A ready-made server choice shown in the app.
public struct ProviderPreset: Identifiable, Sendable, Hashable {
    public var id: String
    public var name: String
    public var provider: ProviderKind
    public var baseURL: String
    public var needsKey: Bool
    public var isLocal: Bool
    public var cliTool: CLITool?

    public static let all: [ProviderPreset] = [
        .init(id: "apple", name: "Apple Intelligence (on this Mac)", provider: .appleIntelligence, baseURL: "", needsKey: false, isLocal: true),
        .init(id: "ollama", name: "Ollama (local)", provider: .openAICompatible, baseURL: "http://localhost:11434/v1", needsKey: false, isLocal: true),
        .init(id: "lmstudio", name: "LM Studio (local)", provider: .openAICompatible, baseURL: "http://localhost:1234/v1", needsKey: false, isLocal: true),
        .init(id: "openai", name: "OpenAI", provider: .openAICompatible, baseURL: "https://api.openai.com/v1", needsKey: true, isLocal: false),
        .init(id: "anthropic", name: "Anthropic", provider: .anthropic, baseURL: "https://api.anthropic.com", needsKey: true, isLocal: false),
        .init(id: "gemini", name: "Google Gemini", provider: .openAICompatible, baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", needsKey: true, isLocal: false),
        .init(id: "openrouter", name: "OpenRouter", provider: .openAICompatible, baseURL: "https://openrouter.ai/api/v1", needsKey: true, isLocal: false),
        .init(id: "deepseek", name: "DeepSeek", provider: .openAICompatible, baseURL: "https://api.deepseek.com/v1", needsKey: true, isLocal: false),
        .init(id: "custom", name: "Other OpenAI-compatible server", provider: .openAICompatible, baseURL: "", needsKey: false, isLocal: false),
    ] + CLITool.allCases.map {
        .init(id: "cli-" + $0.rawValue, name: $0.name, provider: .cli, baseURL: "", needsKey: false, isLocal: false, cliTool: $0)
    }

    /// The preset that matches these settings, or the custom one.
    public static func matching(_ settings: Settings) -> ProviderPreset {
        if settings.provider == .appleIntelligence { return all[0] }
        if settings.provider == .cli { return all.first { $0.cliTool == settings.cliTool }! }
        let wanted = Endpoint.trimmed(settings.baseURL)
        return all.first { $0.provider == settings.provider && !$0.baseURL.isEmpty && $0.baseURL == wanted }
            ?? all.first { $0.id == (settings.provider == .anthropic ? "anthropic" : "custom") }!
    }
}

/// Reads and writes settings as a JSON file in a shared folder.
public struct SettingsStore: Sendable {
    public let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent("settings.json")
    }

    public func load() -> Settings {
        guard let data = try? Data(contentsOf: fileURL),
              let settings = try? JSONDecoder().decode(Settings.self, from: data) else { return Settings() }
        return settings
    }

    public func save(_ settings: Settings) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(settings).write(to: fileURL, options: .atomic)
    }
}
