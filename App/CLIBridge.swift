import CoincideCore
import Foundation
import Network

/// Runs command-line AI tools for the Mail extension, which is sandboxed and cannot start them itself.
enum CLIRunner {
    enum Failure: LocalizedError {
        case notInstalled(String)
        case failed(String)
        case timedOut

        var errorDescription: String? {
            switch self {
            case .notInstalled(let name): "\(name) is not installed on this Mac."
            case .failed(let why): why
            case .timedOut: "The tool took too long to answer."
            }
        }
    }

    /// A login shell, so the tools are found the way they are in Terminal.
    private static func shell(_ script: String, _ arguments: [String], timeout: Double) throws -> (status: Int32, output: String, errors: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", script, "coincide"] + arguments
        // An empty folder, so a tool that looks around finds nothing.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("coincide-empty", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        process.currentDirectoryURL = folder
        process.standardInput = FileHandle.nullDevice
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let deadline = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
        var errorData = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            errorData = err.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()
        deadline.cancel()
        if process.terminationReason == .uncaughtSignal { throw Failure.timedOut }
        return (process.terminationStatus, String(decoding: data, as: UTF8.self), String(decoding: errorData, as: UTF8.self))
    }

    static func installedTools() -> [CLITool] {
        CLITool.allCases.filter { tool in
            (try? shell("command -v \"$1\" >/dev/null", [tool.binary], timeout: 10))?.status == 0
        }
    }

    static func run(_ tool: CLITool, model: String, system: String, prompt: String) throws -> String {
        let arguments = [tool.binary] + tool.arguments(system: system, prompt: prompt, model: model)
        let result = try shell("command -v \"$1\" >/dev/null || exit 127; exec \"$@\"", arguments, timeout: 75)
        if result.status == 127 { throw Failure.notInstalled(tool.name) }
        guard result.status == 0 else {
            let detail = (result.errors.isEmpty ? result.output : result.errors).trimmingCharacters(in: .whitespacesAndNewlines)
            throw Failure.failed("\(tool.name) failed: \(String(detail.suffix(300)))")
        }
        return result.output
    }
}

/// A tiny HTTP server on this Mac only. It accepts one kind of request, checks a secret token that only
/// the app and its extension can read, runs the tool and returns its text.
final class CLIBridgeServer: @unchecked Sendable {
    private var listener: NWListener?
    private let token = UUID().uuidString + UUID().uuidString
    private let file: BridgeFile
    private let queue = DispatchQueue(label: "coincide.bridge")

    init(directory: URL) {
        file = BridgeFile(directory: directory)
    }

    func start() {
        let parameters = NWParameters.tcp
        parameters.acceptLocalOnly = true
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
        guard let listener = try? NWListener(using: parameters) else { return }
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: self?.queue ?? .main)
            self?.receive(connection, buffer: Data())
        }
        listener.stateUpdateHandler = { [weak self] state in
            guard let self, case .ready = state, let port = listener.port?.rawValue else { return }
            try? self.file.save(BridgeInfo(port: Int(port), token: self.token))
        }
        listener.start(queue: queue)
    }

    func stop() {
        listener?.cancel()
        file.remove()
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let request = Self.parse(buffer) {
                self.handle(request, on: connection)
            } else if isComplete || error != nil || buffer.count > 4 << 20 {
                connection.cancel()
            } else {
                self.receive(connection, buffer: buffer)
            }
        }
    }

    private struct Request {
        var path: String
        var headers: [String: String]
        var body: Data
    }

    /// Returns the request once the whole body has arrived.
    private static func parse(_ data: Data) -> Request? {
        guard let gap = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: data[..<gap.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let parts = (head.first ?? "").split(separator: " ")
        guard parts.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in head.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        let body = data[gap.upperBound...]
        guard body.count >= length else { return nil }
        return Request(path: "\(parts[0]) \(parts[1])", headers: headers, body: Data(body.prefix(length)))
    }

    private func handle(_ request: Request, on connection: NWConnection) {
        guard request.path == "POST /classify", request.headers["x-coincide-token"] == token else {
            respond(connection, status: "403 Forbidden", json: ["error": "not allowed"])
            return
        }
        guard let fields = try? JSONSerialization.jsonObject(with: request.body) as? [String: String],
              let tool = CLITool(rawValue: fields["tool"] ?? ""),
              let system = fields["system"], let prompt = fields["prompt"] else {
            respond(connection, status: "400 Bad Request", json: ["error": "bad request"])
            return
        }
        DispatchQueue.global(qos: .utility).async {
            do {
                let text = try CLIRunner.run(tool, model: fields["model"] ?? "", system: system, prompt: prompt)
                self.respond(connection, status: "200 OK", json: ["text": text])
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.respond(connection, status: "502 Bad Gateway", json: ["error": message])
            }
        }
    }

    private func respond(_ connection: NWConnection, status: String, json: [String: String]) {
        let body = (try? JSONSerialization.data(withJSONObject: json)) ?? Data()
        var message = Data("HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8)
        message.append(body)
        connection.send(content: message, completion: .contentProcessed { _ in connection.cancel() })
    }
}
