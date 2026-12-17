import CoincideCore
import Foundation
import Observation

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}

@MainActor @Observable
final class SubscriptionModel {
    var items = [MailingList]()
    var selected = Set<String>()
    var review = [MailingList]()
    var sending = false
    var status = ""
    var problem: String?

    func refresh() {
        guard !sending else { return }
        do {
            items = try ReviewStore(directory: SharedGroup.directory()).subscriptions()
            selected.formIntersection(items.filter(\.canRequest).map(\.id))
            problem = nil
        } catch { problem = error.localizedDescription }
    }

    func protect(_ item: MailingList) {
        do {
            try ReviewStore(directory: SharedGroup.directory()).protect(item.id, !item.protected)
            refresh()
        } catch { problem = error.localizedDescription }
    }

    func clear() {
        guard !sending else { return }
        do {
            try ReviewStore(directory: SharedGroup.directory()).clear()
            status = ""
            refresh()
        } catch { problem = error.localizedDescription }
    }

    func sendConfirmed() async {
        guard !sending, !review.isEmpty else { return }
        sending = true
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        defer {
            session.invalidateAndCancel()
            sending = false
            review = []
            selected = []
        }
        var accepted = 0
        do {
            let store = try ReviewStore(directory: SharedGroup.directory())
            for (index, item) in review.enumerated() {
                status = "Request \(index + 1) of \(review.count)…"
                guard let request = item.unsubscribeRequest(), try store.beginRequest(item) else { continue }
                let result: String
                let ok: Bool
                do {
                    let (_, response) = try await session.bytes(for: request)
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    ok = (200...299).contains(code)
                    result = ok ? "Request accepted" : "Rejected (HTTP \(code))"
                } catch {
                    ok = false
                    result = "No confirmation. Check with the sender."
                }
                try store.log(item.id, result: result, accepted: ok)
                if ok { accepted += 1 }
            }
            status = "\(accepted) of \(review.count) requests accepted. Check each list for its status."
            items = try store.subscriptions()
        } catch {
            status = ""
            problem = error.localizedDescription
        }
    }
}
