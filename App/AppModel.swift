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
    @ObservationIgnored private lazy var mailMoves = Self.savedMailMoves()
    /// Since when looking in the Inbox has been put off because the Mac is busy.
    @ObservationIgnored private var inboxWaitingSince: Date?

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
        watchSleep()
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

    // MARK: Trying again

    /// Messages being checked again now.
    private(set) var retrying: Set<HistoryEntry.ID> = []
    /// What came of the last try, for messages that still have no decision.
    private(set) var retryNotes: [HistoryEntry.ID: String] = [:]
    /// Set when the Mac wakes fully, which macOS does not report when it only half wakes to fetch mail.
    @ObservationIgnored private var wokeAt: Date?
    /// When the Mac fell asleep, until the mail that arrived meanwhile has been looked at.
    @ObservationIgnored private var sleptAt: Date?

    private func watchSleep() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.wokeAt = Date() }
        }
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.wokeAt = nil
                self?.sleptAt = self?.sleptAt ?? Date()
            }
        }
    }

    /// Checks messages that failed or were missed while the Mac slept. Ones the person has opened since are left alone.
    private func retryAfterWake() async {
        // Mail and local model servers need a moment after the Mac wakes.
        guard let woke = wokeAt, Date().timeIntervalSince(woke) > 30, settings.enabled, !scan.busy,
              MailLocations.isMailRunning else { return }
        let due = Retries.due(history.load(), wokeAt: woke, corrected: Set(settings.corrections.compactMap(\.entryID)))
        guard !due.isEmpty else {
            if Date().timeIntervalSince(woke) > Retries.settleTime, await !findMissed(wokeAt: woke), wokeAt == woke { wokeAt = nil }
            return
        }
        guard await Task.detached(priority: .utility, operation: { MailLocations.isAllowed }).value else {
            wokeAt = nil
            return
        }
        for entry in due where wokeAt == woke && settings.enabled {
            // When Mail does not answer, wait for the next wake instead of asking over and over.
            if await !retry(entry, automatic: true) { wokeAt = nil }
        }
    }

    /// Adds unread messages that arrived during sleep but have no line in Activity. The next round checks them.
    /// True when there is more to do for this wake.
    private func findMissed(wokeAt woke: Date) async -> Bool {
        guard let slept = sleptAt else { return false }
        guard isLinkedToMail else {
            sleptAt = nil
            return false
        }
        // The extension may still be working through what came in.
        if let beat = heartbeat.lastBeat, Date().timeIntervalSince(beat) < Retries.quietTime { return true }
        let start = Retries.start(sleptAt: slept, wokeAt: woke)
        let found = await Task.detached(priority: .utility) {
            MailLocations.isAllowed ? MailLocations.arrivals(from: start, to: woke) : .failure(.notAllowed)
        }.value
        guard wokeAt == woke else { return false }
        sleptAt = nil
        guard case .success(let arrivals) = found else { return false }
        let missed = Retries.missed(arrivals, known: history.load())
        missed.forEach(history.append)
        entries = history.load()
        return !missed.isEmpty
    }

    func tryAgain(_ entry: HistoryEntry) async {
        await retry(entry, automatic: false)
    }

    /// Finds the message in the Inbox, asks the model again and acts on the answer. False when Mail cannot be asked.
    @discardableResult
    private func retry(_ entry: HistoryEntry, automatic: Bool) async -> Bool {
        guard entry.action == .failed, retrying.insert(entry.id).inserted else { return true }
        defer { retrying.remove(entry.id) }
        retryNotes[entry.id] = nil
        guard entry.messageID != nil, MailLocations.isMailRunning else {
            retryNotes[entry.id] = entry.messageID == nil ? "This message has no ID, so Coincide cannot find it in Mail." : "Open Mail first."
            return entry.messageID == nil
        }
        let found: Int?
        switch await Task.detached(priority: .utility, operation: { MailLocations.inInbox(entry) }).value {
        case .success(let id):
            found = id
        case .failure(.notAllowed):
            retryNotes[entry.id] = "Coincide is not allowed to look in Mail. Turn it on in System Settings > Privacy & Security > Automation > Coincide > Mail."
            return false
        case .failure(.failed):
            retryNotes[entry.id] = "Mail did not answer. Try again in a moment."
            return false
        }
        guard let found else {
            save(entry.triedAgain(entry), note: "Coincide could not find this message in your Inbox. If it is still there, use Scan Mail.")
            return true
        }
        do {
            var settings = settings
            settings.enabled = true
            let limit = settings.sendBody ? settings.maxBodyCharacters : 0
            let message: MailSnapshot = try await MailReader.ask(.init(op: "read", folder: .inbox, id: found, limit: limit))
            guard Corrections.normalizedMessageID(message.identity.messageID) == entry.messageID else {
                throw MailReader.Problem("The Inbox changed while Coincide was looking. Try again.")
            }
            if automatic, message.read {
                save(entry.triedAgain(entry))
                return true
            }
            let mail = message.email
            var result = await FilterEngine(settings: settings, keys: keys).evaluate(mail).entry
            if let key = MailIdentity.key(mail) {
                let store = try ReviewStore(directory: SharedGroup.directory())
                try store.record(mail, key: key, received: message.identity.date, verdict: result.verdict)
                if result.isCaught { await act(on: &result, message.identity, claimed: try store.claim(result.action, for: key), onlyUnread: automatic) }
            } else if result.isCaught {
                result.action = .failed
            }
            save(entry.triedAgain(result), note: result.verdict == nil ? "Tried again, but there is still no decision." : nil)
        } catch {
            save(entry.triedAgain(entry), note: error.localizedDescription)
        }
        return true
    }

    private func act(on result: inout HistoryEntry, _ message: MessageReference, claimed: Bool, onlyUnread: Bool) async {
        do {
            guard claimed else { throw MailReader.Problem("") }
            let done: Bool = try await MailReader.ask(.init(op: result.action == .flagged ? "flag" : "junk", folder: .inbox,
                                                            unread: onlyUnread, id: message.id, expected: message))
            guard done else { throw MailReader.Problem("") }
        } catch {
            result.reason = "This looks unwanted, but Mail did not confirm the change. Check it in Mail. \(result.reason)"
            result.action = .failed
        }
    }

    private func save(_ entry: HistoryEntry, note: String? = nil) {
        // The history may have been cleared in the meantime.
        guard history.load().contains(where: { $0.id == entry.id }) else { return }
        history.append(entry)
        retryNotes[entry.id] = note
        entries = history.load()
    }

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
        settings.allowedFromJunk.removeAll { $0 == entry }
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
        if !wanted { settings.allowedFromJunk.removeAll { $0 == entry.senderAddress } }
    }

    func removeCorrection(_ id: Correction.ID) {
        guard let correction = settings.corrections.first(where: { $0.id == id }) else { return }
        if let entryID = correction.entryID {
            // So the next look in Mail does not add it straight back.
            mailMoves.handled.insert(entryID)
            saveMailMoves()
        }
        var changed = settings
        changed.corrections.removeAll { $0.id == id }
        if correction.origin == .mail, correction.wanted {
            changed.allowedFromJunk.removeAll { $0 == SenderRules.bareAddress(correction.sender) }
        }
        settings = changed
    }

    private static func savedMailMoves() -> MailMoves {
        let defaults = UserDefaults.standard
        let handled = (defaults.stringArray(forKey: "mailLearningHandled") ?? []).compactMap(UUID.init)
        let spots = defaults.data(forKey: "mailLearningJunk").flatMap { try? JSONDecoder().decode([UUID: JunkSpot].self, from: $0) }
        // Kept by 0.3.0, without the account and date.
        defaults.removeObject(forKey: "mailLearningSeenInJunk")
        return MailMoves(handled: Set(handled), seenInJunk: spots ?? [:])
    }

    /// Only decisions still in Activity matter, so older ones are dropped.
    private func saveMailMoves() {
        let current = Set(history.load().map(\.id))
        UserDefaults.standard.set(mailMoves.handled.intersection(current).map(\.uuidString), forKey: "mailLearningHandled")
        UserDefaults.standard.set(try? JSONEncoder().encode(mailMoves.seenInJunk.filter { current.contains($0.key) }), forKey: "mailLearningJunk")
    }

    /// Looks in Junk every five minutes while the setting is on, and sooner after Coincide moves something
    /// there, so a message moved back soon after is still noticed.
    private func watchMail() async {
        while !Task.isCancelled {
            refresh()
            await retryAfterWake()
            let isDue = lastMailCheck.map { Date().timeIntervalSince($0) >= 5 * 60 } ?? true
            let justMoved = entries.filter { $0.date > Date().addingTimeInterval(-15 * 60) }
            if isDue || mailMoves.isWaitingForJunk(justMoved) { await checkMailMoves() }
            try? await Task.sleep(for: .seconds(60))
        }
    }

    /// How far back moves in Mail are looked for.
    static let mailLearningDays = 3

    /// Finds decisions the person reversed in Mail and learns from them.
    func checkMailMoves() async {
        guard settings.learnFromMail, !isCheckingMail, MailLocations.isMailRunning else { return }
        let days = Self.mailLearningDays
        let cutoff = Date().addingTimeInterval(-Double(days) * 24 * 3600)
        let recent = entries.filter { $0.date >= cutoff && $0.messageID != nil && ($0.action == .kept || $0.action == .movedToJunk) }
        guard !recent.isEmpty else {
            lastMailCheck = Date()
            return
        }
        isCheckingMail = true
        defer {
            isCheckingMail = false
            lastMailCheck = Date()
        }
        guard let junk = await ask({ MailLocations.junk(days: days) }) else { return }
        var searches: [MailMoves.Search] = []
        learn { searches = $0.look(inJunk: junk, entries: recent, settings: &$1) }
        guard !searches.isEmpty else {
            inboxWaitingSince = nil
            return
        }
        // Finding a message in the Inbox or the archive is work for Mail, so it waits while the Mac is busy, but not forever.
        if MailLocations.isMacBusy {
            let since = inboxWaitingSince ?? Date()
            inboxWaitingSince = since
            if Date().timeIntervalSince(since) < 3600 { return }
        }
        inboxWaitingSince = nil
        for search in searches {
            guard let kept = await ask({ MailLocations.wasKept(search) }) else { return }
            learn { $0.finish(search, kept: kept, entries: recent, settings: &$1) }
        }
    }

    private func ask<Answer: Sendable>(_ question: @escaping @Sendable () -> Swift.Result<Answer, MailLocations.Failure>) async -> Answer? {
        let result = await Task.detached(priority: .utility) { question() }.value
        // The switch may have been turned off while Mail was answering.
        guard settings.learnFromMail else { return nil }
        switch result {
        case .success(let answer):
            mailLearningProblem = nil
            return answer
        case .failure(.notAllowed):
            mailLearningProblem = "Coincide is not allowed to look in Mail. Turn it on in System Settings > Privacy & Security > Automation > Coincide > Mail."
        case .failure(.failed(let message)):
            mailLearningProblem = message.isEmpty ? "Mail did not answer." : message
        }
        return nil
    }

    private func learn(_ work: (inout MailMoves, inout CoincideCore.Settings) -> Void) {
        var changed = settings
        work(&mailMoves, &changed)
        settings = changed
        saveMailMoves()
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
