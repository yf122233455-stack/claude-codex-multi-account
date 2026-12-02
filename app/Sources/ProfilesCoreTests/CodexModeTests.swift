import Foundation
import ProfilesCore
import XCTest

final class CodexModeTests: XCTestCase {
    static let allTests: [(String, (CodexModeTests) -> () async throws -> Void)] = [
        ("testIsolatedAccountHasNoLinks", testIsolatedAccountHasNoLinks),
        ("testSharedToIsolatedKeepsSharedChats", testSharedToIsolatedKeepsSharedChats),
        ("testIsolatedToSharedRefusedWithOwnChats", testIsolatedToSharedRefusedWithOwnChats),
        ("testIsolatedToSharedWhenEmpty", testIsolatedToSharedWhenEmpty),
        ("testRemoveKeepsSharedChats", testRemoveKeepsSharedChats),
        ("testNameKeyCatchesNearDuplicates", testNameKeyCatchesNearDuplicates),
        ("testSharedLinksInstructions", testSharedLinksInstructions),
        ("testInstructionsMergeAndConflict", testInstructionsMergeAndConflict),
        ("testIsolatedDropsInstructionLinks", testIsolatedDropsInstructionLinks),
    ]

    private func make() throws -> (CodexProfileStorage, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let s = CodexProfileStorage(sharedHome: root.appendingPathComponent("codex"),
                                    profilesDirectory: root.appendingPathComponent("profiles"))
        try FileManager.default.createDirectory(at: s.sharedHome, withIntermediateDirectories: true)
        return (s, root)
    }

    func testIsolatedAccountHasNoLinks() async throws {
        let (s, root) = try make(); defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()
        try s.prepareIsolated(id)
        let fs = FileManager.default
        XCTAssertTrue(fs.fileExists(atPath: s.profileHome(id).path))
        XCTAssertTrue(fs.fileExists(atPath: s.desktopData(id).path))
        XCTAssertNil(try? fs.destinationOfSymbolicLink(atPath: s.profileHome(id).appendingPathComponent("sessions").path))
        XCTAssertEqual(s.isolatedSqliteHome(id), s.profileHome(id))
    }

