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
/// Where a message was found in Junk: enough to look for it in the right Inbox later.
public struct JunkSpot: Codable, Hashable, Sendable {
    /// Mail's own ID for the account. Empty for mail kept only on this Mac.
    public var account: String
    /// Mail lists the newest messages first, so the date says where in the Inbox to look.
    public var received: Date

    public init(account: String, received: Date) {
        self.account = account
        self.received = received
    }
}

/// Works out what the person did in Mail with messages Coincide judged. Junk is quick to read. A large Inbox is not,
/// so it is never read as a whole: only a message that was seen in Junk and has left it is looked for there.
public struct MailMoves: Sendable {
    /// A message that has left Junk and may be in the Inbox.
    public struct Search: Hashable, Sendable {
        public var entryID: UUID
        public var messageID: String
        public var spot: JunkSpot
    }

    /// Decisions that already taught something, or were settled, so they are not used again.
    public var handled: Set<UUID>
    /// Decisions whose message was found in Junk. A message Mail never moved there cannot count as moved out.
    public var seenInJunk: [UUID: JunkSpot]
    /// How often a message that left Junk was not in the Inbox or the archive either.
    private var missing: [UUID: Int] = [:]
    /// Looks before giving up on a message that was deleted or filed in another folder.
    static let patience = 2
    /// Searches in one go, so emptying Junk does not keep Mail busy. The rest wait for the next look.
    static let searchLimit = 5

    public init(handled: Set<UUID> = [], seenInJunk: [UUID: JunkSpot] = [:]) {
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
        open(entries).contains { $0.entry.action == .movedToJunk && seenInJunk[$0.entry.id] == nil }
    }

    /// Takes what is in Junk now, by Message-ID. Returns the messages to look for in the Inbox, newest first.
    public mutating func look(inJunk junk: [String: JunkSpot], entries: [HistoryEntry], settings: inout Settings) -> [Search] {
        var searches: [Search] = []
        // Oldest first, so the newest correction ends up last.
        for (entry, id) in open(entries).sorted(by: { $0.entry.date < $1.entry.date }) {
            switch (entry.action, junk[id]) {
            case (.kept, .some):
                learn(entry, wanted: false, settings: &settings)
            case (.movedToJunk, .some(let spot)):
                seenInJunk[entry.id] = spot
                missing[entry.id] = nil
            case (.movedToJunk, nil):
                if let spot = seenInJunk[entry.id] { searches.append(Search(entryID: entry.id, messageID: id, spot: spot)) }
            default:
                break
            }
        }
        return Array(searches.reversed().prefix(Self.searchLimit))
    }

    /// Takes the answer to one search.
    public mutating func finish(_ search: Search, kept: Bool, entries: [HistoryEntry], settings: inout Settings) {
        guard !handled.contains(search.entryID), let entry = entries.first(where: { $0.id == search.entryID }) else { return }
        if kept {
            learn(entry, wanted: true, settings: &settings)
        } else {
            missing[entry.id, default: 0] += 1
            if missing[entry.id] == Self.patience { handled.insert(entry.id) }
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
