import Foundation
import ProfilesCore
import XCTest

final class CodexUsageTests: XCTestCase {
    static let allTests: [(String, (CodexUsageTests) -> () async throws -> Void)] = [
        ("testParsesTokenCountLine", testParsesTokenCountLine),
        ("testIgnoresOtherLines", testIgnoresOtherLines),
        ("testResetWindowReadsZero", testResetWindowReadsZero),
        ("testReaderFindsNewestEvent", testReaderFindsNewestEvent),
        ("testOwnerIsAccountRunningAtThatTime", testOwnerIsAccountRunningAtThatTime),
        ("testLaunchLogDedupesAndCaps", testLaunchLogDedupesAndCaps),
    ]

    static let line = #"{"timestamp":"2026-11-29T06:53:59.819Z","type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":{"limit_id":"codex","primary":{"used_percent":3.0,"window_minutes":300,"resets_at":1795953111},"secondary":{"used_percent":85.0,"window_minutes":10080,"resets_at":1796059564},"plan_type":"plus"}}}"#

    func testParsesTokenCountLine() async throws {
        guard let u = CodexUsage.parse(line: Substring(Self.line)) else { return XCTFail("no usage") }
        XCTAssertEqual(u.primary?.usedPercent, 3)
        XCTAssertEqual(u.primary?.windowMinutes, 300)
        XCTAssertEqual(u.secondary?.usedPercent, 85)
        XCTAssertEqual(u.secondary?.resetsAt, Date(timeIntervalSince1970: 1796059564))
        XCTAssertEqual(u.plan, "plus")
        XCTAssertTrue(u.observedAt > Date(timeIntervalSince1970: 1795000000))
    }

    func testIgnoresOtherLines() async throws {
        XCTAssertNil(CodexUsage.parse(line: #"{"type":"event_msg","payload":{"type":"agent_message"}}"#))
        XCTAssertNil(CodexUsage.parse(line: #"{"payload":{"type":"token_count","rate_limits":{}}}"#))
        XCTAssertNil(CodexUsage.parse(line: "not json rate_limits"))
    }

    func testResetWindowReadsZero() async throws {
        let w = CodexUsage.Window(usedPercent: 90, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 100))
        XCTAssertEqual(w.used(at: Date(timeIntervalSince1970: 50)), 90)
        XCTAssertEqual(w.used(at: Date(timeIntervalSince1970: 200)), 0)
    }

    func testReaderFindsNewestEvent() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let day = root.appendingPathComponent("sessions/2026/11/29")
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        let older = Self.line.replacingOccurrences(of: "\"used_percent\":3.0", with: "\"used_percent\":1.0")
        try Data((older + "\n" + Self.line + "\n" + #"{"type":"event_msg","payload":{"type":"agent_message"}}"# + "\n").utf8)
            .write(to: day.appendingPathComponent("rollout-a.jsonl"))
        guard let u = CodexUsageReader(home: root).latest() else { return XCTFail("no usage") }
        XCTAssertEqual(u.primary?.usedPercent, 3)
        XCTAssertNil(CodexUsageReader(home: root.appendingPathComponent("missing")).latest())
    }

    func testOwnerIsAccountRunningAtThatTime() async throws {
        let u = CodexUsage(primary: nil, secondary: nil, plan: nil, observedAt: Date(timeIntervalSince1970: 1000))
        let log = [CodexLaunchMark(id: "a", since: Date(timeIntervalSince1970: 500)),
                   CodexLaunchMark(id: "b", since: Date(timeIntervalSince1970: 900)),
                   CodexLaunchMark(id: "stock", since: Date(timeIntervalSince1970: 1500))]
        XCTAssertEqual(codexUsageOwner(of: u, launches: log), "b")
        // Nothing known before the event → the stock login.
        XCTAssertEqual(codexUsageOwner(of: u, launches: [CodexLaunchMark(id: "c", since: Date(timeIntervalSince1970: 2000))]), "stock")
        XCTAssertEqual(codexUsageOwner(of: u, launches: []), "stock")
    }

    func testLaunchLogDedupesAndCaps() async throws {
        let m = CodexLaunchMark(id: "a", since: Date(timeIntervalSince1970: 1))
        var log = codexRecordLaunch(m, in: [])
        log = codexRecordLaunch(m, in: log)
        XCTAssertEqual(log.count, 1)
        for i in 2...10 { log = codexRecordLaunch(CodexLaunchMark(id: "x", since: Date(timeIntervalSince1970: Double(i))), in: log, limit: 5) }
        XCTAssertEqual(log.count, 5)
        XCTAssertEqual(log.last?.since, Date(timeIntervalSince1970: 10))
    }
}
