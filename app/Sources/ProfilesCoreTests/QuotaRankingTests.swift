import Foundation
import ProfilesCore
import XCTest

final class QuotaRankingTests: XCTestCase {
    static let allTests: [(String, (QuotaRankingTests) -> () async throws -> Void)] = [
        ("testHeadroomIsTighterWindow", testHeadroomIsTighterWindow),
        ("testRankAndSuggest", testRankAndSuggest),
        ("testNothingLeftMeansNoSuggestion", testNothingLeftMeansNoSuggestion),
    ]

    let now = Date(timeIntervalSince1970: 1000)

    func usage(_ five: Double, _ week: Double) -> CodexUsage {
        CodexUsage(primary: .init(usedPercent: five, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 5000)),
                   secondary: .init(usedPercent: week, windowMinutes: 10080, resetsAt: Date(timeIntervalSince1970: 9000)),
                   plan: nil, observedAt: now)
    }

    func testHeadroomIsTighterWindow() async throws {
        XCTAssertEqual(usage(12, 76).headroom(at: now), 24)
        XCTAssertEqual(usage(93, 10).headroom(at: now), 7)
        // A window whose reset has passed counts as unused.
        XCTAssertEqual(usage(93, 10).headroom(at: Date(timeIntervalSince1970: 6000)), 90)
        XCTAssertNil(CodexUsage(primary: nil, secondary: nil, plan: nil, observedAt: now).headroom(at: now))
    }

    func testRankAndSuggest() async throws {
        let a = QuotaAccount(id: "a", name: "A", product: .claude, usage: usage(41, 63))   // 37 left
        let b = QuotaAccount(id: "b", name: "B", product: .codex, usage: usage(3, 20))     // 80 left
        let c = QuotaAccount(id: "c", name: "C", product: .claude, usage: usage(93, 88))   // 7 left
        let d = QuotaAccount(id: "d", name: "D", product: .codex, usage: nil)
        let r = QuotaRanking.rank([a, b, c, d], now: now)
        XCTAssertEqual(r.ranked.map(\.id), ["b", "a", "c"])
        XCTAssertEqual(r.unknown.map(\.id), ["d"])
        XCTAssertEqual(QuotaRanking.suggestion([a, b, c, d], now: now)?.id, "b")
        XCTAssertEqual(QuotaRanking.tightest([a, b, c, d], now: now)?.id, "c")
    }

    func testNothingLeftMeansNoSuggestion() async throws {
        let a = QuotaAccount(id: "a", name: "A", product: .claude, usage: usage(100, 50))
        XCTAssertNil(QuotaRanking.suggestion([a], now: now))
        XCTAssertNil(QuotaRanking.suggestion([], now: now))
    }
}
