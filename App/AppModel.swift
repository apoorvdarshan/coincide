import CoincideCore
import Foundation
import Observation
import ServiceManagement
import SwiftUI

/// Whether mail is being filtered right now, as shown on Overview and in the sidebar.
enum FilterState {
    case needsModel(String)
    case waitingForMail
    case paused
    case active

    var color: Color {
        switch self {
        case .needsModel: .orange
        case .waitingForMail: .yellow
        case .paused: .secondary
        case .active: .green
        }
    }

    var shortTitle: LocalizedStringKey {
        switch self {
        case .needsModel: "Needs setup"
        case .waitingForMail: "Not linked to Mail"
        case .paused: "Paused"
        case .active: "Filtering"
        }
    }
}

/// The app's state. Settings are written to the shared folder on every change, where the Mail extension reads them.
@MainActor
@Observable
final class AppModel {
    private let settingsStore: SettingsStore
    private let heartbeat: ExtensionHeartbeat
    let history: HistoryStore
    let keys = SharedGroup.keys
    private let bridge: CLIBridgeServer
    /// Command-line AI tools found on this Mac.
    var installedTools: [CLITool] = []
    var toolsChecked = false

    var page: Page = .overview
    let scan = MailScan()
    let lists = SubscriptionModel()

    var settings: CoincideCore.Settings {
        didSet {
            guard settings != oldValue else { return }
            do {
                try settingsStore.save(settings)
                saveError = nil
            } catch {
                saveError = error.localizedDescription
            }
        }
    }

    var saveError: String?
    var apiKey = "" {
        didSet {
            guard apiKey != oldValue, !isLoadingKey else { return }
            do {
                try keys.setAPIKey(apiKey, account: settings.keyAccount)
                keyError = nil
            } catch {
                keyError = error.localizedDescription
            }
        }
    }
    private var isLoadingKey = false
    var keyError: String?
    var models: [String] = []
    var connection: ConnectionResult?
    var isChecking = false
    var entries: [HistoryEntry] = []
    var lastExtensionActivity: Date?
    /// What macOS reports for the Mail extension. Nil when it could not be asked.
    var extensionEnabled: Bool?
    /// True after an update installed while Mail was open: Mail checks nothing until it is restarted.
    var mailNeedsRestart = false
    var loginItemError: String?
    /// Why the last look in Mail for moved messages failed, if it did.
    var mailLearningProblem: String?
    var isCheckingMail = false
    var lastMailCheck: Date?

