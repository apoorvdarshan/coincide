import AppKit

/// Mail keeps the copy of the extension it loaded first. When Coincide is updated while Mail is open, Mail turns
/// the new copy away ("other version in use") and checks no mail at all until Mail itself is restarted.
/// This notices an update that happened with Mail open, and offers to restart Mail.
enum MailRestart {
    private static let versionKey = "lastRunVersion"
    private static let pendingKey = "mailRestartNeededSince"
    private static let mailID = "com.apple.mail"

    private static var mail: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: mailID).first
    }

    /// Call once at launch, before anything else is written. `hadRunBefore` covers versions that kept no version number.
    static func noteLaunch(hadRunBefore: Bool) {
        let defaults = UserDefaults.standard
        let info = Bundle.main.infoDictionary
        let current = "\(info?["CFBundleShortVersionString"] as? String ?? "")-\(info?["CFBundleVersion"] as? String ?? "")"
        let previous = defaults.string(forKey: versionKey)
        defaults.set(current, forKey: versionKey)
        let updated = previous.map { $0 != current } ?? hadRunBefore
        if updated, mail != nil { defaults.set(Date(), forKey: pendingKey) }
    }

    /// True while Mail is still the one that was open during the update.
    static var isNeeded: Bool {
        let defaults = UserDefaults.standard
        guard let since = defaults.object(forKey: pendingKey) as? Date else { return false }
        if let launched = mail?.launchDate, launched < since { return true }
        // Mail is closed, or was opened after the update: it loads the new copy by itself.
        defaults.removeObject(forKey: pendingKey)
        return false
    }

    /// Quits Mail, waits for it to go, and opens it again in the background.
    static func restartMail(then done: @escaping @MainActor () -> Void = {}) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: mailID) else { return }
        let running = mail
        running?.terminate()
        Task { @MainActor in
            for _ in 0..<60 where !(running?.isTerminated ?? true) { try? await Task.sleep(for: .milliseconds(250)) }
            // Mail may be waiting on an unsaved draft. Leave it alone; the banner stays until it has restarted.
            guard running?.isTerminated ?? true else { done(); return }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
            UserDefaults.standard.removeObject(forKey: pendingKey)
            done()
        }
    }

    /// Asks once after an update. Shown even when the app came back without a window.
    @MainActor static func askIfNeeded(then done: @escaping @MainActor () -> Void = {}) {
        guard isNeeded else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Restart Mail to finish updating Coincide")
        alert.informativeText = String(localized: "Coincide was updated while Mail was open. Mail keeps using the old copy and checks no mail until it is restarted.")
        alert.addButton(withTitle: String(localized: "Restart Mail"))
        alert.addButton(withTitle: String(localized: "Later"))
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { restartMail(then: done) }
    }
}
