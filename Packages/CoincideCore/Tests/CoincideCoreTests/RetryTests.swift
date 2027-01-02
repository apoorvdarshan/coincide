import Foundation
import FoundationModels
import Testing
@testable import CoincideCore

struct RetryTests {
    private let woke = Date(timeIntervalSince1970: 1_000_000)

    private func failed(_ secondsBeforeWake: Double, id: String? = "1@x") -> HistoryEntry {
        let date = woke.addingTimeInterval(-secondsBeforeWake)
        return HistoryEntry(date: date, sender: "a@b.example", subject: "Hi", verdict: nil, reason: "slow", action: .failed,
                            source: "x", messageID: id, received: date)
    }

    private func due(_ entries: [HistoryEntry], corrected: Set<UUID> = []) -> [UUID] {
        Retries.due(entries, wokeAt: woke, corrected: corrected).map(\.id)
    }

    @Test func onlyRecentUnsettledFailuresAreTriedAgain() {
        let night = failed(3600), inFlight = failed(-60)
        var kept = failed(60)
        kept.action = .kept
        #expect(due([inFlight, night]) == [inFlight.id, night.id])
        #expect(due([kept, failed(25 * 3600), failed(-600), failed(60, id: nil)]).isEmpty)
        #expect(due([night], corrected: [night.id]).isEmpty)
        #expect(due((0..<9).map { failed(Double($0)) }).count == Retries.roundLimit)
    }

    @Test func oneTryEachWakeUpToTheLimit() {
        var entry = failed(3600)
        entry = entry.triedAgain(entry, at: woke.addingTimeInterval(40))
        #expect(due([entry]).isEmpty)
        #expect(Retries.due([entry], wokeAt: woke.addingTimeInterval(600), corrected: []).count == 1)
        entry.tries = Retries.limit
        #expect(Retries.due([entry], wokeAt: woke.addingTimeInterval(600), corrected: []).isEmpty)
    }

    @Test func mailThatNeverGotALineIsCheckedOnce() {
        func arrival(_ id: String, _ secondsBeforeWake: Double) -> Retries.Arrival {
            .init(messageID: id, sender: "a@b.example", subject: "Hi", received: woke.addingTimeInterval(-secondsBeforeWake))
        }
        let known = failed(60)
        let missed = Retries.missed([arrival("<1@X>", 60), arrival("<2@x>", 50), arrival("2@x", 50), arrival("3@x", 5000), arrival("", 5)],
                                    known: [known])
        #expect(missed.map(\.messageID) == ["3@x", "2@x"])
        #expect(missed.allSatisfy { $0.action == .failed })
        #expect(due(missed).count == 2)
        #expect(Retries.start(sleptAt: woke.addingTimeInterval(-3600), wokeAt: woke) == woke.addingTimeInterval(-3900))
        #expect(Retries.start(sleptAt: woke.addingTimeInterval(-90 * 3600), wokeAt: woke) == woke.addingTimeInterval(-24 * 3600))
    }

    @Test func aNewResultTakesTheOldLinesPlace() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let app = HistoryStore(directory: dir), mail = HistoryStore(directory: dir)
        let first = failed(60), second = failed(30, id: "2@x")
        mail.append(first)
        mail.append(second)
        var result = failed(0, id: nil)
        result.action = .movedToJunk
        result.verdict = .spam
        app.append(first.triedAgain(result))
        let entries = mail.load()
        #expect(entries.map(\.id) == [second.id, first.id])
        #expect(entries[1].action == .movedToJunk && entries[1].verdict == .spam && entries[1].tries == 1)
        #expect(entries[1].messageID == "1@x" && entries[1].date == first.date)
    }

    private func limits(throwing error: Error) async -> (asked: [Int], error: FilterError?) {
        var asked: [Int] = []
        do {
            _ = try await AppleIntelligenceClassifier.shorteningIfNeeded(3000) { limit in
                asked.append(limit)
                if limit > 600 { throw error }
                return Verdict(kind: .spam, reason: "r")
            }
            return (asked, nil)
        } catch {
            return (asked, error as? FilterError)
        }
    }

    private let declined = FilterError.modelUnavailable("Apple Intelligence declined to read this email")

    @Test func longMailIsShortened() async {
        let old = await limits(throwing: LanguageModelSession.GenerationError.exceededContextWindowSize(.init(debugDescription: "")))
        #expect(old.asked == [3000, 600] && old.error == nil)
        let refused = await limits(throwing: LanguageModelSession.GenerationError.guardrailViolation(.init(debugDescription: "")))
        #expect(refused.asked == [3000] && refused.error == declined)
    }

    #if compiler(>=6.4)
    @Test func longMailIsShortenedOnMacOS27() async {
        guard #available(macOS 27.0, *) else { return }
        let new = await limits(throwing: LanguageModelError.contextSizeExceeded(.init(contextSize: 4096, tokenCount: 5000, debugDescription: "")))
        #expect(new.asked == [3000, 600] && new.error == nil)
        let refused = await limits(throwing: LanguageModelError.guardrailViolation(.init(debugDescription: "")))
        #expect(refused.asked == [3000] && refused.error == declined)
    }
    #endif
}
