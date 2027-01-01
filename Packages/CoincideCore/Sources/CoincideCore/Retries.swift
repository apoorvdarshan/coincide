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
}
