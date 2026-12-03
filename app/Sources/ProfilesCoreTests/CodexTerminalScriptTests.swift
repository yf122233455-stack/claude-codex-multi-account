import Foundation
import ProfilesCore
import XCTest

final class CodexTerminalScriptTests: XCTestCase {
    static let allTests: [(String, (CodexTerminalScriptTests) -> () async throws -> Void)] = [
        ("testExportsAccountHomeAndRunsCodex", testExportsAccountHomeAndRunsCodex),
        ("testQuotesHostilePaths", testQuotesHostilePaths),
        ("testDropsInvalidVariableNames", testDropsInvalidVariableNames),
        ("testScriptRunsInZsh", testScriptRunsInZsh),
        ("testFileNameIsSafe", testFileNameIsSafe),
        ("testPasteableCommand", testPasteableCommand),
    ]

    func testExportsAccountHomeAndRunsCodex() async throws {
        let s = CodexTerminalScript.make(
            title: "Codex — Work", directory: "/Users/me/proj",
            environment: [.init("CODEX_HOME", "/p/codex"), .init("CODEX_SQLITE_HOME", "/s")],
            missingMessage: "codex not found")
        XCTAssertTrue(s.hasPrefix("#!/bin/zsh\n"))
        XCTAssertTrue(s.contains("cd -- '/Users/me/proj' || exit 1"))
        XCTAssertTrue(s.contains("export CODEX_HOME='/p/codex'"))
        XCTAssertTrue(s.contains("export CODEX_SQLITE_HOME='/s'"))
        XCTAssertTrue(s.contains("\ncodex\n"))
        XCTAssertTrue(s.contains("rm -f -- \"$0\""))
        // Only paths are exported — never anything that looks like a credential.
        XCTAssertFalse(s.lowercased().contains("auth.json"))
        XCTAssertFalse(s.lowercased().contains("token"))
    }

    func testQuotesHostilePaths() async throws {
        XCTAssertEqual(CodexTerminalScript.quote("it's"), "'it'\\''s'")
        let s = CodexTerminalScript.make(title: "x", directory: "/tmp/a'; rm -rf ~; '",
                                         environment: [], missingMessage: "m")
        XCTAssertTrue(s.contains("cd -- '/tmp/a'\\''; rm -rf ~; '\\''' || exit 1"))
    }

    func testDropsInvalidVariableNames() async throws {
        let s = CodexTerminalScript.make(title: "x", directory: "/",
                                         environment: [.init("BAD NAME", "v"), .init("1X", "v"), .init("OK_1", "v")],
                                         missingMessage: "m")
        XCTAssertFalse(s.contains("BAD NAME"))
        XCTAssertFalse(s.contains("export 1X"))
        XCTAssertTrue(s.contains("export OK_1='v'"))
    }

    /// The generated script is valid zsh and exports what it says (run with a fake
    /// `codex` on PATH that prints its env, and SHELL=/usr/bin/true so the trailing
    /// `exec $SHELL -l` returns immediately).
    func testScriptRunsInZsh() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let bin = root.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let fake = bin.appendingPathComponent("codex")
        try Data("#!/bin/sh\necho \"HOME=$CODEX_HOME PWD=$(pwd -P)\"\n".utf8).write(to: fake)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
        let dir = root.appendingPathComponent("it's here")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let script = root.appendingPathComponent(CodexTerminalScript.fileName(for: "Work"))
        try Data(CodexTerminalScript.make(title: "t", directory: dir.path,
                                          environment: [.init("CODEX_HOME", "/acct home")],
                                          missingMessage: "m").utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = [script.path]
        p.environment = ["PATH": "\(bin.path):/usr/bin:/bin", "SHELL": "/usr/bin/true"]
        let out = Pipe()
        p.standardOutput = out
        try p.run()
        p.waitUntilExit()
        let text = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTAssertEqual(p.terminationStatus, 0)
        XCTAssertTrue(text.contains("HOME=/acct home"))
        // pwd -P reports /private/var/… for the temp dir; match the unique tail.
        XCTAssertTrue(text.contains("/\(root.lastPathComponent)/it's here"), text)
        XCTAssertFalse(FileManager.default.fileExists(atPath: script.path), "script deletes itself")
    }

    func testFileNameIsSafe() async throws {
        XCTAssertEqual(CodexTerminalScript.fileName(for: "My Work/acct", token: "abc"), "codex-My-Work-acct-abc.command")
        XCTAssertEqual(CodexTerminalScript.fileName(for: "../", token: "t"), "codex-account-t.command")
    }

    func testPasteableCommand() async throws {
        let cmd = CodexTerminalScript.pasteableCommand(
            environment: [.init("CODEX_HOME", "/Users/me/Library/Application Support/X/codex"),
                          .init("CODEX_SQLITE_HOME", "/Users/me/.codex"),
                          .init("bad name", "x")],
            command: "codex")
        XCTAssertEqual(cmd, "CODEX_HOME='/Users/me/Library/Application Support/X/codex' CODEX_SQLITE_HOME='/Users/me/.codex' codex")
        XCTAssertEqual(CodexTerminalScript.pasteableCommand(environment: [.init("A", "it's")], command: "claude"),
                       "A='it'\\''s' claude")
    }
}
