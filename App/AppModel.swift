import CoincideCore
import Foundation
import Observation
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
        case .waitingForMail: "Not on in Mail yet"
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

    var page: Page = .overview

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

    enum ConnectionResult: Equatable {
        case ok(String)
        case failed(String)
    }

    init() {
        let directory = SharedGroup.directory()
        settingsStore = SettingsStore(directory: directory)
        heartbeat = ExtensionHeartbeat(directory: directory)
        history = HistoryStore(directory: directory)
        settings = settingsStore.load()
        loadKey()
        refresh()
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
        case .openAICompatible, .anthropic:
            if settings.provider == .openAICompatible, Endpoint.trimmed(settings.baseURL).isEmpty { return "enter the server address" }
            if preset.needsKey, apiKey.trimmingCharacters(in: .whitespaces).isEmpty { return "add your API key" }
            if settings.model.trimmingCharacters(in: .whitespaces).isEmpty { return "choose a model" }
            return nil
        }
    }

    var state: FilterState {
        if let problem = modelProblem { return .needsModel(problem) }
        if lastExtensionActivity == nil { return .waitingForMail }
        return settings.enabled ? .active : .paused
    }

    var modelName: String {
        settings.provider == .appleIntelligence ? "Apple Intelligence" : (settings.model.isEmpty ? preset.name : settings.model)
    }

    // MARK: Activity

    func refresh() {
        let loaded = history.load()
        if loaded != entries { entries = loaded }
        let beat = heartbeat.lastBeat
        if beat != lastExtensionActivity { lastExtensionActivity = beat }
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
        models = []
        connection = nil
        loadKey()
        if preset.provider != .appleIntelligence, !preset.baseURL.isEmpty, !preset.needsKey || !apiKey.isEmpty {
            Task { await checkConnection() }
        }
    }

    /// Asks the server for its models. No email is sent.
    func checkConnection() async {
        isChecking = true
        defer { isChecking = false }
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

    /// Judges one email with the current settings. Nothing is moved.
    func test(_ email: EmailMessage) async -> Decision {
        let engine = FilterEngine(settings: settings, classifier: ClassifierFactory.make(for: settings, keys: keys))
        return await engine.evaluate(email)
    }
}
