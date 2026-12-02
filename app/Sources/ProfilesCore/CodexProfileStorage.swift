import Foundation

/// A named login has its own Codex home and desktop state. Local conversations
/// are linked to the stock desktop's home so the same thread can be reopened.
public struct CodexProfileStorage {
    public let sharedHome: URL
    public let profilesDirectory: URL

    public init(sharedHome: URL, profilesDirectory: URL) {
        self.sharedHome = sharedHome
        self.profilesDirectory = profilesDirectory
    }

    public var sqliteHome: URL { CodexProjectCatalog.sqliteHome(in: sharedHome) }

    public var projectFolders: [CodexProjectFolder] { CodexProjectCatalog(home: sharedHome).folders }

    public func restoreProjects(_ id: UUID) throws {
        try CodexProjectCatalog(home: sharedHome).restore(in: profileHome(id))
    }

    public func profileHome(_ id: UUID) -> URL {
        profilesDirectory.appendingPathComponent(id.uuidString.lowercased(), isDirectory: true)
            .appendingPathComponent("codex", isDirectory: true)
    }

    public func desktopData(_ id: UUID) -> URL {
        profileHome(id).deletingLastPathComponent().appendingPathComponent("desktop", isDirectory: true)
    }

    public func prepare(_ id: UUID) throws {
        let fs = FileManager.default
        let home = profileHome(id)
        try fs.createDirectory(at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fs.createDirectory(at: desktopData(id), withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try fs.createDirectory(at: sqliteHome, withIntermediateDirectories: true)
        for directory in ["sessions", "archived_sessions"] {
            let source = sharedHome.appendingPathComponent(directory, isDirectory: true)
            try fs.createDirectory(at: source, withIntermediateDirectories: true)
            try link(home.appendingPathComponent(directory), to: source)
        }
        try link(home.appendingPathComponent("session_index.jsonl"),
                 to: sharedHome.appendingPathComponent("session_index.jsonl"))
        linkInstructions(id)
    }

    // MARK: Global instructions & skills (shared accounts only)

    /// The user's own guidance in the stock home: AGENTS.md and the instruction /
    /// skill folders. Linked into every shared account so the same rules and
    /// skills apply whichever login is active. Never config.toml or auth.json
    /// (those hold credentials — CLAUDE.md non-negotiable #1).
    public static let instructionItems = ["AGENTS.md", "AGENTS.override.md", "skills", "rules", "prompts", "memories"]

    /// Folder Codex re-creates itself (its bundled skills); a duplicate copy in an
    /// account is safe to drop when merging into the shared folder.
    static let regenerable: Set<String> = [".system"]

    /// Link each instruction item that exists in the stock home. Best effort:
    /// an account item that would collide is left untouched and its name returned.
    @discardableResult
    public func linkInstructions(_ id: UUID) -> [String] {
        let fs = FileManager.default
        let home = profileHome(id)
        var conflicts: [String] = []
        for name in Self.instructionItems {
            let target = sharedHome.appendingPathComponent(name)
            var targetIsDir: ObjCBool = false
            guard fs.fileExists(atPath: target.path, isDirectory: &targetIsDir) else { continue }
            let link = home.appendingPathComponent(name)
            do {
                if try !absorb(link, into: target, isDirectory: targetIsDir.boolValue) {
                    conflicts.append(name); continue
                }
                try self.link(link, to: target)
            } catch {
                conflicts.append(name)
            }
        }
        return conflicts
    }

    /// Clear the way for a link: merge the account's own copy into the shared
    /// item without overwriting anything. Returns false on a collision (nothing
    /// was moved or deleted in that case).
    private func absorb(_ link: URL, into target: URL, isDirectory: Bool) throws -> Bool {
        let fs = FileManager.default
        if let dest = try? fs.destinationOfSymbolicLink(atPath: link.path) { return dest == target.path }
        var isDir: ObjCBool = false
        guard fs.fileExists(atPath: link.path, isDirectory: &isDir) else { return true }
        if isDir.boolValue != isDirectory { return false }
        if !isDirectory {
            // Same text as the shared file → the copy can go; otherwise keep it.
            guard (try? Data(contentsOf: link)) == (try? Data(contentsOf: target)) else { return false }
            try fs.removeItem(at: link)
            return true
        }
        let children = try fs.contentsOfDirectory(atPath: link.path).filter { $0 != ".DS_Store" }
        let clashes = children.filter { fs.fileExists(atPath: target.appendingPathComponent($0).path) }
        if clashes.contains(where: { !Self.regenerable.contains($0) }) { return false }
        for child in children where !clashes.contains(child) {
            try fs.moveItem(at: link.appendingPathComponent(child), to: target.appendingPathComponent(child))
        }
        try fs.removeItem(at: link)
        return true
    }

    // MARK: Removing an account

    /// Delete one account's own folder (its login, desktop state and — for a
    /// separate account — its own chats). Links inside it are removed as links:
    /// the shared stock chats they point to are never touched.
    public func remove(_ id: UUID) throws {
        let fs = FileManager.default
        let dir = profileHome(id).deletingLastPathComponent().standardizedFileURL
        // Guard: only ever a direct child of the profiles directory.
        guard dir.deletingLastPathComponent().standardizedFileURL.path == profilesDirectory.standardizedFileURL.path,
              dir.lastPathComponent == id.uuidString.lowercased() else { return }
        guard fs.fileExists(atPath: dir.path) else { return }
        try fs.removeItem(at: dir)
    }

    /// Names that differ only by case, spaces, `-` or `_` count as the same
    /// ("Codex-B" / "Codex B" / "codex_b").
    public static func nameKey(_ name: String) -> String {
        name.lowercased().filter { !$0.isWhitespace && $0 != "-" && $0 != "_" }
    }

    // MARK: Separate (isolated) accounts

    /// The conversation records a shared account links to the stock home.
    static let sharedItems = ["sessions", "archived_sessions", "session_index.jsonl"]

    public enum ModeError: Error, Equatable {
        /// The separate account already has its own chats; sharing would mix two
        /// histories, so the switch is refused (nothing changed).
        case hasOwnHistory
    }

    /// A separate account keeps everything in its own CODEX_HOME — chats, state
    /// database and project list — so it can run alongside any other account.
    public func isolatedSqliteHome(_ id: UUID) -> URL { profileHome(id) }

    public func prepareIsolated(_ id: UUID) throws {
        let fs = FileManager.default
        try fs.createDirectory(at: profileHome(id), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fs.createDirectory(at: desktopData(id), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    /// The separate account's own project folders.
    public func isolatedProjectFolders(_ id: UUID) -> [CodexProjectFolder] {
        CodexProjectCatalog(home: profileHome(id)).folders
    }

    /// Shared → separate: drop only the links into the stock home (the shared
    /// chats, instructions and skills themselves are untouched and stay with the
    /// other accounts).
    public func makeIsolated(_ id: UUID) throws {
        let fs = FileManager.default
        let home = profileHome(id)
        for item in Self.sharedItems + Self.instructionItems {
            let path = home.appendingPathComponent(item).path
            if let dest = try? fs.destinationOfSymbolicLink(atPath: path),
               dest == sharedHome.appendingPathComponent(item).path {
                try fs.removeItem(atPath: path)
            }
        }
        try prepareIsolated(id)
    }

    /// Separate → shared: allowed only while the account has no chats of its own
    /// (empty placeholder folders are fine); then link like any shared account.
    public func makeShared(_ id: UUID) throws {
        let fs = FileManager.default
        let home = profileHome(id)
        for item in Self.sharedItems {
            let url = home.appendingPathComponent(item)
            if (try? fs.destinationOfSymbolicLink(atPath: url.path)) != nil { continue }
            var isDir: ObjCBool = false
            guard fs.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            let empty = isDir.boolValue
                ? ((try? fs.contentsOfDirectory(atPath: url.path))?.isEmpty ?? false)
                : (((try? fs.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 1) == 0)
            guard empty else { throw ModeError.hasOwnHistory }
            try fs.removeItem(at: url)
        }
        try prepare(id)
    }

    private func link(_ link: URL, to target: URL) throws {
        let fs = FileManager.default
        if let existing = try? fs.destinationOfSymbolicLink(atPath: link.path),
           existing == target.path {
            return
        }
        // createSymbolicLink fails if another file or link occupies this path.
        // A collision must never overwrite an existing profile's state.
        try fs.createSymbolicLink(at: link, withDestinationURL: target)
    }

}
