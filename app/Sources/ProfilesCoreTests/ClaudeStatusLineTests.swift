import Foundation
import ProfilesCore
import XCTest

final class ClaudeStatusLineTests: XCTestCase {
    static let allTests: [(String, (ClaudeStatusLineTests) -> () async throws -> Void)] = [
        ("testParsesRateLimits", testParsesRateLimits),
        ("testNoRateLimits", testNoRateLimits),
        ("testSaveAndRead", testSaveAndRead),
        ("testInstallKeepsOtherSettings", testInstallKeepsOtherSettings),
        ("testNeverReplacesForeignStatusLine", testNeverReplacesForeignStatusLine),
        ("testUpdatesAndRemovesOurs", testUpdatesAndRemovesOurs),
        ("testUnreadableSettingsUntouched", testUnreadableSettingsUntouched),
    ]

    static let input = #"{"model":{"id":"x"},"rate_limits":{"five_hour":{"used_percentage":12.4,"resets_at":1800000000},"seven_day":{"used_percentage":76,"resets_at":1800300000}}}"#

    private func tempDir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private func settings(_ dir: URL) -> [String: Any] {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("settings.json")),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    func testParsesRateLimits() async throws {
        let now = Date(timeIntervalSince1970: 1_799_990_000)
        guard let u = ClaudeStatusLine.usage(fromStatusInput: Data(Self.input.utf8), now: now) else { return XCTFail("no usage") }
        XCTAssertEqual(u.primary?.usedPercent, 12.4)
        XCTAssertEqual(u.primary?.windowMinutes, 300)
        XCTAssertEqual(u.secondary?.windowMinutes, 10080)
        XCTAssertEqual(u.secondary?.resetsAt, Date(timeIntervalSince1970: 1800300000))
        XCTAssertEqual(u.observedAt, now)
        XCTAssertEqual(ClaudeStatusLine.render(u, now: now), "5h 12% · 7d 76%")
    }

    func testNoRateLimits() async throws {
        XCTAssertNil(ClaudeStatusLine.usage(fromStatusInput: Data(#"{"model":{"id":"x"}}"#.utf8)))
        XCTAssertNil(ClaudeStatusLine.usage(fromStatusInput: Data("garbage".utf8)))
        XCTAssertEqual(ClaudeStatusLine.render(nil), "")
    }

    func testSaveAndRead() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        XCTAssertNil(ClaudeStatusLine.read(in: dir))
        let u = try XCTUnwrapUsage(ClaudeStatusLine.usage(fromStatusInput: Data(Self.input.utf8)))
        try ClaudeStatusLine.save(u, in: dir)
        XCTAssertEqual(ClaudeStatusLine.read(in: dir), u)
    }

    func testInstallKeepsOtherSettings() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try Data(#"{"model":"opus","env":{"A":"1"}}"#.utf8).write(to: dir.appendingPathComponent("settings.json"))
        XCTAssertEqual(try ClaudeStatusLine.apply(enabled: true, helper: "/App/ProfilesStatusLine", configDir: dir), .installed)
        let s = settings(dir)
        XCTAssertEqual(s["model"] as? String, "opus")
        let line = s["statusLine"] as? [String: Any]
        XCTAssertEqual(line?["type"] as? String, "command")
        XCTAssertEqual(line?["command"] as? String, "'/App/ProfilesStatusLine' '\(dir.path)'")
        XCTAssertEqual(try ClaudeStatusLine.apply(enabled: true, helper: "/App/ProfilesStatusLine", configDir: dir), .unchanged)
    }

    func testNeverReplacesForeignStatusLine() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let mine = #"{"statusLine":{"type":"command","command":"~/my-line.sh"}}"#
        try Data(mine.utf8).write(to: dir.appendingPathComponent("settings.json"))
        XCTAssertEqual(try ClaudeStatusLine.apply(enabled: true, helper: "/App/ProfilesStatusLine", configDir: dir), .foreign)
        XCTAssertEqual(try ClaudeStatusLine.apply(enabled: false, helper: "/App/ProfilesStatusLine", configDir: dir), .foreign)
        XCTAssertEqual((settings(dir)["statusLine"] as? [String: Any])?["command"] as? String, "~/my-line.sh")
    }

    func testUpdatesAndRemovesOurs() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        try ClaudeStatusLine.apply(enabled: true, helper: "/Old/ProfilesStatusLine", configDir: dir)
        // The app moved: our own entry follows it.
        XCTAssertEqual(try ClaudeStatusLine.apply(enabled: true, helper: "/New/ProfilesStatusLine", configDir: dir), .installed)
        XCTAssertTrue(((settings(dir)["statusLine"] as? [String: Any])?["command"] as? String ?? "").hasPrefix("'/New/"))
        XCTAssertEqual(try ClaudeStatusLine.apply(enabled: false, helper: "/New/ProfilesStatusLine", configDir: dir), .removed)
        XCTAssertNil(settings(dir)["statusLine"])
    }

    func testUnreadableSettingsUntouched() async throws {
        let dir = try tempDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("settings.json")
        try Data("{ not json".utf8).write(to: file)
        do {
            try ClaudeStatusLine.apply(enabled: true, helper: "/App/ProfilesStatusLine", configDir: dir)
            XCTFail("should refuse")
        } catch {
            XCTAssertEqual(error as? ClaudeStatusLine.InstallError, .unreadable)
        }
        XCTAssertEqual(try String(contentsOf: file), "{ not json")
    }

    private func XCTUnwrapUsage(_ u: CodexUsage?) throws -> CodexUsage {
        guard let u else { throw ClaudeStatusLine.InstallError.unreadable }
        return u
    }
}
