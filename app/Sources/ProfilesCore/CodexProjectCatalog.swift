import Foundation
import SQLite3

public struct CodexProjectFolder: Identifiable {
    public let name: String
    public let directory: URL
    public var id: String { directory.path }
}

struct CodexProjectCatalog {
    private static let key = "local-projects"
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    let home: URL

    private struct Project: Codable {
        let id: String
        let name: String
        let rootPaths: [String]
        let createdAt: Int64
        let updatedAt: Int64
    }

    /// Prefer the current state directory when it contains projects. Some
    /// desktop versions kept a second state database in a sqlite subdirectory.
    static func sqliteHome(in home: URL) -> URL {
        let nested = home.appendingPathComponent("sqlite", isDirectory: true)
        if hasProjects(in: home) { return home }
        if hasProjects(in: nested) { return nested }
        if stateDatabase(in: home) == nil, stateDatabase(in: nested) != nil { return nested }
        return home
    }

    var folders: [CodexProjectFolder] {
        let projects = records.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var seen: Set<String> = []
        return projects.flatMap { project in
            project.rootPaths.compactMap { path in
                guard seen.insert(path).inserted else { return nil }
                let directory = URL(fileURLWithPath: path, isDirectory: true)
                let name = project.rootPaths.count > 1
                    ? "\(project.name) · \(directory.lastPathComponent)" : project.name
                return CodexProjectFolder(name: name, directory: directory)
            }
        }
    }

    func restore(in target: URL) throws {
        let configName = ".codex-global-state.json"
        let dbName = ".codex-global-state.sqlite"
        let targetJSON = target.appendingPathComponent(configName)
        let targetDB = target.appendingPathComponent(dbName)
        let original = records
        let additions = try JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any] ?? [:]
        let existingJSON = jsonState(in: targetJSON)
        var state = existingJSON ?? [:]
        if existingJSON == nil, !FileManager.default.fileExists(atPath: targetJSON.path) {
            let source = jsonState(in: home.appendingPathComponent(configName)) ?? [:]
            for key in ["electron-saved-workspace-roots", "active-workspace-roots"] {
                if let paths = source[key] as? [String] { state[key] = paths.filter { $0.hasPrefix("/") } }
            }
            if let labels = source["electron-workspace-root-labels"] as? [String: String] {
                state["electron-workspace-root-labels"] = labels.filter { $0.key.hasPrefix("/") }
            }
        }
        if !additions.isEmpty {
            let existing = state[Self.key] as? [String: Any] ?? [:]
            let merged = existing.merging(additions) { current, _ in current }
            if merged.count > existing.count { state[Self.key] = merged }
        }
        let targetExists = FileManager.default.fileExists(atPath: targetJSON.path)
        let targetIsLink = (try? targetJSON.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
        if !targetIsLink, !state.isEmpty, existingJSON != nil || !targetExists,
           !(state as NSDictionary).isEqual(to: existingJSON ?? [:]) {
            try JSONSerialization.data(withJSONObject: state).write(to: targetJSON, options: .atomic)
        }

        if !additions.isEmpty, FileManager.default.fileExists(atPath: targetDB.path),
           (try? targetDB.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false {
            try mergeSQLite(additions, into: targetDB)
        }
    }

    private var records: [String: Project] {
        let db = home.appendingPathComponent(".codex-global-state.sqlite")
        let sql = "SELECT value FROM settings WHERE scope = 'global' AND key = 'local-projects'"
        let data = Self.withDatabase(db, flags: SQLITE_OPEN_READONLY) { Self.read(sql, in: $0) } ?? nil
        let projects = data.flatMap { try? JSONDecoder().decode([String: Project].self, from: $0) }
            ?? legacyRecords()
        return projects.reduce(into: [:]) { result, item in
            let paths = item.value.rootPaths.filter { $0.hasPrefix("/") }
            guard !paths.isEmpty else { return }
            let project = item.value
            result[item.key] = Project(id: project.id, name: project.name, rootPaths: paths,
                                       createdAt: project.createdAt, updatedAt: project.updatedAt)
        }
    }

    private func legacyRecords() -> [String: Project] {
        guard let value = jsonState(in: home.appendingPathComponent(".codex-global-state.json"))?[Self.key],
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
        else { return [:] }
        return (try? JSONDecoder().decode([String: Project].self, from: data)) ?? [:]
    }

    private func jsonState(in file: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func mergeSQLite(_ additions: [String: Any], into file: URL) throws {
        let result = Self.withDatabase(file, flags: SQLITE_OPEN_READWRITE) { db -> Bool in
            guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else { return false }
            var committed = false
            defer { if !committed { sqlite3_exec(db, "ROLLBACK", nil, nil, nil) } }
            let sql = "SELECT value FROM settings WHERE scope = 'global' AND key = 'local-projects'"
            let current = Self.read(sql, in: db)
            let decoded = current.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            guard current == nil || decoded != nil else { return false }
            let existing = decoded ?? [:]
            let merged = existing.merging(additions) { stored, _ in stored }
            if merged.count > existing.count {
                let save = "INSERT INTO settings(scope, key, value) VALUES('global', 'local-projects', ?) ON CONFLICT(scope, key) DO UPDATE SET value = excluded.value"
                var statement: OpaquePointer?
                guard let data = try? JSONSerialization.data(withJSONObject: merged),
                      let json = String(data: data, encoding: .utf8),
                      sqlite3_prepare_v2(db, save, -1, &statement, nil) == SQLITE_OK
                else { return false }
                defer { sqlite3_finalize(statement) }
                guard sqlite3_bind_text(statement, 1, json, -1, Self.transient) == SQLITE_OK,
                      sqlite3_step(statement) == SQLITE_DONE else { return false }
            }
            committed = sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK
            return committed
        }
        if result != true { throw CocoaError(.fileWriteUnknown) }
    }

    private static func stateDatabase(in directory: URL) -> URL? {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { file -> (Int, URL)? in
            let name = file.deletingPathExtension().lastPathComponent
            guard file.pathExtension == "sqlite", name.hasPrefix("state_"),
                  let version = Int(name.dropFirst("state_".count)) else { return nil }
            return (version, file)
        }.max(by: { $0.0 < $1.0 })?.1
    }

    private static func hasProjects(in directory: URL) -> Bool {
        guard let file = stateDatabase(in: directory) else { return false }
        return withDatabase(file, flags: SQLITE_OPEN_READONLY) {
            read("SELECT 1 FROM project_roots LIMIT 1", in: $0) != nil
        } ?? false
    }

    private static func read(_ sql: String, in db: OpaquePointer) -> Data? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW,
              let value = sqlite3_column_text(statement, 0) else { return nil }
        return Data(bytes: value, count: Int(sqlite3_column_bytes(statement, 0)))
    }

    private static func withDatabase<T>(_ file: URL, flags: Int32, _ body: (OpaquePointer) -> T) -> T? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        var db: OpaquePointer?
        let status = sqlite3_open_v2(file.path, &db, flags, nil)
        defer { sqlite3_close(db) }
        guard status == SQLITE_OK, let db else { return nil }
        sqlite3_busy_timeout(db, 300)
        return body(db)
    }
}
