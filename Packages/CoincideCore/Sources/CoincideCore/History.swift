import Foundation

public enum ActionTaken: String, Codable, Sendable {
    case kept
    case movedToJunk
    case flagged
    case skipped
    case failed
}

public struct HistoryEntry: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    public var date: Date
    public var sender: String
    public var subject: String
    public var verdict: VerdictKind?
    public var reason: String
    public var action: ActionTaken
    public var isCaught: Bool { action == .movedToJunk || action == .flagged }
    public var source: String
    public var seconds: Double
    /// The message's Message-ID, normalized, so the app can find it in Mail later.
    public var messageID: String?
    /// When the message reached the mailbox, which can be long before it was checked if the Mac was asleep.
    public var received: Date?
    /// How often a message that could not be checked was tried again, and when last.
    public var tries: Int?
    public var lastTry: Date?

    public init(id: UUID = UUID(), date: Date = Date(), sender: String, subject: String, verdict: VerdictKind?,
                reason: String, action: ActionTaken, source: String, seconds: Double = 0, messageID: String? = nil,
                received: Date? = nil) {
        self.id = id
        self.date = date
        self.sender = sender
        self.subject = subject
        self.verdict = verdict
        self.reason = reason
        self.action = action
        self.source = source
        self.seconds = seconds
        self.messageID = messageID
        self.received = received
    }

    /// This decision with the result of another try. It stays the same line in Activity.
    public func triedAgain(_ result: HistoryEntry, at now: Date = Date()) -> HistoryEntry {
        var entry = self
        entry.verdict = result.verdict
        entry.reason = result.reason
        entry.action = result.action
        entry.source = result.source
        entry.seconds = result.seconds
        entry.tries = (tries ?? 0) + 1
        entry.lastTry = now
        return entry
    }
}

/// A capped log of decisions, one JSON object per line, in the shared folder. It stays on the Mac.
public final class HistoryStore: @unchecked Sendable {
    public let fileURL: URL
    private let limit: Int
    private let lock = NSLock()

    public init(directory: URL, limit: Int = 500) {
        fileURL = directory.appendingPathComponent("history.jsonl")
        self.limit = limit
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// An entry with the ID of an earlier one takes its place.
    public func append(_ entry: HistoryEntry) {
        lock.lock()
        defer { lock.unlock() }
        guard var line = try? Self.encoder.encode(entry) else { return }
        line.append(0x0A)
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // The app and the Mail extension both add lines, so the system has to find the end of the file.
        let file = open(fileURL.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard file >= 0 else { return }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        try? handle.write(contentsOf: line)
        try? handle.close()
        trimIfNeeded()
    }

    private func trimIfNeeded() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let lines = data.split(separator: 0x0A)
        guard lines.count > limit * 2 else { return }
        var kept = Data()
        for line in lines.suffix(limit) {
            kept.append(line)
            kept.append(0x0A)
        }
        try? kept.write(to: fileURL, options: .atomic)
    }

    /// Newest first.
    public func load() -> [HistoryEntry] {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        var entries: [HistoryEntry] = []
        var places: [UUID: Int] = [:]
        for line in data.split(separator: 0x0A).suffix(limit) {
            guard let entry = try? Self.decoder.decode(HistoryEntry.self, from: Data(line)) else { continue }
            if let place = places[entry.id] {
                entries[place] = entry
            } else {
                places[entry.id] = entries.count
                entries.append(entry)
            }
        }
        return entries.reversed()
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: fileURL)
    }
}

/// A small file the Mail extension touches whenever Mail calls it, so the app can tell the extension is on.
public struct ExtensionHeartbeat: Sendable {
    public let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent("extension-seen")
    }

    public func beat() {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(ISO8601DateFormatter().string(from: Date()).utf8).write(to: fileURL, options: .atomic)
    }

    public var lastBeat: Date? {
        (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.modificationDate] as? Date
    }
}
