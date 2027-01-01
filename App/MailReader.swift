import CoincideCore
import Foundation

struct MailFolder: Codable, Hashable, Identifiable {
    let account: String
    let label: String
    let path: [String]
    static let inbox = MailFolder(account: "", label: "All Inboxes", path: [])
    var id: Self { self }
    var title: String { ([label] + path).joined(separator: " / ") }
}

struct MessageReference: Codable {
    let id: Int
    let messageID, sender, subject, account, folderName: String
    let received: Double
    var date: Date { Date(timeIntervalSince1970: received / 1000) }
}

struct MailSnapshot: Decodable {
    let identity: MessageReference
    let headers, body: String
    let read: Bool

    var email: EmailMessage {
        var mail = MIMEParser.message(fromRaw: Data((headers.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n") + "\n\n").utf8))
        mail.from = identity.sender
        mail.subject = identity.subject
        mail.headers["message-id"] = identity.messageID
        mail.body = body
        return mail
    }
}

struct MailReader {
    struct Request: Encodable {
        let op: String
        var folder: MailFolder?
        var start, end: Double?
        var sender: String?
        var unread: Bool?
        var id, limit: Int?
        var expected: MessageReference?
    }

    struct Problem: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    static func ask<T: Decodable & Sendable>(_ request: Request) async throws -> T {
        guard let program = Bundle.main.url(forResource: "ScanMail", withExtension: "js") else {
            throw Problem("The Mail reader is missing. Reinstall Coincide.")
        }
        return try await Task.detached(priority: .utility) {
            let process = Process()
            let input = Pipe(), output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-l", "JavaScript", program.path]
            process.standardInput = input
            process.standardOutput = output
            process.standardError = output
            let payload = try JSONEncoder().encode(request)
            try process.run()
            DispatchQueue.global().asyncAfter(deadline: .now() + 120) { [weak process] in
                if let process, process.isRunning { process.terminate() }
            }
            defer { if process.isRunning { process.terminate() } }
            try input.fileHandleForWriting.write(contentsOf: payload)
            try input.fileHandleForWriting.close()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                // Apple event errors may contain private message data. Don't log or display them.
                if String(decoding: data, as: UTF8.self).contains("-1743") {
                    throw Problem("Allow Coincide to control Mail in System Settings → Privacy & Security → Automation.")
                }
                throw Problem("Mail could not complete the request. Check that Mail is open and the folder and message are still available.")
            }
            return try JSONDecoder().decode(T.self, from: data)
        }.value
    }
}
