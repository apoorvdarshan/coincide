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

    /// Takes how many seconds ago the Mac fell asleep and woke. Messages are read one at a time, newest first,
    /// because asking a large Inbox to filter them freezes Mail. One line each: age, Message-ID, sender, subject.
    private static let arrivalsScript = """
    on run argv
        set started to current date
        set earliest to started - ((item 1 of argv) as integer)
        set latest to started - ((item 2 of argv) as integer)
        set found to {}
        tell application "Mail"
            repeat with n from 1 to count of (get every mailbox of inbox)
                set box to a reference to mailbox n of inbox
                repeat with i from 1 to 60
                    try
                        set arrived to date received of message i of box
                        if arrived < earliest then exit repeat
                        if arrived ≤ latest and read status of message i of box is false then
                            set {messageID, author, topic} to {message id, sender, subject} of message i of box
                            set end of found to ((started - arrived) as integer as text) & tab & messageID & tab & author & tab & topic
                        end if
                    on error number code
                        if code is -1719 or code is -1728 then exit repeat
                        error number code
                    end try
                end repeat
            end repeat
        end tell
        set AppleScript's text item delimiters to linefeed
        return found as text
    end run
    """

    /// Unread Inbox messages that arrived between two times.
    static func arrivals(from start: Date, to end: Date) -> Swift.Result<[Retries.Arrival], Failure> {
        let now = Date()
        return run(arrivalsScript, [start, end].map { String(Int(now.timeIntervalSince($0))) }).map { lines in
            lines.compactMap { line in
                let parts = line.split(separator: "\t", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
                guard parts.count == 4, let age = TimeInterval(parts[0]) else { return nil }
                return .init(messageID: parts[1], sender: parts[2], subject: parts[3], received: now.addingTimeInterval(-age))
            }
        }
    }

    /// Takes account, seconds since it arrived, how many seconds earlier it may have arrived, and Message-ID,
    /// then the names of more mailboxes to look in after the Inbox.
    /// Answers Mail's own ID for the message, or 0.
    /// Asking Mail to search a large Inbox freezes it for up to a minute. Asking for one message by position takes
    /// about half a second, and the newest come first, so this halves its way to the right date instead.
    private static let inboxScript = """
    on run argv
        set {accountID, age, slack, wanted} to items 1 thru 4 of argv
        set target to (current date) - (age as integer)
        tell application "Mail"
            repeat with n from 1 to count of (get every mailbox of inbox)
                set box to a reference to mailbox n of inbox
                set owner to ""
                try
                    set owner to id of account of box
                end try
                if accountID is "any" or owner is accountID then
                    set found to my find(box, target, slack as integer, wanted)
                    if found is not 0 then return found
                end if
            end repeat
            if (count of argv) is 4 then return 0
            repeat with owner in (get every account)
                if accountID is "any" or id of owner is accountID then
                    repeat with box in (get every mailbox of owner)
                        if (items 5 thru -1 of argv) contains {name of box} then
                            set found to my find(box, target, slack as integer, wanted)
                            if found is not 0 then return found
                        end if
                    end repeat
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

    on find(box, target, slack, wanted)
        set newer to 0
        set older to 1
        set newerDate to missing value
        set isGrowing to true
        repeat while isGrowing or older - newer > 1
            set probe to older
            if not isGrowing then set probe to (newer + older) div 2
            set found to my received(box, probe)
            if found is not missing value and newerDate is not missing value and found > newerDate then
                tell application "Mail" to set matches to id of (messages of box whose message id is wanted)
                if matches is {} then return 0
                return item 1 of matches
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
            if found is missing value or found < target - slack then return 0
            tell application "Mail" to if (message id of message n of box) is wanted then return id of message n of box
        end repeat
        return 0
    end find
    """

    /// What Mail calls the mailbox archived messages go to. Gmail keeps them in All Mail, named in the account's language.
    private static let archives = [
        "All Mail", "Archive", "Alle Nachrichten", "Archiv", "Tous les messages", "Archives", "Todos", "Archivo",
        "Todos os e-mails", "Todo o correio", "Arquivo", "Arquivar", "Tutti i messaggi", "Archivio", "Alle e-mails", "Archief",
        "Alla mail", "Arkiv", "Al e-post", "All e-post", "Wszystkie", "Archiwum", "Вся почта", "Архив", "すべてのメール", "アーカイブ",
        "所有邮件", "归档", "所有郵件", "封存", "전체보관함", "보관함",
    ]

    /// Whether a message that left Junk was kept: it is in the Inbox of the same account, or was archived from there.
    static func wasKept(_ search: MailMoves.Search) -> Swift.Result<Bool, Failure> {
        find(search.messageID, account: search.spot.account, received: search.spot.received, slack: 60, alsoIn: archives).map { $0 != nil }
    }

    /// Mail's ID for a message Coincide could not check, if it is still in an Inbox.
    static func inInbox(_ entry: HistoryEntry) -> Swift.Result<Int?, Failure> {
        // Without the time it arrived, all that is known is that it came some time before the check.
        find(entry.messageID ?? "", account: "", received: entry.received?.addingTimeInterval(300) ?? entry.date,
             slack: entry.received == nil ? 3600 : 600)
    }

    private static func find(_ messageID: String, account: String, received: Date, slack: Int,
                             alsoIn more: [String] = []) -> Swift.Result<Int?, Failure> {
        let age = Int(Date().timeIntervalSince(received))
        return run(inboxScript, [account.isEmpty ? "any" : account, String(age), String(slack), messageID] + more)
            .map { $0.first.flatMap(Int.init).flatMap { $0 == 0 ? nil : $0 } }
    }

    /// Whether the person already let Coincide control Mail. Asking this never shows the system's question.
    static var isAllowed: Bool {
        let mail = NSAppleEventDescriptor(bundleIdentifier: "com.apple.mail")
        return AEDeterminePermissionToAutomateTarget(mail.aeDesc, typeWildCard, typeWildCard, false) == noErr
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
