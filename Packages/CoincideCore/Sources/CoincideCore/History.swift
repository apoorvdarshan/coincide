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

    public init(id: UUID = UUID(), date: Date = Date(), sender: String, subject: String, verdict: VerdictKind?,
                reason: String, action: ActionTaken, source: String, seconds: Double = 0, messageID: String? = nil) {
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

    public func append(_ entry: HistoryEntry) {
        lock.lock()
        defer { lock.unlock() }
        guard var line = try? Self.encoder.encode(entry) else { return }
        line.append(0x0A)
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: fileURL, options: .atomic)
        }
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
        return data.split(separator: 0x0A).suffix(limit)
            .compactMap { try? Self.decoder.decode(HistoryEntry.self, from: Data($0)) }
            .reversed()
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
