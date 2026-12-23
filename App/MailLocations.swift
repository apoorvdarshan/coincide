import AppKit
import CoincideCore
import Foundation

/// Asks Mail where messages are, by their Message-ID. Mail asks the person once whether Coincide may do this.
/// Everything here waits for Mail, so call it on a background thread.
enum MailLocations {
    enum Failure: Error, Sendable {
        case notAllowed
        case failed(String)
    }

    static var isMailRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.mail").isEmpty
    }

    /// True when far more work is queued than this Mac has cores for.
    static var isMacBusy: Bool {
        var load = 0.0
        return getloadavg(&load, 1) == 1 && load > 2 * Double(ProcessInfo.processInfo.activeProcessorCount)
    }

    /// One line per message: account, seconds since it arrived, Message-ID.
    private static let junkScript = """
    on run argv
        set started to current date
        set cutoff to started - ((item 1 of argv) as integer) * days
        set found to {}
        tell application "Mail"
            repeat with n from 1 to count of (get every mailbox of junk mailbox)
                set box to a reference to mailbox n of junk mailbox
                set owner to ""
                try
                    set owner to id of account of box
                end try
                set {foundIDs, foundTimes} to {message id, date received} of (messages of box whose date received > cutoff)
                repeat with i from 1 to count of foundIDs
                    set age to (started - (item i of foundTimes)) as integer
                    set end of found to owner & tab & age & tab & (item i of foundIDs)
                end repeat
            end repeat
        end tell
        set AppleScript's text item delimiters to linefeed
        return found as text
    end run
    """

    /// Recent messages in Junk, by Message-ID.
    static func junk(days: Int) -> Swift.Result<[String: JunkSpot], Failure> {
        let now = Date()
        return run(junkScript, [String(days)]).map { lines in
            var found: [String: JunkSpot] = [:]
            for line in lines {
                let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
                guard parts.count == 3, let age = TimeInterval(parts[1]) else { continue }
                let id = Corrections.normalizedMessageID(parts[2])
                if !id.isEmpty { found[id] = JunkSpot(account: parts[0], received: now.addingTimeInterval(-age)) }
            }
            return found
        }
    }

    /// Takes account, seconds since it arrived and Message-ID. Answers 1 or 0.
    /// Asking Mail to search a large Inbox freezes it for up to a minute. Asking for one message by position takes
    /// about half a second, and the newest come first, so this halves its way to the right date instead.
    private static let inboxScript = """
    on run argv
        set {accountID, age, wanted} to argv
        set target to (current date) - (age as integer)
        tell application "Mail"
            repeat with n from 1 to count of (get every mailbox of inbox)
                set box to a reference to mailbox n of inbox
                set owner to ""
                try
                    set owner to id of account of box
                end try
                if accountID is "any" or owner is accountID then
                    if my isIn(box, target, wanted) then return 1
                end if
            end repeat
        end tell
        return 0
    end run

    on received(box, n)
        try
            tell application "Mail" to return date received of message n of box
        on error number code
            if code is -1719 or code is -1728 then return missing value
            error number code
        end try
    end received

    on isIn(box, target, wanted)
        set newer to 0
        set older to 1
        set newerDate to missing value
        set isGrowing to true
        repeat while isGrowing or older - newer > 1
            set probe to older
            if not isGrowing then set probe to (newer + older) div 2
            set found to my received(box, probe)
            if found is not missing value and newerDate is not missing value and found > newerDate then
                tell application "Mail" to return (count of (messages of box whose message id is wanted)) > 0
            end if
            if found is missing value or found ≤ target + 60 then
                set older to probe
                set isGrowing to false
            else
                set newer to probe
                set newerDate to found
                if isGrowing then set older to probe * 2
            end if
        end repeat
        repeat with n from older to older + 50
            set found to my received(box, n)
            if found is missing value or found < target - 60 then return false
            tell application "Mail" to if (message id of message n of box) is wanted then return true
        end repeat
        return false
    end isIn
    """

    /// Whether the message is in the Inbox of the account whose Junk it was in.
    static func isInInbox(_ search: MailMoves.Search) -> Swift.Result<Bool, Failure> {
        let age = Int(Date().timeIntervalSince(search.spot.received))
        return run(inboxScript, [search.spot.account.isEmpty ? "any" : search.spot.account, String(age), search.messageID]).map { $0 == ["1"] }
    }

    /// Runs the script and returns the lines it answered. Values from mail are only ever passed as arguments.
    private static func run(_ script: String, _ arguments: [String], timeout: TimeInterval = 240) -> Swift.Result<[String], Failure> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script] + arguments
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
        return .success(String(decoding: output, as: UTF8.self).split(whereSeparator: \.isNewline).map(String.init))
    }
}
