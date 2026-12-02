import Foundation
import ProfilesCore
import XCTest

final class ClaudeCodeStorageTests: XCTestCase {
    static let allTests: [(String, (ClaudeCodeStorageTests) -> () async throws -> Void)] = [
        ("testLinksRecordsButNotLogin", testLinksRecordsButNotLogin),
        ("testMergesExistingProfileRecords", testMergesExistingProfileRecords),
        ("testConflictLeavesProfileUntouched", testConflictLeavesProfileUntouched),
        ("testRecentProjectsNewestFirst", testRecentProjectsNewestFirst),
        ("testClaudeCommandScript", testClaudeCommandScript),
        ("testSeparateDropsLinksKeepsShared", testSeparateDropsLinksKeepsShared),
        ("testSharedRefusedWithOwnHistory", testSharedRefusedWithOwnHistory),
        ("testSharedWhenEmpty", testSharedWhenEmpty),
        ("testRecentProjectsInSeparateHome", testRecentProjectsInSeparateHome),
    ]

    private func makeStorage() throws -> (ClaudeCodeStorage, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let s = ClaudeCodeStorage(sharedHome: root.appendingPathComponent("claude"),
                                  instancesRoot: root.appendingPathComponent("instances"))
        try FileManager.default.createDirectory(at: s.sharedHome, withIntermediateDirectories: true)
        return (s, root)
    }

    func testLinksRecordsButNotLogin() async throws {
        let (s, root) = try makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        let home = s.profileHome("work")
        try fs.createDirectory(at: home, withIntermediateDirectories: true)
        try Data("{\"secret\":1}".utf8).write(to: home.appendingPathComponent(".claude.json"))
        try s.prepare("work")
        try s.prepare("work")   // idempotent
        XCTAssertEqual(try fs.destinationOfSymbolicLink(atPath: home.appendingPathComponent("projects").path),
                       s.sharedHome.appendingPathComponent("projects").path)
        XCTAssertEqual(try fs.destinationOfSymbolicLink(atPath: home.appendingPathComponent("history.jsonl").path),
                       s.sharedHome.appendingPathComponent("history.jsonl").path)
        // A session written through the profile lands in the shared store.
        let p = home.appendingPathComponent("projects/-tmp-x")
        try fs.createDirectory(at: p, withIntermediateDirectories: true)
        try Data("t".utf8).write(to: p.appendingPathComponent("a.jsonl"))
        XCTAssertTrue(fs.fileExists(atPath: s.sharedHome.appendingPathComponent("projects/-tmp-x/a.jsonl").path))
        // Login state stays the profile's own, untouched and unlinked.
        XCTAssertNil(try? fs.destinationOfSymbolicLink(atPath: home.appendingPathComponent(".claude.json").path))
        XCTAssertEqual(try Data(contentsOf: home.appendingPathComponent(".claude.json")), Data("{\"secret\":1}".utf8))
        XCTAssertFalse(fs.fileExists(atPath: s.sharedHome.appendingPathComponent(".claude.json").path))
    }

    func testMergesExistingProfileRecords() async throws {
        let (s, root) = try makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        let home = s.profileHome("work")
        try fs.createDirectory(at: home.appendingPathComponent("projects/-own"), withIntermediateDirectories: true)
        try Data("own".utf8).write(to: home.appendingPathComponent("projects/-own/s.jsonl"))
        try Data("{\"project\":\"/a\"}\n".utf8).write(to: s.sharedHome.appendingPathComponent("history.jsonl"))
        try Data("{\"project\":\"/b\"}\n".utf8).write(to: home.appendingPathComponent("history.jsonl"))
        try s.prepare("work")
        XCTAssertEqual(try Data(contentsOf: s.sharedHome.appendingPathComponent("projects/-own/s.jsonl")), Data("own".utf8))
        let hist = try String(contentsOf: s.sharedHome.appendingPathComponent("history.jsonl"), encoding: .utf8)
        XCTAssertEqual(hist, "{\"project\":\"/a\"}\n{\"project\":\"/b\"}\n")
    }