    /// Whether macOS opens Coincide when you log in. On by default, set once on first launch.
    var openAtLogin = false {
        didSet {
            guard openAtLogin != oldValue, !isLoadingLoginItem else { return }
            do {
                if openAtLogin {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                loginItemError = nil
            } catch {
                loginItemError = error.localizedDescription
            }
            syncLoginItem()
        }
    }
    private var isLoadingLoginItem = false

    enum ConnectionResult: Equatable {
        case ok(String)
        case failed(String)
    }

    init() {
        let directory = SharedGroup.directory()
        settingsStore = SettingsStore(directory: directory)
        heartbeat = ExtensionHeartbeat(directory: directory)
        history = HistoryStore(directory: directory)
        bridge = CLIBridgeServer(directory: directory)
        settings = settingsStore.load()
        bridge.start()
        Task.detached(priority: .utility) {
            let found = CLIRunner.installedTools()
            await MainActor.run {
                self.installedTools = found
                self.toolsChecked = true
            }
        }
        loadKey()
        loadFallbackKey()
        MailRestart.noteLaunch(hadRunBefore: UserDefaults.standard.bool(forKey: "loginItemConfigured"))
        refresh()
        if !UserDefaults.standard.bool(forKey: "loginItemConfigured") {
            UserDefaults.standard.set(true, forKey: "loginItemConfigured")
            do {
                try SMAppService.mainApp.register()
            } catch {
                loginItemError = error.localizedDescription
            }
        }
        syncLoginItem()
        Task { await watchMail() }
    }

    private func syncLoginItem() {
        isLoadingLoginItem = true
        openAtLogin = SMAppService.mainApp.status == .enabled
        isLoadingLoginItem = false
    }

    private func loadKey() {
        isLoadingKey = true
        apiKey = keys.apiKey(account: settings.keyAccount) ?? ""
        isLoadingKey = false
    }

    // MARK: State

    var preset: ProviderPreset { ProviderPreset.matching(settings) }

    var appleIntelligenceProblem: String? { AppleIntelligenceClassifier.unavailableReason }

    /// What still has to be filled in before the chosen model can be used, if anything.
    var modelProblem: String? {
        switch settings.provider {
        case .appleIntelligence:
            return appleIntelligenceProblem
        case .cli:
            return toolsChecked && !installedTools.contains(settings.cliTool) ? "install \(settings.cliTool.name) first" : nil
        case .openAICompatible, .anthropic:
            if settings.provider == .openAICompatible, Endpoint.trimmed(settings.baseURL).isEmpty { return "enter the server address" }
            if preset.needsKey, apiKey.trimmingCharacters(in: .whitespaces).isEmpty { return "add your API key" }
            if settings.model.trimmingCharacters(in: .whitespaces).isEmpty { return "choose a model" }
            return nil
        }
    }

    /// True once Coincide is selected under Mail > Settings > Extensions.
    var isLinkedToMail: Bool { extensionEnabled ?? (lastExtensionActivity != nil) }

    var state: FilterState {
        if let problem = modelProblem { return .needsModel(problem) }
        if !isLinkedToMail { return .waitingForMail }
        return settings.enabled ? .active : .paused
    }

    var modelName: String {
        ClassifierFactory.sourceName(for: settings)
    }

    // MARK: Activity

    func refresh() {
        let loaded = history.load()
        if loaded != entries { entries = loaded }
        let beat = heartbeat.lastBeat
        if beat != lastExtensionActivity { lastExtensionActivity = beat }
        let restart = MailRestart.isNeeded
        if restart != mailNeedsRestart { mailNeedsRestart = restart }
        Task.detached(priority: .utility) {
            let enabled = ExtensionStatus.isEnabledInMail()
            await MainActor.run {
                if self.extensionEnabled != enabled { self.extensionEnabled = enabled }
            }
        }
    }

    func clearHistory() {
        history.clear()
        entries = []
    }

    private var recent: [HistoryEntry] {
        let cutoff = Date().addingTimeInterval(-7 * 24 * 3600)
        return entries.filter { $0.date >= cutoff }
    }

    var checkedCount: Int { recent.filter { $0.action != .skipped }.count }
    var caughtCount: Int { recent.filter { $0.action == .movedToJunk || $0.action == .flagged }.count }
    var keptCount: Int { recent.filter { $0.action == .kept }.count }
    var problemCount: Int { recent.filter { $0.action == .failed }.count }

    // MARK: Model

    func choose(_ preset: ProviderPreset) {
        guard preset != self.preset else { return }
        settings.provider = preset.provider
        settings.baseURL = preset.baseURL
        settings.model = ""
        if let tool = preset.cliTool { settings.cliTool = tool }
        models = []
        connection = nil
        loadKey()
        if preset.provider != .appleIntelligence, preset.provider != .cli, !preset.baseURL.isEmpty, !preset.needsKey || !apiKey.isEmpty {
            Task { await checkConnection() }
        }
    }

    /// Asks the server for its models. No email is sent.
    func checkConnection() async {
        isChecking = true
        defer { isChecking = false }
        if settings.provider == .cli {
            connection = installedTools.contains(settings.cliTool) ? .ok("\(settings.cliTool.name) is installed.") : .failed("\(settings.cliTool.name) is not installed.")
            return
        }
        if settings.provider == .appleIntelligence {
            connection = appleIntelligenceProblem.map { .failed("Not available: \($0).") } ?? .ok("Ready on this Mac.")
            return
        }
        do {
            models = try await ModelLister(keys: keys).models(for: settings)
            connection = .ok(models.isEmpty ? "Connected." : "Connected. \(models.count) models available.")
            if settings.model.isEmpty, models.count == 1 { settings.model = models[0] }
        } catch {
            models = []
            connection = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    // MARK: Fallback model

    var fallbackKey = "" {
        didSet {
            guard fallbackKey != oldValue, !isLoadingKey, let fallback = settings.fallbackSettings else { return }
            do {
                try keys.setAPIKey(fallbackKey, account: fallback.keyAccount)
                keyError = nil
            } catch {
                keyError = error.localizedDescription
            }
        }
    }
    var fallbackModels: [String] = []
    var fallbackConnection: ConnectionResult?
    var isCheckingFallback = false

    var fallbackPreset: ProviderPreset {
        var s = settings
        s.provider = settings.fallbackProvider
        s.baseURL = settings.fallbackBaseURL
        s.cliTool = settings.fallbackCLITool
        return ProviderPreset.matching(s)
    }

    private func loadFallbackKey() {
        isLoadingKey = true
        fallbackKey = settings.fallbackSettings.flatMap { keys.apiKey(account: $0.keyAccount) } ?? ""
        isLoadingKey = false
    }

    func chooseFallback(_ preset: ProviderPreset) {
        settings.fallbackProvider = preset.provider
        settings.fallbackBaseURL = preset.baseURL
        settings.fallbackModel = ""
        if let tool = preset.cliTool { settings.fallbackCLITool = tool }
        fallbackModels = []
        fallbackConnection = nil
        loadFallbackKey()
    }

    /// What the fallback still needs before it can be used, if anything.
    var fallbackProblem: String? {
        guard let fallback = settings.fallbackSettings else { return nil }
        switch fallback.provider {
        case .appleIntelligence:
            return appleIntelligenceProblem
        case .cli:
            return installedTools.contains(fallback.cliTool) ? nil : "\(fallback.cliTool.name) is not installed"
        case .openAICompatible, .anthropic:
            if fallback.provider == .openAICompatible, Endpoint.trimmed(fallback.baseURL).isEmpty { return "enter the server address" }
            if fallbackPreset.needsKey, fallbackKey.trimmingCharacters(in: .whitespaces).isEmpty { return "add its API key" }
            if fallback.model.trimmingCharacters(in: .whitespaces).isEmpty { return "choose a model" }
            return nil
        }
    }

    func checkFallback() async {
        guard let fallback = settings.fallbackSettings else { return }
        isCheckingFallback = true
        defer { isCheckingFallback = false }
        if fallback.provider == .cli {
            fallbackConnection = installedTools.contains(fallback.cliTool) ? .ok("\(fallback.cliTool.name) is installed.") : .failed("\(fallback.cliTool.name) is not installed.")
            return
        }
        if fallback.provider == .appleIntelligence {
            fallbackConnection = appleIntelligenceProblem.map { .failed("Not available: \($0).") } ?? .ok("Ready on this Mac.")
            return
        }
        do {
            fallbackModels = try await ModelLister(keys: keys).models(for: fallback)
            fallbackConnection = .ok(fallbackModels.isEmpty ? "Connected." : "Connected. \(fallbackModels.count) models available.")
            if settings.fallbackModel.isEmpty, fallbackModels.count == 1 { settings.fallbackModel = fallbackModels[0] }
        } catch {
            fallbackModels = []
            fallbackConnection = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    // MARK: Senders

    enum SenderList { case never, always }

    func add(_ sender: String, to list: SenderList) {
        let entry = SenderRules.bareAddress(sender)
        guard !entry.isEmpty else { return }
        settings.neverSpam.removeAll { $0.lowercased() == entry }
        settings.alwaysSpam.removeAll { $0.lowercased() == entry }
        switch list {
        case .never: settings.neverSpam.append(entry)
        case .always: settings.alwaysSpam.append(entry)
        }
    }

    // MARK: Corrections

    func correction(for entry: HistoryEntry) -> Correction? {
        settings.corrections.last { $0.entryID == entry.id }
    }

    func correct(_ entry: HistoryEntry, wanted: Bool) {
        settings.corrections = Corrections.adding(Correction(entry: entry, wanted: wanted, origin: .app), to: settings.corrections)
    }

    func removeCorrection(_ id: Correction.ID) {
        if let entryID = settings.corrections.first(where: { $0.id == id })?.entryID {
            // So the next look in Mail does not add it straight back.
            markHandled(entryID)
        }
        settings.corrections.removeAll { $0.id == id }
    }

    /// Decisions already turned into a correction from Mail, or removed by the person, so they are not added again.
    private var handledEntries: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "mailLearningHandled") ?? [])
    }

    private func markHandled(_ id: UUID) {
        var list = UserDefaults.standard.stringArray(forKey: "mailLearningHandled") ?? []
        guard !list.contains(id.uuidString) else { return }
        list.append(id.uuidString)
        UserDefaults.standard.set(Array(list.suffix(2000)), forKey: "mailLearningHandled")
    }

    /// Looks in Mail every 30 minutes while the setting is on.
    private func watchMail() async {
        while !Task.isCancelled {
            await checkMailMoves()
            try? await Task.sleep(for: .seconds(30 * 60))
        }
    }

    /// How far back moves in Mail are looked for.
    static let mailLearningDays = 3

    /// Finds decisions the person reversed in Mail and saves them as corrections.
    func checkMailMoves() async {
        guard settings.learnFromMail, !isCheckingMail, MailLocations.isMailRunning else { return }
        refresh()
        let cutoff = Date().addingTimeInterval(-Double(Self.mailLearningDays) * 24 * 3600)
        let handled = handledEntries
        let candidates = entries.filter {
            $0.date >= cutoff && $0.messageID != nil && ($0.action == .kept || $0.action == .movedToJunk)
                && correction(for: $0) == nil && !handled.contains($0.id.uuidString)
        }
        guard !candidates.isEmpty else {
            lastMailCheck = Date()
            return
        }
        isCheckingMail = true
        defer { isCheckingMail = false }
        let days = Self.mailLearningDays
        let result = await Task.detached(priority: .utility) { MailLocations.fetch(days: days) }.value
        lastMailCheck = Date()
        switch result {
        case .failure(.notAllowed):
            mailLearningProblem = "Coincide is not allowed to look in Mail. Turn it on in System Settings > Privacy & Security > Automation > Coincide > Mail."
        case .failure(.failed(let message)):
            mailLearningProblem = message.isEmpty ? "Mail did not answer." : message
        case .success(let found):
            mailLearningProblem = nil
            guard settings.learnFromMail else { return }
            var list = settings.corrections
            for entry in candidates {
                guard let id = entry.messageID,
                      let wanted = Corrections.fromMail(entry: entry, isInJunk: found.junk.contains(id), isInInbox: found.inbox.contains(id))
                else { continue }
                list = Corrections.adding(Correction(entry: entry, wanted: wanted, origin: .mail), to: list)
                markHandled(entry.id)
            }
            if list != settings.corrections { settings.corrections = list }
        }
    }

    /// Judges one email with the current settings. Nothing is moved.
    func test(_ email: EmailMessage) async -> Decision {
        let engine = FilterEngine(settings: settings, keys: keys)
        return await engine.evaluate(email)
    }
}

/// Asks macOS whether the Mail extension is switched on under Mail > Settings > Extensions.
enum ExtensionStatus {
    static func isEnabledInMail() -> Bool? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        process.arguments = ["-m", "-i", bundleID + ".mail"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, let output = String(data: data, encoding: .utf8) else { return nil }
        // pluginkit marks an extension the person turned on with "+", and one turned off with "-".
        for line in output.split(separator: "\n") where line.contains(bundleID) {
            let mark = line.trimmingCharacters(in: .whitespaces).first
            if mark == "+" { return true }
            if mark == "-" { return false }
            return nil
        }
        return nil
    }
}
