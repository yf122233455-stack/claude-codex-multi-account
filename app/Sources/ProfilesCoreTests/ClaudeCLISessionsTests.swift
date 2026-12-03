import Foundation
import ProfilesCore
import XCTest

final class ClaudeCLISessionsTests: XCTestCase {
    static let allTests: [(String, (ClaudeCLISessionsTests) -> () async throws -> Void)] = [
        ("testFindsClaudeAncestor", testFindsClaudeAncestor),
        ("testNoClaudeAncestor", testNoClaudeAncestor),
        ("testMarkAndLive", testMarkAndLive),
    ]

    func testFindsClaudeAncestor() async throws {
        // helper(300) ← sh(200) ← claude(100) ← zsh(50)
        let table: [Int32: (ppid: Int32, name: String)] = [300: (200, "ProfilesStatusL"), 200: (100, "sh"),
                                                           100: (50, "claude"), 50: (1, "zsh")]
        XCTAssertEqual(ClaudeCLISessions.claudeAncestor(of: 300, info: { table[$0] }), 100)
        XCTAssertTrue(ClaudeCLISessions.isClaudeName("/Users/x/.local/bin/claude"))
        XCTAssertFalse(ClaudeCLISessions.isClaudeName("Claude"))
    }

    func testNoClaudeAncestor() async throws {
        let table: [Int32: (ppid: Int32, name: String)] = [300: (200, "sh"), 200: (1, "zsh")]
        XCTAssertNil(ClaudeCLISessions.claudeAncestor(of: 300, info: { table[$0] }))
    }

    func testMarkAndLive() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        XCTAssertEqual(ClaudeCLISessions.live(in: dir, isAlive: { _ in true }), [])
        ClaudeCLISessions.mark(pid: 100, in: dir)
        ClaudeCLISessions.mark(pid: 100, in: dir)
        ClaudeCLISessions.mark(pid: 200, in: dir)
        XCTAssertEqual(ClaudeCLISessions.live(in: dir, isAlive: { $0 == 100 }), [100])
        // The ended session's marker is gone.
        let left = try FileManager.default.contentsOfDirectory(atPath: ClaudeCLISessions.folder(in: dir).path)
        XCTAssertEqual(left, ["100"])
    }
}
