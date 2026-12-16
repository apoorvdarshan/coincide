import AppKit
import CoincideCore
import Foundation

/// Asks Mail which recent messages are in Junk and which are in the Inbox, by their Message-ID.
/// Mail asks the person once whether Coincide may do this.
enum MailLocations {
    struct Result: Sendable {
        var junk: Set<String>
        var inbox: Set<String>
    }

    enum Failure: Error, Sendable {
        case notAllowed
        case failed(String)
    }

    static var isMailRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").isEmpty
    }

    private static func script(days: Int) -> String {
        """
        set cutoff to (current date) - \(days) * days
        tell application "Mail"
            set j to message id of (messages of junk mailbox whose date received > cutoff)
            set i to message id of (messages of inbox whose date received > cutoff)
        end tell
        set AppleScript's text item delimiters to linefeed
        return "JUNK" & linefeed & (j as text) & linefeed & "INBOX" & linefeed & (i as text)
        """
    }

    /// Runs on a background thread. Large mailboxes can take a minute.
    static func fetch(days: Int, timeout: TimeInterval = 240) -> Swift.Result<Result, Failure> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script(days: days)]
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

    static func parse(_ text: String) -> Result {
        var result = Result(junk: [], inbox: [])
        var inJunk = true
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = String(raw)
            if line == "JUNK" { inJunk = true; continue }
            if line == "INBOX" { inJunk = false; continue }
            let id = Corrections.normalizedMessageID(line)
            guard !id.isEmpty else { continue }
            if inJunk { result.junk.insert(id) } else { result.inbox.insert(id) }
        }
        return result
    }
}