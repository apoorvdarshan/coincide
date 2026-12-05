import Foundation

/// The Never Spam and Always Spam lists.
public enum SenderRules {
    public enum Match: Equatable, Sendable {
        case never
        case always
    }

    /// `Name <a@b.com>` becomes `a@b.com`, lowercased.
    public static func bareAddress(_ raw: String) -> String {
        var s = raw
        if let open = s.lastIndex(of: "<"), let close = s.lastIndex(of: ">"), open < close {
            s = String(s[s.index(after: open)..<close])
        }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: " \t\r\n\"'")).lowercased()
    }

    static func normalized(_ entry: String) -> String {
        var e = entry.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if e.hasPrefix("@") { e.removeFirst() }
        return e
    }

    static func matchesAddress(_ address: String, _ entries: [String]) -> Bool {
        entries.contains { normalized($0) == address && $0.contains("@") && !$0.hasPrefix("@") }
    }

    static func matchesDomain(_ address: String, _ entries: [String]) -> Bool {
        guard let at = address.lastIndex(of: "@") else { return false }
        let domain = String(address[address.index(after: at)...])
        return entries.contains { raw in
            let e = normalized(raw)
            guard !e.isEmpty, !e.contains("@") else { return false }
            return domain == e || domain.hasSuffix("." + e)
        }
    }

    /// An entry for an address wins over one for its domain, and Never wins a tie.
    public static func match(sender: String, never: [String], always: [String]) -> Match? {
        let address = bareAddress(sender)
        guard !address.isEmpty else { return nil }
        if matchesAddress(address, never) { return .never }
        if matchesAddress(address, always) { return .always }
        if matchesDomain(address, never) { return .never }
        if matchesDomain(address, always) { return .always }
        return nil
    }
}
