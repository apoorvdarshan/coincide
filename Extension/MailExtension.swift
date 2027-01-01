import CoincideCore
import Foundation
import MailKit

/// Mail loads this class and asks it for the handler that judges incoming messages.
final class MailExtension: NSObject, MEExtension {
    func handlerForMessageActions() -> MEMessageActionHandler {
        MessageActionHandler.shared
    }
}

final class MessageActionHandler: NSObject, MEMessageActionHandler {
    static let shared = MessageActionHandler()

    private let directory = SharedGroup.directory()
    private lazy var settingsStore = SettingsStore(directory: directory)
    private lazy var history = HistoryStore(directory: directory)
    private lazy var heartbeat = ExtensionHeartbeat(directory: directory)

    /// Messages we already asked Mail to send again with their text, so we ask only once.
    private var askedForBody = Set<String>()
    private let lock = NSLock()

    /// Mail fetches these before calling us. They tell a model a lot about bulk and forged mail.
    var requiredHeaders: [String] {
        ["reply-to", "return-path", "authentication-results", "received-spf", "list-unsubscribe",
         "list-id", "list-unsubscribe-post", "delivered-to", "precedence", "x-spam-status", "x-spam-flag", "x-mailer", "message-id", "in-reply-to", "references"]
    }

    func decideAction(for message: MEMessage, completionHandler: @escaping (MEMessageActionDecision?) -> Void) {
        heartbeat.beat()
        let settings = settingsStore.load()
        guard settings.enabled, message.state == .received else {
            completionHandler(nil)
            return
        }
        if settings.sendBody, message.rawData == nil, shouldAskForBody(message) {
            completionHandler(MEMessageActionDecision.invokeAgainWithBody)
            return
        }
        let email = Self.email(from: message, includeBody: settings.sendBody)
        let engine = FilterEngine(settings: settings, keys: SharedGroup.keys)
        let history = history
        Task {
            var decision = await engine.evaluate(email)
            decision.entry.received = message.__dateReceived
            history.append(decision.entry)
            if let key = MailIdentity.key(email) {
                do {
                    let store = try ReviewStore(directory: directory)
                    try store.record(email, key: key, received: decision.entry.date, verdict: decision.entry.verdict)
                } catch {
                    NSLog("Coincide: could not record message for scan deduplication and subscriptions.")
                }
            }
            switch decision.outcome {
            case .keep:
                completionHandler(nil)
            case .moveToJunk:
                completionHandler(MEMessageActionDecision.action(.moveToJunk))
            case .flag:
                completionHandler(MEMessageActionDecision.action(.flag(.orange)))
            }
        }
    }

    private func shouldAskForBody(_ message: MEMessage) -> Bool {
        let id = message.headers?["message-id"]?.first ?? ""
        let key = "\(message.fromAddress.rawString)|\(message.subject)|\(id)"
        lock.lock()
        defer { lock.unlock() }
        if askedForBody.count > 2000 { askedForBody.removeAll() }
        return askedForBody.insert(key).inserted
    }

    static func email(from message: MEMessage, includeBody: Bool) -> EmailMessage {
        var headers: [String: String] = [:]
        for (name, values) in message.headers ?? [:] {
            headers[name.lowercased()] = values.joined(separator: ", ")
        }
        var body = ""
        if let raw = message.rawData {
            let parsed = MIMEParser.parse(raw)
            if includeBody { body = parsed.text }
            headers.merge(parsed.headers) { current, _ in current }
        }
        return EmailMessage(
            from: message.fromAddress.rawString,
            to: message.toAddresses.map(\.rawString),
            subject: message.subject,
            headers: headers,
            body: body
        )
    }
}
