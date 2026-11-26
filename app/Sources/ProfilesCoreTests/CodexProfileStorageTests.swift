import Foundation
import ProfilesCore
import SQLite3
import XCTest

final class CodexProfileStorageTests: XCTestCase {
    static let allTests: [(String, (CodexProfileStorageTests) -> () async throws -> Void)] = [
        ("testSharesChatsAndOnlySeedsProjectFields", testSharesChatsAndOnlySeedsProjectFields),
        ("testRefusesToOverwriteExistingHistory", testRefusesToOverwriteExistingHistory),
        ("testRepairsProjectsForExistingProfile", testRepairsProjectsForExistingProfile),
    ]

    func testSharesChatsAndOnlySeedsProjectFields() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = CodexProfileStorage(sharedHome: root.appendingPathComponent("original"),
                                          profilesDirectory: root.appendingPathComponent("profiles"))
        let id = UUID()
        let fs = FileManager.default
        try fs.createDirectory(at: storage.sharedHome, withIntermediateDirectories: true)
        let state = storage.sharedHome.appendingPathComponent(".codex-global-state.json")
        try Data(#"{"electron-saved-workspace-roots":["/sample", "relative"],"unrelated":"keep in original"}"#.utf8)
            .write(to: state)
        try storage.prepare(id)
        try storage.restoreProjects(id)
        try storage.prepare(id)
        try storage.restoreProjects(id)
        let home = storage.profileHome(id)
        let current = home.appendingPathComponent("sessions/sample.jsonl")
        try Data("test dialogue".utf8).write(to: current)
        XCTAssertEqual(try Data(contentsOf: storage.sharedHome.appendingPathComponent("sessions/sample.jsonl")),
                       Data("test dialogue".utf8))
        XCTAssertEqual(try fs.destinationOfSymbolicLink(atPath: home.appendingPathComponent("archived_sessions").path),
                       storage.sharedHome.appendingPathComponent("archived_sessions").path)
        let projectFile = home.appendingPathComponent(".codex-global-state.json")
        let projectData = try Data(contentsOf: projectFile)
        let projectState = try JSONSerialization.jsonObject(with: projectData) as? [String: [String]]
        XCTAssertEqual(projectState, ["electron-saved-workspace-roots": ["/sample"]])
        XCTAssertFalse(fs.fileExists(atPath: home.appendingPathComponent("auth.json").path))
    }

    func testRefusesToOverwriteExistingHistory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = CodexProfileStorage(sharedHome: root.appendingPathComponent("original"),
                                          profilesDirectory: root.appendingPathComponent("profiles"))
        let id = UUID()
        let file = storage.profileHome(id).appendingPathComponent("sessions/sample.jsonl")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("keep existing".utf8).write(to: file)

        do {
            try storage.prepare(id)
            XCTFail("Existing history must not be replaced")
        } catch {
            XCTAssertEqual(try Data(contentsOf: file), Data("keep existing".utf8))
        }
    }

    func testRepairsProjectsForExistingProfile() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = CodexProfileStorage(sharedHome: root.appendingPathComponent("original"),
                                          profilesDirectory: root.appendingPathComponent("profiles"))
        let legacy = storage.sharedHome.appendingPathComponent("sqlite", isDirectory: true)
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        let dbName = "state_5.sqlite"
        let schema = "CREATE TABLE project_roots(path TEXT);"
        try execute(schema, in: legacy.appendingPathComponent(dbName))
        try execute(schema + "INSERT INTO project_roots VALUES('/original');",
                    in: storage.sharedHome.appendingPathComponent(dbName))
        XCTAssertEqual(storage.sqliteHome.path, storage.sharedHome.path)

        let globalDB = ".codex-global-state.sqlite"
        let settings = "CREATE TABLE settings(scope TEXT, key TEXT, value TEXT, PRIMARY KEY(scope, key));"
        try execute(settings + #"""
            INSERT INTO settings VALUES('global','local-projects','{"a":{"id":"a","name":"Existing project","rootPaths":["/original"],"createdAt":1,"updatedAt":2,"unrelated":"omit this field"}}');
            INSERT INTO settings VALUES('global','unrelated','original setting');
            """#, in: storage.sharedHome.appendingPathComponent(globalDB))

        let id = UUID()
        try storage.prepare(id)
        let target = storage.profileHome(id)
        let targetDB = target.appendingPathComponent(globalDB)
        try execute(settings + #"""
            INSERT INTO settings VALUES('global','local-projects','{"b":{"id":"b","name":"Alternate project","rootPaths":["/alternate"],"createdAt":3,"updatedAt":4}}');
            INSERT INTO settings VALUES('global','unrelated','alternate setting');
            """#, in: targetDB)
        let json = target.appendingPathComponent(".codex-global-state.json")
        try Data(#"{"preference":"keep this","local-projects":{}}"#.utf8).write(to: json)

        try storage.restoreProjects(id)
        try storage.restoreProjects(id)
        XCTAssertEqual(storage.projectFolders.map { $0.directory.path }, ["/original"])
        let repaired = try scalar("SELECT value FROM settings WHERE key = 'local-projects'", in: targetDB)
        let repairedProjects = try JSONSerialization.jsonObject(with: Data(repaired.utf8)) as? [String: [String: Any]]
        XCTAssertEqual(Set(repairedProjects?.keys.map { $0 } ?? []), Set(["a", "b"]))
        XCTAssertNil(repairedProjects?["a"]?["unrelated"])
        XCTAssertEqual(try scalar("SELECT value FROM settings WHERE key = 'unrelated'", in: targetDB), "alternate setting")
        let repairedJSON = try JSONSerialization.jsonObject(with: Data(contentsOf: json)) as? [String: Any]
        XCTAssertEqual(repairedJSON?["preference"] as? String, "keep this")
    }

    private func execute(_ sql: String, in file: URL) throws {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open(file.path, &db) == SQLITE_OK,
              sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private func scalar(_ sql: String, in file: URL) throws -> String {
        var db: OpaquePointer?
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt); sqlite3_close(db) }
        guard sqlite3_open_v2(file.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK,
              sqlite3_step(stmt) == SQLITE_ROW,
              let value = sqlite3_column_text(stmt, 0) else {
            throw CocoaError(.fileReadUnknown)
        }
        return String(cString: value)
    }
}
