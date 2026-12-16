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

    /// What a move in Mail says about a decision: wanted (true), unwanted (false), or nothing (nil).
    /// Only a move that disagrees with what Coincide did counts.
    public static func fromMail(entry: HistoryEntry, isInJunk: Bool, isInInbox: Bool) -> Bool? {
        switch entry.action {
        case .kept where isInJunk: return false
        case .movedToJunk where isInInbox: return true
        default: return nil
        }
    }

    /// A Message-ID without angle brackets or spaces, so header values and Mail's own match.
    public static func normalizedMessageID(_ value: String) -> String {
        value.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "<>"))).lowercased()
    }
}