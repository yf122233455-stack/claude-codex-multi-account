import Foundation

/// Each Claude profile runs Claude Code with its own CLAUDE_CONFIG_DIR
/// (`~/.claude-code-instances/<slug>`, the same folder the Remote feature uses),
/// so every account keeps its own login. Its *conversation records* are linked
/// to the user's normal `~/.claude`, so `claude --resume` in any profile lists
/// every Claude Code conversation — the Claude twin of `CodexProfileStorage`.
///
/// Only conversation records are linked: `projects/` (session transcripts),
/// `history.jsonl` (prompt history) and `file-history/` (rewind checkpoints).
/// Login state (`.claude.json`, Keychain) is never read, moved or linked
/// (CLAUDE.md non-negotiable #1).
public struct ClaudeCodeStorage {
    public let sharedHome: URL
    public let instancesRoot: URL

    public static let sharedDirectories = ["projects", "file-history"]
    public static let sharedFiles = ["history.jsonl"]

    public enum StorageError: Error, Equatable {
        /// A profile already holds records that would collide with the shared ones;
        /// nothing was changed for that item.
        case conflict(String)
        /// A separate profile already has its own conversations; sharing would mix
        /// two histories, so the switch is refused (nothing changed).
        case hasOwnHistory
    }

    public init(sharedHome: URL, instancesRoot: URL) {
        self.sharedHome = sharedHome
        self.instancesRoot = instancesRoot
    }

    public static var standard: ClaudeCodeStorage {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ClaudeCodeStorage(sharedHome: home.appendingPathComponent(".claude", isDirectory: true),
                                 instancesRoot: home.appendingPathComponent(".claude-code-instances", isDirectory: true))
    }

    public func profileHome(_ slug: String) -> URL {
        instancesRoot.appendingPathComponent(slug, isDirectory: true)
    }

    /// Create the profile's config dir and link its conversation records to the
    /// shared ones. Idempotent. Records a profile already had are merged into the
    /// shared store first (files that already exist there are a conflict → that
    /// item is left untouched and reported).
    public func prepare(_ slug: String) throws {
        let fs = FileManager.default
        let home = profileHome(slug)
        try fs.createDirectory(at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fs.createDirectory(at: sharedHome, withIntermediateDirectories: true)
        var conflicts: [String] = []
        for name in Self.sharedDirectories {
            let target = sharedHome.appendingPathComponent(name, isDirectory: true)
            try fs.createDirectory(at: target, withIntermediateDirectories: true)
            do { try linkDirectory(home.appendingPathComponent(name), to: target) } catch StorageError.conflict(let c) {
                conflicts.append(c)
            }
        }
        for name in Self.sharedFiles {
            let target = sharedHome.appendingPathComponent(name)
            if !fs.fileExists(atPath: target.path) { fs.createFile(atPath: target.path, contents: nil) }
            do { try linkFile(home.appendingPathComponent(name), to: target) } catch StorageError.conflict(let c) {
                conflicts.append(c)
            }
        }
        if !conflicts.isEmpty { throw StorageError.conflict(conflicts.joined(separator: ", ")) }
    }

    private func linkDirectory(_ link: URL, to target: URL) throws {
        let fs = FileManager.default
        if let dest = try? fs.destinationOfSymbolicLink(atPath: link.path) {
            if dest == target.path { return }
            throw StorageError.conflict(link.lastPathComponent)
        }
        var isDir: ObjCBool = false
        if fs.fileExists(atPath: link.path, isDirectory: &isDir) {
            guard isDir.boolValue else { throw StorageError.conflict(link.lastPathComponent) }
            // Merge the profile's own records into the shared store, never overwriting.
            let children = try fs.contentsOfDirectory(atPath: link.path)
            if children.contains(where: { fs.fileExists(atPath: target.appendingPathComponent($0).path) }) {
                throw StorageError.conflict(link.lastPathComponent)
            }
            for child in children {
                try fs.moveItem(at: link.appendingPathComponent(child), to: target.appendingPathComponent(child))
            }
            try fs.removeItem(at: link)
        }
        try fs.createSymbolicLink(at: link, withDestinationURL: target)
    }

    private func linkFile(_ link: URL, to target: URL) throws {
        let fs = FileManager.default
        if let dest = try? fs.destinationOfSymbolicLink(atPath: link.path) {
            if dest == target.path { return }
            throw StorageError.conflict(link.lastPathComponent)
        }
        if fs.fileExists(atPath: link.path) {
            // Append the profile's own history lines to the shared file, then link.
            let own = try Data(contentsOf: link)
            if !own.isEmpty {
                let handle = try FileHandle(forWritingTo: target)
                defer { try? handle.close() }
                try handle.seekToEnd()
                let existing = (try? Data(contentsOf: target)) ?? Data()
                if let last = existing.last, last != 0x0A { try handle.write(contentsOf: Data([0x0A])) }
                try handle.write(contentsOf: own)
            }
            try fs.removeItem(at: link)
        }
        try fs.createSymbolicLink(at: link, withDestinationURL: target)
    }

    // MARK: Separate profiles

    static var linkedItems: [String] { sharedDirectories + sharedFiles }

    /// A separate profile keeps its conversations in its own config dir.
    public func prepareIsolated(_ slug: String) throws {
        try FileManager.default.createDirectory(at: profileHome(slug), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
    }

    /// Shared → separate: drop only the links into `~/.claude` (the shared
    /// conversations stay where they are, with the other profiles).
    public func makeIsolated(_ slug: String) throws {
        let fs = FileManager.default
        let home = profileHome(slug)
        for item in Self.linkedItems {
            let path = home.appendingPathComponent(item).path
            if let dest = try? fs.destinationOfSymbolicLink(atPath: path),
               dest == sharedHome.appendingPathComponent(item).path {
                try fs.removeItem(atPath: path)
            }
        }
        try prepareIsolated(slug)
    }

    /// Separate → shared: allowed only while the profile has no conversations of
    /// its own (empty folders / files are fine); then link like any shared profile.
    public func makeShared(_ slug: String) throws {
        let fs = FileManager.default
        let home = profileHome(slug)
        for item in Self.linkedItems {
            let url = home.appendingPathComponent(item)
            if (try? fs.destinationOfSymbolicLink(atPath: url.path)) != nil { continue }
            var isDir: ObjCBool = false
            guard fs.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            let empty = isDir.boolValue
                ? ((try? fs.contentsOfDirectory(atPath: url.path))?.filter { $0 != ".DS_Store" }.isEmpty ?? false)
                : (((try? fs.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 1) == 0)
            guard empty else { throw StorageError.hasOwnHistory }
            try fs.removeItem(at: url)
        }
        try prepare(slug)
    }

    /// Recently used project folders, newest first, from `history.jsonl`'s
    /// `project` field (only folders that still exist). Reads the tail only.
    /// `home` defaults to the shared `~/.claude`; pass a separate profile's dir.
    public func recentProjects(limit: Int = 8, in home: URL? = nil) -> [URL] {
        let url = (home ?? sharedHome).appendingPathComponent("history.jsonl")
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let window: UInt64 = 512 * 1024
        try? handle.seek(toOffset: size > window ? size - window : 0)
        let data = (try? handle.readToEnd()) ?? Data()
        var seen = Set<String>()
        var out: [URL] = []
        for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).reversed() {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let path = obj["project"] as? String, path.hasPrefix("/"), !seen.contains(path) else { continue }
            seen.insert(path)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                out.append(URL(fileURLWithPath: path, isDirectory: true))
                if out.count >= limit { break }
            }
        }
        return out
    }
}