    func testConflictLeavesProfileUntouched() async throws {
        let (s, root) = try makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        let home = s.profileHome("work")
        try fs.createDirectory(at: home.appendingPathComponent("projects/-same"), withIntermediateDirectories: true)
        try fs.createDirectory(at: s.sharedHome.appendingPathComponent("projects/-same"), withIntermediateDirectories: true)
        var threw = false
        do { try s.prepare("work") } catch { threw = true }
        XCTAssertTrue(threw, "a colliding project folder must be reported, not overwritten")
        // The colliding item stays a real directory with its contents.
        XCTAssertNil(try? fs.destinationOfSymbolicLink(atPath: home.appendingPathComponent("projects").path))
        XCTAssertTrue(fs.fileExists(atPath: home.appendingPathComponent("projects/-same").path))
    }

    func testRecentProjectsNewestFirst() async throws {
        let (s, root) = try makeStorage()
        defer { try? FileManager.default.removeItem(at: root) }
        let a = root.appendingPathComponent("A"), b = root.appendingPathComponent("B")
        try FileManager.default.createDirectory(at: a, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: b, withIntermediateDirectories: true)
        let lines = [a.path, b.path, a.path, "/does/not/exist", "relative"]
            .map { "{\"display\":\"x\",\"project\":\"\($0)\"}" }.joined(separator: "\n") + "\nnot json\n"
        try Data(lines.utf8).write(to: s.sharedHome.appendingPathComponent("history.jsonl"))
        XCTAssertEqual(s.recentProjects().map(\.path), [a.path, b.path])
    }

    func testClaudeCommandScript() async throws {
        let script = CodexTerminalScript.make(title: "t", directory: "/", environment: [.init("CLAUDE_CONFIG_DIR", "/c")],
                                              missingMessage: "m", command: "claude")
        XCTAssertTrue(script.contains("command -v claude"))
        XCTAssertTrue(script.contains("\nclaude\n"))
        XCTAssertTrue(script.contains("export CLAUDE_CONFIG_DIR='/c'"))
        // Anything but a plain command name falls back to codex (no injection).
        XCTAssertTrue(CodexTerminalScript.make(title: "t", directory: "/", environment: [], missingMessage: "m",
                                               command: "rm -rf ~").contains("\ncodex\n"))
    }

    func testSeparateDropsLinksKeepsShared() async throws {
        let (s, root) = try makeStorage(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        try s.prepare("work")
        try Data("x".utf8).write(to: s.sharedHome.appendingPathComponent("projects/a.jsonl"))
        try s.makeIsolated("work")
        for item in ["projects", "file-history", "history.jsonl"] {
            XCTAssertFalse(fs.fileExists(atPath: s.profileHome("work").appendingPathComponent(item).path))
        }
        XCTAssertTrue(fs.fileExists(atPath: s.sharedHome.appendingPathComponent("projects/a.jsonl").path))
    }

    func testSharedRefusedWithOwnHistory() async throws {
        let (s, root) = try makeStorage(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        try s.prepareIsolated("work")
        let own = s.profileHome("work").appendingPathComponent("projects")
        try fs.createDirectory(at: own, withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: own.appendingPathComponent("b.jsonl"))
        do {
            try s.makeShared("work")
            XCTFail("should refuse")
        } catch {
            XCTAssertEqual(error as? ClaudeCodeStorage.StorageError, .hasOwnHistory)
        }
        XCTAssertNil(try? fs.destinationOfSymbolicLink(atPath: own.path))
        XCTAssertTrue(fs.fileExists(atPath: own.appendingPathComponent("b.jsonl").path))
    }

    func testSharedWhenEmpty() async throws {
        let (s, root) = try makeStorage(); defer { try? FileManager.default.removeItem(at: root) }
        let fs = FileManager.default
        try s.prepareIsolated("work")
        try fs.createDirectory(at: s.profileHome("work").appendingPathComponent("projects"), withIntermediateDirectories: true)
        try s.makeShared("work")
        XCTAssertEqual(try fs.destinationOfSymbolicLink(atPath: s.profileHome("work").appendingPathComponent("projects").path),
                       s.sharedHome.appendingPathComponent("projects").path)
    }

    func testRecentProjectsInSeparateHome() async throws {
        let (s, root) = try makeStorage(); defer { try? FileManager.default.removeItem(at: root) }
        try s.prepareIsolated("work")
        let folder = root.appendingPathComponent("proj")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let line = "{\"project\":\"" + folder.path + "\"}\n"
        try Data(line.utf8).write(to: s.profileHome("work").appendingPathComponent("history.jsonl"))
        XCTAssertEqual(s.recentProjects(in: s.profileHome("work")).map(\.path), [folder.path])
        XCTAssertTrue(s.recentProjects().isEmpty)
    }
}