    func testSharedToIsolatedKeepsSharedChats() async throws {
        let (s, root) = try make(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        let id = UUID()
        try s.prepare(id)
        try Data("chat".utf8).write(to: s.sharedHome.appendingPathComponent("sessions/a.jsonl"))
        try s.makeIsolated(id)
        XCTAssertNil(try? fs.destinationOfSymbolicLink(atPath: s.profileHome(id).appendingPathComponent("sessions").path))
        XCTAssertFalse(fs.fileExists(atPath: s.profileHome(id).appendingPathComponent("sessions").path))
        // The shared history itself is untouched.
        XCTAssertEqual(try Data(contentsOf: s.sharedHome.appendingPathComponent("sessions/a.jsonl")), Data("chat".utf8))
    }

    func testIsolatedToSharedRefusedWithOwnChats() async throws {
        let (s, root) = try make(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        let id = UUID()
        try s.prepareIsolated(id)
        let own = s.profileHome(id).appendingPathComponent("sessions")
        try fs.createDirectory(at: own, withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: own.appendingPathComponent("b.jsonl"))
        var refused = false
        do { try s.makeShared(id) } catch CodexProfileStorage.ModeError.hasOwnHistory { refused = true }
        XCTAssertTrue(refused)
        XCTAssertEqual(try Data(contentsOf: own.appendingPathComponent("b.jsonl")), Data("mine".utf8))
    }

    func testIsolatedToSharedWhenEmpty() async throws {
        let (s, root) = try make(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        let id = UUID()
        try s.prepareIsolated(id)
        try fs.createDirectory(at: s.profileHome(id).appendingPathComponent("sessions"), withIntermediateDirectories: true)
        try s.makeShared(id)
        XCTAssertEqual(try fs.destinationOfSymbolicLink(atPath: s.profileHome(id).appendingPathComponent("sessions").path),
                       s.sharedHome.appendingPathComponent("sessions").path)
    }

    func testRemoveKeepsSharedChats() async throws {
        let (s, root) = try make(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        let shared = UUID(), other = UUID()
        try s.prepare(shared)
        try s.prepareIsolated(other)
        try Data("chat".utf8).write(to: s.sharedHome.appendingPathComponent("sessions/a.jsonl"))
        try Data("login".utf8).write(to: s.profileHome(shared).appendingPathComponent("auth.json"))
        try s.remove(shared)
        XCTAssertFalse(fs.fileExists(atPath: s.profileHome(shared).deletingLastPathComponent().path))
        // Shared chats and other accounts are untouched.
        XCTAssertEqual(try Data(contentsOf: s.sharedHome.appendingPathComponent("sessions/a.jsonl")), Data("chat".utf8))
        XCTAssertTrue(fs.fileExists(atPath: s.profileHome(other).path))
        try s.remove(UUID())   // unknown id: no-op
    }

    func testNameKeyCatchesNearDuplicates() async throws {
        XCTAssertEqual(CodexProfileStorage.nameKey("Codex-B"), CodexProfileStorage.nameKey("Codex B"))
        XCTAssertEqual(CodexProfileStorage.nameKey("codex_b"), CodexProfileStorage.nameKey("CODEX B"))
        XCTAssertFalse(CodexProfileStorage.nameKey("Codex B") == CodexProfileStorage.nameKey("Codex C"))
    }

    func testSharedLinksInstructions() async throws {
        let (s, root) = try make(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        try Data("rules".utf8).write(to: s.sharedHome.appendingPathComponent("AGENTS.md"))
        try fs.createDirectory(at: s.sharedHome.appendingPathComponent("skills/a"), withIntermediateDirectories: true)
        try Data("secret".utf8).write(to: s.sharedHome.appendingPathComponent("config.toml"))
        let id = UUID()
        try s.prepare(id)
        let home = s.profileHome(id)
        XCTAssertEqual(try fs.destinationOfSymbolicLink(atPath: home.appendingPathComponent("AGENTS.md").path),
                       s.sharedHome.appendingPathComponent("AGENTS.md").path)
        XCTAssertEqual(try fs.destinationOfSymbolicLink(atPath: home.appendingPathComponent("skills").path),
                       s.sharedHome.appendingPathComponent("skills").path)
        // Missing in the stock home → not linked; credentials never linked.
        XCTAssertFalse(fs.fileExists(atPath: home.appendingPathComponent("rules").path))
        XCTAssertFalse(fs.fileExists(atPath: home.appendingPathComponent("config.toml").path))
    }

    func testInstructionsMergeAndConflict() async throws {
        let (s, root) = try make(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        let id = UUID()
        let home = s.profileHome(id)
        try fs.createDirectory(at: s.sharedHome.appendingPathComponent("skills/.system"), withIntermediateDirectories: true)
        try fs.createDirectory(at: home.appendingPathComponent("skills/.system"), withIntermediateDirectories: true)
        try fs.createDirectory(at: home.appendingPathComponent("skills/mine"), withIntermediateDirectories: true)
        try Data("shared".utf8).write(to: s.sharedHome.appendingPathComponent("AGENTS.md"))
        try Data("own".utf8).write(to: home.appendingPathComponent("AGENTS.md"))
        try s.prepare(id)
        // Own skill merged into the shared folder, Codex's bundled copy dropped, then linked.
        XCTAssertTrue(fs.fileExists(atPath: s.sharedHome.appendingPathComponent("skills/mine").path))
        XCTAssertNotNil(try? fs.destinationOfSymbolicLink(atPath: home.appendingPathComponent("skills").path))
        // A different AGENTS.md is kept as is and reported.
        XCTAssertEqual(try Data(contentsOf: home.appendingPathComponent("AGENTS.md")), Data("own".utf8))
        XCTAssertEqual(s.linkInstructions(id), ["AGENTS.md"])
        XCTAssertEqual(try Data(contentsOf: s.sharedHome.appendingPathComponent("AGENTS.md")), Data("shared".utf8))
    }

    func testIsolatedDropsInstructionLinks() async throws {
        let (s, root) = try make(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        try fs.createDirectory(at: s.sharedHome.appendingPathComponent("skills/a"), withIntermediateDirectories: true)
        let id = UUID()
        try s.prepare(id)
        try s.makeIsolated(id)
        XCTAssertFalse(fs.fileExists(atPath: s.profileHome(id).appendingPathComponent("skills").path))
        XCTAssertTrue(fs.fileExists(atPath: s.sharedHome.appendingPathComponent("skills/a").path))
    }
}
