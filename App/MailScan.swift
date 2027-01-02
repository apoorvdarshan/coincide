import CoincideCore
import Foundation
import Observation

struct ScanOptions {
    enum Range: String, CaseIterable {
        case week = "Last 7 days", month = "Last 30 days", custom = "Custom dates", all = "All dates"
    }

    var range: Range = .week
    var from = Calendar.current.startOfDay(for: Date())
    var through = Date()
    var folders: Set<MailFolder> = [.inbox]
    var sender = ""
    var unread = false
    var recheck = false
    var listsOnly = false
    var perMinute = 10

    func matches(_ ref: MessageReference, in scope: MailReader.Request) -> Bool {
        guard scope.start.map({ ref.received >= $0 }) ?? true,
              scope.end.map({ ref.received < $0 }) ?? true else { return false }
        let filter = scope.sender ?? ""
        return filter.isEmpty || ref.sender.localizedCaseInsensitiveContains(filter)
    }

    func index(_ folder: MailFolder, now: Date) -> MailReader.Request {
        let calendar = Calendar.current
        func midnight(_ date: Date, offset: Int) -> Double? {
            calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: date))
                .map { $0.timeIntervalSince1970 * 1000 }
        }
        let start: Double? = switch range {
        case .week: midnight(now, offset: -6)
        case .month: midnight(now, offset: -29)
        case .custom: midnight(from, offset: 0)
        case .all: nil
        }
        let end = range == .custom ? midnight(through, offset: 1) : nil
        return .init(op: "index", folder: folder, start: start, end: end,
                     sender: sender.trimmingCharacters(in: .whitespacesAndNewlines), unread: unread)
    }
}

struct ScanRow: Identifiable {
    let id: String
    let folder: MailFolder
    let message: MessageReference
    let decision: HistoryEntry
    var outcome: String?

    var eligible: Bool {
        outcome == nil && !message.messageID.isEmpty && decision.isCaught
    }
}

@MainActor @Observable
final class MailScan {
    var options = ScanOptions()
    var available = [MailFolder.inbox]
    var loadingFolders = false
    var running = false
    var applying = false
    var paused = false
    var stopping = false
    var status = ""
    var problem: String?
    var total = 0
    var processed = 0
    var skipped = 0
    var failed = 0
    var pending: Int { total - processed - skipped - failed }
    var results = [ScanRow]()
    var suggestionsOnly = true
    var selection = Set<String>()
    var reviewing = false
    var busy: Bool { running || applying || loadingFolders }
    private var task: Task<Void, Never>?

    func loadFolders() async {
        guard !busy else { return }
        loadingFolders = true
        defer { loadingFolders = false }
        problem = nil
        do {
            let folders: [MailFolder] = try await MailReader.ask(.init(op: "folders"))
            available = [.inbox] + folders.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            options.folders.formIntersection(available)
        } catch { problem = error.localizedDescription }
    }

    func cancel() {
        stopping = true
        paused = false
        task?.cancel()
    }

    private func checkpoint() async throws {
        while paused { try await Task.sleep(for: .milliseconds(250)) }
        try Task.checkCancellation()
    }

