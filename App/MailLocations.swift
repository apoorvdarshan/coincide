import AppKit
import CoincideCore
import Foundation

/// Asks Mail which recent messages are in Junk or in the Inbox, by their Message-ID.
/// Mail asks the person once whether Coincide may do this.
enum MailLocations {
    enum Folder: String, Sendable {
        case junk = "junk mailbox"
        case inbox
    }

    enum Failure: Error, Sendable {
        case notAllowed
        case failed(String)
    }

    static var isMailRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").isEmpty
    }

    /// Without its own timeout, Mail gives up on a large Inbox after two minutes.
    private static func script(_ folder: Folder, days: Int, timeout: TimeInterval) -> String {
        """
        set cutoff to (current date) - \(days) * days
        with timeout of \(Int(timeout)) seconds
            tell application "Mail" to set found to message id of (messages of \(folder.rawValue) whose date received > cutoff)
        end timeout
        set AppleScript's text item delimiters to linefeed
        return found as text
        """
    }

    /// Runs on a background thread. Junk is quick. A large Inbox can take a minute or more.
    static func fetch(_ folder: Folder, days: Int, timeout: TimeInterval = 240) -> Swift.Result<Set<String>, Failure> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script(folder, days: days, timeout: timeout)]
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do {
            try process.run()
        } catch {
            return .failure(.failed(error.localizedDescription))
        }
        let deadline = Date().addingTimeInterval(timeout)
        var output = Data()
        let reader = DispatchQueue(label: "mail-locations")
        let group = DispatchGroup()
        group.enter()
        reader.async {
            output = out.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        while process.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.25) }
        if process.isRunning {
            process.terminate()
            return .failure(.failed("Mail took too long to answer."))
        }
        group.wait()
        let errorText = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard process.terminationStatus == 0 else {
            if errorText.contains("-1743") || errorText.localizedCaseInsensitiveContains("not authori") {
                return .failure(.notAllowed)
            }
            return .failure(.failed(errorText.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        return .success(parse(String(decoding: output, as: UTF8.self)))
    }

    static func parse(_ text: String) -> Set<String> {
        Set(text.split(whereSeparator: \.isNewline).map { Corrections.normalizedMessageID(String($0)) }.filter { !$0.isEmpty })
    }
}
