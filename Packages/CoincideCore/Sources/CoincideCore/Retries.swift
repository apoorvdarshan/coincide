import Foundation

/// Picks the messages to try again once the Mac is awake. A Mac that half wakes to fetch mail can be too slow
/// for a model to answer in time.
public enum Retries {
    /// Automatic tries for one message, one each time the Mac wakes.
    static let limit = 3
    static let maxAge: TimeInterval = 24 * 3600
    /// Messages in one go, so Mail is not kept busy. The rest follow in the next one.
    static let roundLimit = 5
    /// A check that began before the Mac woke can still fail a little later.
    public static let settleTime: TimeInterval = 180

    /// Newest first. `corrected` holds the decisions the person already settled.
    public static func due(_ entries: [HistoryEntry], wokeAt: Date, corrected: Set<UUID>) -> [HistoryEntry] {
        Array(entries.filter { entry in
            entry.action == .failed && entry.messageID != nil
                && entry.date > wokeAt.addingTimeInterval(-maxAge) && entry.date < wokeAt.addingTimeInterval(settleTime)
                && (entry.tries ?? 0) < limit && (entry.lastTry ?? .distantPast) < wokeAt
                && !corrected.contains(entry.id)
        }.prefix(roundLimit))
    }

    /// An unread message in the Inbox that arrived while the Mac slept.
    public struct Arrival: Equatable, Sendable {
        public var messageID, sender, subject: String
        public var received: Date

        public init(messageID: String, sender: String, subject: String, received: Date) {
            self.messageID = messageID
            self.sender = sender
            self.subject = subject
            self.received = received
        }
    }

    /// How long the extension has to be quiet before a message without a decision counts as missed.
    public static let quietTime: TimeInterval = 120
    /// A check that had just begun when the Mac fell asleep can be lost too.
    static let beforeSleep: TimeInterval = 300

    /// The earliest arrival to look for.
    public static func start(sleptAt: Date, wokeAt: Date) -> Date {
        max(sleptAt.addingTimeInterval(-beforeSleep), wokeAt.addingTimeInterval(-maxAge))
    }

    /// Lines for Activity for messages that never got one: Mail did not hand them over, or the check was cut off.
    /// They are dated when they arrived, so `due` picks them up.
    public static func missed(_ arrivals: [Arrival], known entries: [HistoryEntry]) -> [HistoryEntry] {
        var known = Set(entries.compactMap(\.messageID))
        return arrivals.sorted { $0.received < $1.received }.compactMap { mail in
            let id = Corrections.normalizedMessageID(mail.messageID)
            guard !id.isEmpty, known.insert(id).inserted else { return nil }
            return HistoryEntry(date: mail.received, sender: mail.sender, subject: mail.subject, verdict: nil,
                                reason: "This arrived while your Mac slept and was not checked.", action: .failed,
                                source: "Coincide", messageID: id, received: mail.received)
        }
    }
}
