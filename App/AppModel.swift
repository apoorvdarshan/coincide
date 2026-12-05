import CoincideCore
import Foundation
import Observation

/// The app's state. Settings are written to the shared folder on every change, where the Mail extension reads them.
@MainActor
@Observable
final class AppModel {
    private let settingsStore: SettingsStore
    let history: HistoryStore
    let keys = SharedGroup.keys

    var settings: Settings {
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
    var apiKey = ""
    var keyStatus: String?
    var models: [String] = []
    var connectionStatus: String?
    var isChecking = false
    var entries: [HistoryEntry] = []

    init() {
        let directory = SharedGroup.directory()
        settingsStore = SettingsStore(directory: directory)
        history = HistoryStore(directory: directory)
        settings = settingsStore.load()
        apiKey = keys.apiKey(account: settings.keyAccount) ?? ""
        entries = history.load()
    }

    var preset: ProviderPreset { ProviderPreset.matching(settings) }

    var appleIntelligenceProblem: String? { AppleIntelligenceClassifier.unavailableReason }

    func choose(_ preset: ProviderPreset) {
        settings.provider = preset.provider
        if preset.id != "custom" || settings.provider != .openAICompatible || ProviderPreset.matching(settings).id != "custom" {
            settings.baseURL = preset.baseURL
        }
        settings.model = ""
        models = []
        connectionStatus = nil
        keyStatus = nil
        apiKey = keys.apiKey(account: settings.keyAccount) ?? ""
    }

    func saveKey() {
        do {
            try keys.setAPIKey(apiKey, account: settings.keyAccount)
            keyStatus = apiKey.trimmingCharacters(in: .whitespaces).isEmpty ? "Key removed." : "Key saved on this Mac."
        } catch {
            keyStatus = "Could not save the key: \(error.localizedDescription)"
        }
    }

    /// Asks the server for its models. No email is sent.
    func checkConnection() async {
        isChecking = true
        defer { isChecking = false }
        if settings.provider == .appleIntelligence {
            connectionStatus = appleIntelligenceProblem.map { "Not available: \($0)." } ?? "Apple Intelligence is ready on this Mac."
            return
        }
        do {
            models = try await ModelLister(keys: keys).models(for: settings)
            connectionStatus = "Connected. \(models.count) models found."
            if settings.model.isEmpty, models.count == 1 { settings.model = models[0] }
        } catch {
            models = []
            connectionStatus = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func reloadHistory() {
        entries = history.load()
    }

    func clearHistory() {
        history.clear()
        entries = []
    }

    /// Judges one email with the current settings. Nothing is moved.
    func test(_ email: EmailMessage) async -> Decision {
        let engine = FilterEngine(settings: settings, classifier: ClassifierFactory.make(for: settings, keys: keys))
        return await engine.evaluate(email)
    }
}
