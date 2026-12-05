import Foundation

/// API keys in a file only this user can read, inside the folder the app and its Mail extension share.
/// macOS keeps other apps out of that folder unless the person allows it.
public struct FileKeyStore: KeyProviding {
    public let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent("keys.json")
    }

    private func load() -> [String: String] {
        guard let data = try? Data(contentsOf: fileURL),
              let keys = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return keys
    }

    public func apiKey(account: String) -> String? {
        load()[account]
    }

    /// Saves the key, or removes it when `key` is empty.
    public func setAPIKey(_ key: String, account: String) throws {
        var keys = load()
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        keys[account] = trimmed.isEmpty ? nil : trimmed
        let manager = FileManager.default
        try manager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !manager.fileExists(atPath: fileURL.path) {
            manager.createFile(atPath: fileURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        try JSONEncoder().encode(keys).write(to: fileURL)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}

/// The folder the app and extension share. Its identifier comes from Info.plist.
public enum SharedGroup {
    public static var identifier: String? {
        Bundle.main.object(forInfoDictionaryKey: "CoincideGroup") as? String
    }

    public static func directory() -> URL {
        if let identifier, let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url.appendingPathComponent("Coincide", isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Coincide", isDirectory: true)
    }

    public static var keys: FileKeyStore { FileKeyStore(directory: directory()) }
}
