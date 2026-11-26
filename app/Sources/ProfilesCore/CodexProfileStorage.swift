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
