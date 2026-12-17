import Foundation
import Testing
@testable import CoincideCore

struct MailReviewTests {
    private func sample(id: String = "1@news.example", host: String = "lists.news.example") -> EmailMessage {
        EmailMessage(from: "News <hello@news.example>", to: ["me@example.org"], subject: "Today", headers: [
            "message-id": "<\(id)>", "list-id": "Daily <daily.news.example>",
            "list-unsubscribe": "<mailto:stop@news.example>, <https://\(host)/remove/personal>",
            "list-unsubscribe-post": "List-Unsubscribe=One-Click",
            "authentication-results": "mx.example.org; dkim=pass header.d=news.example; dmarc=pass header.from=news.example"
        ])
    }

    @Test func oneClickNeedsPassingChecksAndOneFirstPartyEndpoint() throws {
        func request(_ mail: EmailMessage, _ verdict: VerdictKind? = nil) -> URLRequest? {
            MailingList(mail: mail, received: .now, verdict: verdict)?.unsubscribeRequest()
        }
        var mail = sample()
        let post = try #require(request(mail))
        #expect(post.httpMethod == "POST")
        #expect(post.httpBody == Data("List-Unsubscribe=One-Click".utf8))
        #expect(!post.httpShouldHandleCookies)
        #expect(!Prompt.emailText(mail, bodyLimit: 0).contains("/remove/personal"))
        #expect(request(mail, .phishing) == nil)
        #expect(request(mail, .scam) == nil)
        for host in ["news.example.other.org", "othernews.example", "user@news.example", "news.example:444", "127.0.0.1", "[::1]", "localhost"] {
            #expect(request(sample(host: host)) == nil)
        }
        for value in ["<http://news.example/u>", "<mailto:remove@news.example>", "<https://news.example/u>, <https://news.example/v>"] {
            mail.headers["list-unsubscribe"] = value
            #expect(request(mail) == nil)
        }
        for key in ["list-unsubscribe-post", "authentication-results"] {
            mail = sample()
            mail.headers[key] = nil
            #expect(request(mail) == nil)
        }
    }

    @Test func recheckingPhishingWithdrawsOldLink() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try ReviewStore(directory: dir)
        let mail = sample()
        let key = try #require(MailIdentity.key(mail))
        try store.record(mail, key: key, received: .now, verdict: nil)
        let before = try store.subscriptions()
        try store.record(mail, key: key, received: .now, verdict: .phishing)
        let after = try store.subscriptions()
        let stale = try store.beginRequest(before[0])
        #expect(!stale && after[0].count == 1 && !after[0].canRequest)
    }

    @Test func overlappingScansAndIncomingDelivery() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let app = try ReviewStore(directory: dir)
        let incoming = try ReviewStore(directory: dir)
        let mail = sample()
        let key = try #require(MailIdentity.key(mail))
        let now = Date()
        try app.record(mail, key: key, received: now, verdict: nil)
        let initial = try app.checked(key)
        #expect(!initial)
        try incoming.record(mail, key: key, received: now, verdict: .legitimate)
        let checked = try app.checked(key)
        #expect(checked)
        let earlier = sample(id: "2@news.example", host: "old.news.example")
        try app.record(earlier, key: #require(MailIdentity.key(earlier)), received: now.addingTimeInterval(-200), verdict: nil)
        let lists = try app.subscriptions()
        #expect(lists.count == 1 && lists[0].count == 2)
        #expect(lists[0].endpoint?.host == "lists.news.example")
        try incoming.protect(lists[0].id, true)
        let protected = try app.beginRequest(lists[0])
        #expect(!protected)
        try app.protect(lists[0].id, false)
        let confirmed = try app.beginRequest(lists[0])
        let duplicate = try incoming.beginRequest(lists[0])
        #expect(confirmed && !duplicate)
        try app.log(lists[0].id, result: "Request accepted", accepted: true)
        let sent = try incoming.subscriptions()
        #expect(!sent[0].canRequest)
        let first = try app.claim(.movedToJunk, for: key)
        try app.record(mail, key: key, received: now, verdict: .spam)
        let second = try incoming.claim(.movedToJunk, for: key)
        #expect(first && !second)
        try app.clear()
        let empty = try incoming.subscriptions()
        #expect(empty.isEmpty)
    }
}
