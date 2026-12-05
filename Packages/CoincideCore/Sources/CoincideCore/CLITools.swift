import Foundation

/// A command-line AI tool already installed and signed in on this Mac.
public enum CLITool: String, Codable, Sendable, CaseIterable, Identifiable {
    case claude
    case codex
    case opencode

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .opencode: "OpenCode"
        }
    }

    /// The command to look for on the PATH.
    public var binary: String { rawValue }

    /// The arguments for one answer with no follow-up. Each tool is told to keep its own tools away
    /// from the email as far as it allows: Claude Code gets none, Codex gets a read-only sandbox,
    /// and OpenCode runs without permission to approve anything.
    public func arguments(system: String, prompt: String, model: String) -> [String] {
        let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        switch self {
        case .claude:
            var args = ["-p", "--tools", "", "--strict-mcp-config", "--disable-slash-commands",
                        "--no-session-persistence", "--output-format", "text", "--system-prompt", system]
            if !model.isEmpty { args += ["--model", model] }
            return args + [prompt]
        case .codex:
            var args = ["exec", "--sandbox", "read-only", "--skip-git-repo-check", "--ephemeral", "--color", "never"]
            if !model.isEmpty { args += ["--model", model] }
            return args + [system + "\n\n" + prompt]
        case .opencode:
            var args = ["run", "--archived"]
            if !model.isEmpty { args += ["--model", model] }
            return args + [system + "\n\n" + prompt]
        }
    }
}

/// Where the app's local bridge is listening. The Mail extension is sandboxed and cannot start
/// command-line tools itself, so it asks the app to, over a connection that never leaves this Mac.
public struct BridgeInfo: Codable, Equatable, Sendable {
    public var port: Int
    public var token: String

    public init(port: Int, token: String) {
        self.port = port
        self.token = token
    }
}

public struct BridgeFile: Sendable {
    public let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appendingPathComponent("bridge.json")
    }

    public func load() -> BridgeInfo? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(BridgeInfo.self, from: data)
    }

    public func save(_ info: BridgeInfo) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !manager.fileExists(atPath: fileURL.path) {
            manager.createFile(atPath: fileURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        try JSONEncoder().encode(info).write(to: fileURL)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    public func remove() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

/// Judges mail with a command-line tool, by way of the app's bridge.
public struct CLIBridgeClassifier: SpamClassifier {
    let bridge: BridgeFile
    let http: any HTTPClient

    public init(directory: URL, http: any HTTPClient = URLSessionHTTPClient()) {
        bridge = BridgeFile(directory: directory)
        self.http = http
    }

    public func classify(_ email: EmailMessage, settings: Settings) async throws -> Verdict {
        guard let info = bridge.load() else {
            throw FilterError.modelUnavailable("the Coincide app has to be running to use \(settings.cliTool.name)")
        }
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(info.port)/classify")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(info.token, forHTTPHeaderField: "X-Coincide-Token")
        let body: [String: String] = [
            "tool": settings.cliTool.rawValue,
            "model": settings.model,
            "system": Prompt.instructions(for: settings, wantJSON: true),
            "prompt": Prompt.emailText(email, bodyLimit: Prompt.bodyLimit(for: settings)),
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        do {
            data = try await http.sendChecked(request)
        } catch let error as FilterError {
            throw error
        } catch {
            throw FilterError.modelUnavailable("the Coincide app has to be running to use \(settings.cliTool.name)")
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = object["text"] as? String else {
            throw FilterError.badResponse("the bridge gave no text")
        }
        return try VerdictParser.parse(text)
    }
}