    func start(model: AppModel) {
        guard !busy, !options.folders.isEmpty, !reviewing else { return }
        let scope = options
        let settings = model.settings
        problem = nil
        running = true
        paused = false
        stopping = false
        processed = 0
        skipped = 0
        failed = 0
        total = 0
        results = []
        suggestionsOnly = true
        selection = []
        status = "Finding messages…"
        task = Task {
            defer { running = false; task = nil; stopping = false; paused = false }
            do {
                let store = try ReviewStore(directory: SharedGroup.directory())
                let now = Date()
                var queue = [(MailFolder, Int)]()
                for folder in scope.folders.sorted(by: { $0.title < $1.title }) {
                    try await checkpoint()
                    let ids: [Int] = try await MailReader.ask(scope.index(folder, now: now))
                    queue += ids.map { (folder, $0) }
                    total = queue.count
                }
                var known = [String: VerdictKind]()
                for entry in model.history.load().reversed() {
                    if let messageID = entry.messageID, let verdict = entry.verdict { known[messageID + "|" + SenderRules.bareAddress(entry.sender)] = verdict }
                }
                var seen = Set<String>()
                var next = ContinuousClock.now
                status = scope.listsOnly ? "Finding subscriptions…" : "Checking messages…"
                for (folder, id) in queue {
                    try await checkpoint()
                    do {
                        let limit = settings.sendBody && !scope.listsOnly ? settings.maxBodyCharacters : 0
                        let snapshot: MailSnapshot = try await MailReader.ask(
                            .init(op: "read", folder: folder, unread: scope.unread, id: id, limit: limit))
                        try await checkpoint()
                        let mail = snapshot.email
                        let ref = snapshot.identity
                        guard scope.matches(ref, in: scope.index(folder, now: now)),
                              let key = MailIdentity.key(mail), seen.insert(key).inserted else {
                            skipped += 1
                            continue
                        }
                        let previouslyChecked = try store.checked(key)
                        let previous = known[Corrections.normalizedMessageID(ref.messageID) + "|" + mail.senderAddress]
                        if scope.listsOnly || (!scope.recheck && (previouslyChecked || previous != nil)) {
                            try store.record(mail, key: key, received: ref.date, verdict: previous)
                            if scope.listsOnly { processed += 1 } else { skipped += 1 }
                            continue
                        }
                        try await Task.sleep(until: next, clock: .continuous)
                        try await checkpoint()
                        guard model.settings == settings else {
                            status = "Stopped: settings changed. Review these results or start a new scan."
                            return
                        }
                        next = .now.advanced(by: .seconds(60.0 / Double(scope.perMinute)))
                        let decision = await FilterEngine(settings: settings, keys: model.keys).evaluate(mail)
                        try Task.checkCancellation()
                        try store.record(mail, key: key, received: ref.date, verdict: decision.entry.verdict)
                        results.append(ScanRow(id: key, folder: folder, message: ref, decision: decision.entry))
                        if decision.entry.action == .failed { failed += 1 } else { processed += 1 }
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        failed += 1
                        problem = error.localizedDescription
                        if error is MailReader.Problem && results.isEmpty && processed == 0 && failed >= 3 { throw error }
                    }
                }
                try Task.checkCancellation()
                if total == 0 { status = "No messages matched these filters." }
                else if scope.listsOnly { status = "Finished. See Subscriptions." }
                else if results.isEmpty { status = "No new results. Choose Recheck to include previously processed mail." }
                else {
                    let suggested = results.filter(\.eligible).count
                    let kept = results.filter { $0.decision.action == .kept }.count
                    suggestionsOnly = suggested > 0
                    status = "Scan complete. \(suggested) suggested, \(kept) kept."
                }
            } catch is CancellationError {
                status = "Cancelled. No messages changed."
            } catch {
                status = "Scan stopped."
                problem = error.localizedDescription
            }
        }
    }

    func apply() async {
        guard !busy, !selection.isEmpty else { return }
        applying = true
        defer { applying = false }
        problem = nil
        var done = 0
        do {
            let store = try ReviewStore(directory: SharedGroup.directory())
            for index in results.indices {
                let row = results[index]
                guard row.eligible, selection.contains(row.id) else { continue }
                let action = row.decision.action
                guard try store.claim(action, for: row.id) else {
                    results[index].outcome = "Previously attempted. Check Mail."
                    continue
                }
                do {
                    let ok: Bool = try await MailReader.ask(.init(op: action == .flagged ? "flag" : "junk",
                                                               folder: row.folder, id: row.message.id, expected: row.message))
                    guard ok else { throw MailReader.Problem("Mail did not confirm the change.") }
                    results[index].outcome = action == .flagged ? "Flagged" : "Moved to Junk"
                    done += 1
                } catch {
                    results[index].outcome = "Unconfirmed. Check Mail before trying again."
                    problem = error.localizedDescription
                }
            }
        } catch { problem = error.localizedDescription }
        status = "\(done) of \(selection.count) changes confirmed by Mail."
        selection = []
    }
}
