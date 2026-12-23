import Foundation

/// An email the person said Coincide judged wrongly. The model is shown recent ones as examples.
public struct Correction: Codable, Equatable, Hashable, Sendable, Identifiable {
    public enum Origin: String, Codable, Sendable {
        /// Marked with Should Be Spam or Should Be Kept in Activity.
        case app
        /// Moved into or out of Junk in Mail.
        case mail
    }

    public var id: UUID
    public var date: Date
    public var sender: String
    public var subject: String
    /// True when mail like this is wanted, false when it is unwanted.
    public var wanted: Bool
    public var origin: Origin
    /// The decision in Activity that this corrects.
    public var entryID: UUID?

    public init(id: UUID = UUID(), date: Date = Date(), sender: String, subject: String, wanted: Bool,
                origin: Origin, entryID: UUID? = nil) {
        self.id = id
        self.date = date
        self.sender = sender
        self.subject = subject
        self.wanted = wanted
        self.origin = origin
        self.entryID = entryID
    }

    /// A correction for one decision in Activity.
    public init(entry: HistoryEntry, wanted: Bool, origin: Origin) {
        self.init(sender: entry.sender, subject: entry.subject, wanted: wanted, origin: origin, entryID: entry.id)
    }
}

public enum Corrections {
    /// How many corrections are kept. The oldest go first.
    public static let limit = 40
    /// How many of the newest are shown to the model.
    public static let promptLimit = 25

    /// The list with this correction added, replacing an earlier one for the same decision.
    public static func adding(_ correction: Correction, to list: [Correction]) -> [Correction] {
        var list = list
        if let entryID = correction.entryID { list.removeAll { $0.entryID == entryID } }
        list.append(correction)
        return Array(list.suffix(limit))
    }

    /// A Message-ID without angle brackets or spaces, so header values and Mail's own match.
    public static func normalizedMessageID(_ value: String) -> String {
        value.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "<>"))).lowercased()
    }
}
/// Works out what the person did in Mail with messages Coincide judged. Reading the Inbox can take Mail over a minute,
/// so it is only read after a message that was seen in Junk has left it.
public struct MailMoves: Sendable {
    /// Decisions that already taught something, or were settled, so they are not used again.
    public var handled: Set<UUID>
    /// Decisions whose message was found in Junk. A message Mail never moved there cannot count as moved out.
    public var seenInJunk: Set<UUID>
    /// How often a message that left Junk was not in the Inbox either.
    private var missing: [UUID: Int] = [:]
    /// Looks before giving up on a message that was deleted or filed elsewhere.
    static let patience = 3

    public init(handled: Set<UUID> = [], seenInJunk: Set<UUID> = []) {
        self.handled = handled
        self.seenInJunk = seenInJunk
    }

    private func open(_ entries: [HistoryEntry]) -> [(entry: HistoryEntry, messageID: String)] {
        entries.compactMap { entry in
            guard !handled.contains(entry.id), let id = entry.messageID else { return nil }
            return (entry, id)
        }
    }

    /// True while a message Coincide sent to Junk has not been found there yet.
    public func isWaitingForJunk(_ entries: [HistoryEntry]) -> Bool {
        open(entries).contains { $0.entry.action == .movedToJunk && !seenInJunk.contains($0.entry.id) }
    }

    /// Takes what is in Junk now. Returns true when the Inbox has to be read as well.
    public mutating func look(inJunk junk: Set<String>, entries: [HistoryEntry], settings: inout Settings) -> Bool {
        var hasLeft = false
        // Oldest first, so the newest correction ends up last.
        for (entry, id) in open(entries).sorted(by: { $0.entry.date < $1.entry.date }) {
            switch (entry.action, junk.contains(id)) {
            case (.kept, true):
                learn(entry, wanted: false, settings: &settings)
            case (.movedToJunk, true):
                seenInJunk.insert(entry.id)
                missing[entry.id] = nil
            case (.movedToJunk, false):
                if seenInJunk.contains(entry.id) { hasLeft = true }
            default:
                break
            }
        }
        return hasLeft
    }

    /// Takes what is in the Inbox, read just after Junk.
    public mutating func look(inInbox inbox: Set<String>, junk: Set<String>, entries: [HistoryEntry], settings: inout Settings) {
        for (entry, id) in open(entries).sorted(by: { $0.entry.date < $1.entry.date })
        where entry.action == .movedToJunk && seenInJunk.contains(entry.id) && !junk.contains(id) {
            if inbox.contains(id) {
                learn(entry, wanted: true, settings: &settings)
            } else {
                missing[entry.id, default: 0] += 1
                if missing[entry.id] == Self.patience { handled.insert(entry.id) }
            }
        }
    }

    private mutating func learn(_ entry: HistoryEntry, wanted: Bool, settings: inout Settings) {
        handled.insert(entry.id)
        let address = SenderRules.bareAddress(entry.sender)
        settings.allowedFromJunk.removeAll { $0 == address }
        if wanted, address.contains("@") { settings.allowedFromJunk.append(address) }
        if settings.corrections.last(where: { $0.entryID == entry.id })?.wanted != wanted {
            settings.corrections = Corrections.adding(Correction(entry: entry, wanted: wanted, origin: .mail), to: settings.corrections)
        }
    }
}
