import Foundation
import Testing
@testable import CoincideCore

private struct SaysSpam: SpamClassifier {
    func classify(_ email: EmailMessage, settings: Settings) async throws -> Verdict {
        Verdict(kind: .spam, reason: "Model said so.")
    }
}

struct MailMovesTests {
    private func entry(_ action: ActionTaken, id: String = "1@x", sender: String = "Ann <Ann@Shop.example>") -> HistoryEntry {
        HistoryEntry(sender: sender, subject: "Hi", verdict: nil, reason: "", action: action, source: "x", messageID: id)
    }

    @Test func movingOutOfJunkAllowsThatAddress() {
        let entries = [entry(.movedToJunk)]
        var moves = MailMoves(), settings = Settings()
        #expect(moves.isWaitingForJunk(entries))
        let first = moves.look(inJunk: ["1@x"], entries: entries, settings: &settings)
        #expect(!first && !moves.isWaitingForJunk(entries) && settings == Settings())
        // Survives a restart of the app.
        moves = MailMoves(handled: moves.handled, seenInJunk: moves.seenInJunk)
        let left = moves.look(inJunk: [], entries: entries, settings: &settings)
        #expect(left)
        moves.look(inInbox: ["1@x"], junk: [], entries: entries, settings: &settings)
        #expect(settings.allowedFromJunk == ["ann@shop.example"])
        #expect(settings.corrections.map(\.wanted) == [true] && settings.corrections[0].origin == .mail)
        #expect(settings.neverSpam.isEmpty)
        // Once learned, the Inbox is not read again for it.
        let again = moves.look(inJunk: [], entries: entries, settings: &settings)
        #expect(!again)
    }

    @Test func aMessageMailNeverJunkedDoesNotCount() {
        let entries = [entry(.movedToJunk)]
        var moves = MailMoves(), settings = Settings()
        let needsInbox = moves.look(inJunk: [], entries: entries, settings: &settings)
        moves.look(inInbox: ["1@x"], junk: [], entries: entries, settings: &settings)
        #expect(!needsInbox && settings == Settings())
    }

    @Test func aCopyStillInJunkDoesNotCount() {
        let entries = [entry(.movedToJunk)]
        var moves = MailMoves(), settings = Settings()
        _ = moves.look(inJunk: ["1@x"], entries: entries, settings: &settings)
        moves.look(inInbox: ["1@x"], junk: ["1@x"], entries: entries, settings: &settings)
        #expect(settings == Settings())
    }

    @Test func deletedMailStopsBeingLookedFor() {
        let entries = [entry(.movedToJunk)]
        var moves = MailMoves(), settings = Settings()
        _ = moves.look(inJunk: ["1@x"], entries: entries, settings: &settings)
        var reads = 0
        for _ in 0..<10 where moves.look(inJunk: [], entries: entries, settings: &settings) {
            reads += 1
            moves.look(inInbox: [], junk: [], entries: entries, settings: &settings)
        }
        #expect(reads == MailMoves.patience && settings == Settings())
    }

    @Test func activityCorrectionThenMovingStillAllowsTheSender() {
        let junked = entry(.movedToJunk)
        var moves = MailMoves(), settings = Settings()
        settings.corrections = [Correction(entry: junked, wanted: true, origin: .app)]
        _ = moves.look(inJunk: ["1@x"], entries: [junked], settings: &settings)
        moves.look(inInbox: ["1@x"], junk: [], entries: [junked], settings: &settings)
        #expect(settings.allowedFromJunk == ["ann@shop.example"] && settings.corrections.count == 1)
    }

    @Test func movingIntoJunkTakesTheAddressBack() {
        var moves = MailMoves(), settings = Settings()
        settings.allowedFromJunk = ["ann@shop.example", "bob@shop.example"]
        let needsInbox = moves.look(inJunk: ["2@x", "3@x"], entries: [entry(.kept, id: "2@x"), entry(.failed, id: "3@x")], settings: &settings)
        #expect(!needsInbox && settings.allowedFromJunk == ["bob@shop.example"])
        #expect(settings.corrections.map(\.wanted) == [false])
    }

    @Test func allowedSendersMustBeVerified() async {
        var settings = Settings()
        settings.allowedFromJunk = ["ann@shop.example"]
        func action(_ from: String, _ auth: String?, _ change: (inout Settings) -> Void = { _ in }) async -> ActionTaken {
            var s = settings
            change(&s)
            let headers = auth.map { ["authentication-results": $0] } ?? [:]
            return await FilterEngine(settings: s, classifier: SaysSpam())
                .evaluate(EmailMessage(from: from, subject: "Hi", headers: headers)).entry.action
        }
        let pass = "mx.example; spf=pass smtp.mailfrom=shop.example; dmarc=pass header.from=shop.example"
        #expect(await action("Ann <Ann@shop.example>", pass) == .kept)
        #expect(await action("bob@shop.example", pass) == .movedToJunk)
        #expect(await action("ann@shop.example", nil) == .movedToJunk)
        #expect(await action("ann@shop.example", pass) { $0.alwaysSpam = ["shop.example"] } == .movedToJunk)
    }

    @Test func verifiedSenderNeedsItsOwnDomain() {
        func verified(_ auth: String) -> Bool {
            EmailSignals.isVerifiedSender(EmailMessage(from: "ann@shop.example", subject: "", headers: ["authentication-results": auth]))
        }
        // Gmail, Exchange, and iCloud, which sends one header per check.
        #expect(verified("mx.google.com; dkim=pass header.i=@shop.example header.s=k1; spf=pass (google.com: ok) smtp.mailfrom=x@mail.example; dmarc=pass (p=NONE) header.from=shop.example"))
        #expect(verified("spf=pass (sender IP is 1.2.3.4) smtp.mailfrom=shop.example; dkim=pass (signature was verified) header.d=shop.example;dmarc=pass action=none header.from=shop.example;compauth=pass reason=100"))
        #expect(verified("bimi.icloud.com; bimi=skipped, dmarc.icloud.com; dmarc=pass header.from=shop.example, spf.icloud.com; spf=fail smtp.mailfrom=x"))
        // No DMARC record, but signed by the sender's own domain.
        #expect(verified("mx.example; dmarc=none; dkim=pass header.d=mail.shop.example"))
        // Someone else's domain passing proves nothing about this address.
        #expect(!verified("mx.example; spf=pass smtp.mailfrom=evil.example; dkim=pass header.d=evil.test"))
        #expect(!verified("mx.example; dkim=pass header.d=shop.example; dmarc=fail header.from=shop.example"))
        #expect(!verified("mx.example; dmarc=pass header.from=evil.test"))
        #expect(!verified("mx.example; spf=pass (x; dmarc=pass header.from=shop.example) smtp.mailfrom=evil.test"))
        #expect(!verified("mx.example; dkim=fail header.d=shop.example"))
    }

    @Test func learningIsOnUnlessItWasTurnedOff() throws {
        func decoded(_ json: String) throws -> Settings { try JSONDecoder().decode(Settings.self, from: Data(json.utf8)) }
        #expect(try decoded("{}").learnFromMail)
        #expect(try !decoded(#"{"learnFromMail":false}"#).learnFromMail)
        var settings = Settings()
        settings.allowedFromJunk = ["a@b.example"]
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)) == settings)
    }
}
