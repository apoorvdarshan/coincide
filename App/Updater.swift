import AppKit
import CoincideCore
import CryptoKit
import Foundation
import Observation

/// Keeps Coincide up to date from its signed, notarized GitHub releases.
///
/// An update is downloaded, checked against GitHub's SHA-256 for the file, checked to be signed by the
/// same developer and accepted by Gatekeeper, and only then swapped in after the app quits.
@MainActor
@Observable
final class Updater {
    static let shared = Updater()

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case downloading(String)
        case ready(String)
        case failed(String)
    }

    private static let repository = "apoorvdarshan/coincide"
    private static let teamIdentifier = "23RV7FYH36"
    private static let authority = "Authority=Developer ID Application: Apoorv Darshan (23RV7FYH36)"

    private(set) var state: State = .idle {
        didSet { if state != oldValue { NSLog("Coincide updater: %@", String(describing: state)) } }
    }
    private(set) var lastChecked: Date?
    private var staged: (app: URL, destination: URL)?

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    var automatic: Bool {
        get { UserDefaults.standard.object(forKey: "autoUpdate") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoUpdate") }
    }

    var isReady: Bool {
        if case .ready = state { return true }
        return false
    }

    /// Checks now and every six hours while automatic updates are on.
    func start() {
        Task {
            while !Task.isCancelled {
                if automatic { await check(install: true) }
                try? await Task.sleep(for: .seconds(6 * 3600))
            }
        }
    }

    /// Looks for a newer release. With `install`, it is downloaded and made ready.
    func check(install: Bool) async {
        guard !isReady, state != .checking else { return }
        if case .downloading = state { return }
        state = .checking
        do {
            let release = try await latestRelease()
            lastChecked = Date()
            guard let version = AppVersion.parse(tag: release.tagName), AppVersion.isNewer(version, than: currentVersion) else {
                state = .upToDate
                return
            }
            guard install else {
                state = .idle
                return
            }
            state = .downloading(version)
            staged = try await prepare(release: release, version: version)
            state = .ready(version)
            // With no window open nobody is interrupted, so the update goes in at once.
            if automatic, !Self.windowIsOpen { restart(inBackground: true) }
        } catch {
            state = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    static var windowIsOpen: Bool {
        NSApp.windows.contains { AppDelegate.isMain($0) && $0.isVisible }
    }

    /// Quits, swaps the new version in and opens it again. If the swap fails the old version is put back.
    func restart(inBackground: Bool) {
        guard let staged else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", Self.replacementScript, "coincide-update",
                             String(ProcessInfo.processInfo.processIdentifier),
                             staged.app.path, staged.destination.path, inBackground ? "--background" : ""]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            NSApp.terminate(nil)
        } catch {
            state = .failed("The update could not be started: \(error.localizedDescription)")
        }
    }

    // MARK: Release lookup

    private struct Release: Decodable {
        let tagName: String
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case assets
        }
    }

    private struct Asset: Decodable {
        let name: String
        let downloadURL: URL
        let digest: String?

        enum CodingKeys: String, CodingKey {
            case name
            case downloadURL = "browser_download_url"
            case digest
        }
    }

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// The site's small release file is asked first, because GitHub limits how often one network
    /// address may use its API, and many people share an address. GitHub is the fallback.
    private func latestRelease() async throws -> Release {
        if let release = try? await releaseFromSite() { return release }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest")!)
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Coincide-Updater", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure("The update server could not be reached. Coincide will try again later.")
        }
        return try JSONDecoder().decode(Release.self, from: data)
    }

    private struct SiteRelease: Decodable {
        let version: String
        let url: URL
        let sha256: String
    }

    private func releaseFromSite() async throws -> Release {
        var request = URLRequest(url: URL(string: "https://coincide.dev/latest.json")!)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure("No release file.") }
        let site = try JSONDecoder().decode(SiteRelease.self, from: data)
        // The download itself must still come from this project's GitHub releases.
        guard AppVersion.parse(tag: site.version) != nil,
              site.url.scheme == "https", site.url.host == "github.com",
              site.url.path.hasPrefix("/\(Self.repository)/releases/download/"),
              site.sha256.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil else {
            throw Failure("The release file is not valid.")
        }
        let asset = Asset(name: "Coincide-\(site.version).dmg", downloadURL: site.url, digest: "sha256:" + site.sha256)
        return Release(tagName: "v" + site.version, assets: [asset])
    }

    // MARK: Download and checks

    private func prepare(release: Release, version: String) async throws -> (app: URL, destination: URL) {
        let destination = Bundle.main.bundleURL
        let folder = destination.deletingLastPathComponent()
        guard destination.pathExtension == "app", FileManager.default.isWritableFile(atPath: folder.path) else {
            throw Failure("Move Coincide to Applications to install updates.")
        }
        let assetName = "Coincide-\(version).dmg"
        guard let asset = release.assets.first(where: { $0.name == assetName }) else {
            throw Failure("Release \(version) has no disk image.")
        }
        guard let digest = asset.digest?.lowercased(), digest.hasPrefix("sha256:") else {
            throw Failure("The release is missing its SHA-256 checksum.")
        }

        let files = FileManager.default
        let work = files.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.apoorvdarshan.coincide/updates/\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }

        let dmg = work.appendingPathComponent(assetName)
        var request = URLRequest(url: asset.downloadURL)
        request.timeoutInterval = 300
        request.setValue("Coincide-Updater", forHTTPHeaderField: "User-Agent")
        let (temporary, response) = try await URLSession.shared.download(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure("The update download failed.") }
        try files.moveItem(at: temporary, to: dmg)

        let actual = SHA256.hash(data: try Data(contentsOf: dmg, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
        guard actual == digest.dropFirst("sha256:".count) else {
            throw Failure("The downloaded update does not match its checksum.")
        }

        let mount = work.appendingPathComponent("mounted", isDirectory: true)
        try files.createDirectory(at: mount, withIntermediateDirectories: true)
        try await Self.run("/usr/bin/hdiutil", ["attach", dmg.path, "-mountpoint", mount.path, "-nobrowse", "-readonly"])
        defer { Task.detached { _ = try? await Self.run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) } }

        let source = mount.appendingPathComponent("Coincide.app", isDirectory: true)
        try await Self.validate(app: source, version: version)
        let stagedApp = folder.appendingPathComponent(".Coincide.update-\(ProcessInfo.processInfo.processIdentifier).app", isDirectory: true)
        try? files.removeItem(at: stagedApp)
        try await Self.run("/usr/bin/ditto", [source.path, stagedApp.path])
        try await Self.validate(app: stagedApp, version: version)
        return (stagedApp, destination)
    }

    /// The app must be Coincide, at the expected version, signed by the same developer and accepted by Gatekeeper.
    private static func validate(app: URL, version: String) async throws {
        guard let bundle = Bundle(url: app),
              bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
              bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version else {
            throw Failure("The downloaded app is not the expected version of Coincide.")
        }
        try await run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
        try await run("/usr/sbin/spctl", ["--assess", "--type", "execute", app.path])
        let details = try await run("/usr/bin/codesign", ["-dv", "--verbose=4", app.path], includeErrors: true)
        guard details.contains("TeamIdentifier=\(teamIdentifier)"), details.contains(authority) else {
            throw Failure("The update was not signed by the expected developer.")
        }
    }

    @discardableResult
    private nonisolated static func run(_ tool: String, _ arguments: [String], includeErrors: Bool = false) async throws -> String {
        try await Task.detached(priority: .utility) {
            let process = Process()
            let output = Pipe()
            let errors = Pipe()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.standardOutput = output
            process.standardError = errors
            try process.run()
            let out = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let err = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                let message = err.trimmingCharacters(in: .whitespacesAndNewlines)
                throw Failure(message.isEmpty ? "\(tool) failed." : message)
            }
            return includeErrors ? out + err : out
        }.value
    }

    private static let replacementScript = #"""
    pid="$1"; staged="$2"; destination="$3"; flag="$4"
    backup="${destination}.previous-${pid}"
    reopen() { if [ -n "$flag" ]; then /usr/bin/open -n "$destination" --args "$flag"; else /usr/bin/open -n "$destination"; fi; }
    while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
    moved=0
    if /bin/mv "$destination" "$backup"; then
      moved=1
      if /bin/mv "$staged" "$destination" && reopen; then
        /bin/rm -rf "$backup"
        exit 0
      fi
    fi
    if [ "$moved" -eq 1 ] && [ -e "$backup" ]; then
      /bin/rm -rf "$destination"
      /bin/mv "$backup" "$destination"
    fi
    /bin/rm -rf "$staged"
    reopen
    exit 1
    """#
}
