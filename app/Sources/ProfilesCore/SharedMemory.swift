import Foundation

// MARK: - Store

/// A folder of Markdown notes shared by every Claude account on this Mac. The
/// bundled MCP server (`ProfilesMemoryMCP`) exposes it to each Claude Desktop
/// profile, so context saved in one account can be read in another. Plain files,
/// fully local — no network, no credentials.
public struct SharedMemoryStore {
    public let root: URL

    public init(root: URL) { self.root = root }

    public static var standard: SharedMemoryStore {
        let base = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude Profiles/Shared Memory", isDirectory: true)
        return SharedMemoryStore(root: base)
    }

    public struct Note: Equatable {
        public let title: String
        public let content: String
        public let modified: Date
    }

    public enum StoreError: Error, Equatable { case emptyTitle, notFound(String) }

    /// A safe file name for a title: letters / digits / `-` / `_` / spaces→`-`,
    /// any script (Chinese titles stay readable), no path separators or dots.
    public static func fileName(for title: String) -> String {
        var out = ""
        for ch in title.trimmingCharacters(in: .whitespacesAndNewlines) {
            if ch.isLetter || ch.isNumber || ch == "-" || ch == "_" { out.append(ch) }
            else if ch.isWhitespace { if out.last != "-" { out.append("-") } }
        }
        let trimmed = String(out.trimmingCharacters(in: CharacterSet(charactersIn: "-")).prefix(80))
        return trimmed.isEmpty ? "" : trimmed + ".md"
    }

    private func url(for title: String) throws -> URL {
        let name = Self.fileName(for: title)
        guard !name.isEmpty else { throw StoreError.emptyTitle }
        return root.appendingPathComponent(name)
    }

    /// Save a note (replace, or append to an existing one). The title is kept as
    /// the first line (`# Title`) so the file reads well on its own.
    @discardableResult
    public func save(title: String, content: String, append: Bool = false) throws -> Note {
        let fs = FileManager.default
        try fs.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = try url(for: title)
        var body = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if append, let existing = try? read(title: title) {
            body = existing.content + "\n\n" + body
        }
        let text = "# \(title.trimmingCharacters(in: .whitespacesAndNewlines))\n\n\(body)\n"
        try Data(text.utf8).write(to: file, options: .atomic)
        return try read(title: title)
    }

    public func read(title: String) throws -> Note {
        let file = try url(for: title)
        guard let data = try? Data(contentsOf: file) else { throw StoreError.notFound(title) }
        return Self.parse(data: data, file: file)
    }

    public func delete(title: String) throws {
        let file = try url(for: title)
        guard FileManager.default.fileExists(atPath: file.path) else { throw StoreError.notFound(title) }
        try FileManager.default.removeItem(at: file)
    }

    /// All notes, most recently modified first.
    public func list() -> [Note] {
        let fs = FileManager.default
        guard let names = try? fs.contentsOfDirectory(atPath: root.path) else { return [] }
        return names.filter { $0.hasSuffix(".md") }.compactMap { name -> Note? in
            let file = root.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: file) else { return nil }
            return Self.parse(data: data, file: file)
        }
        .sorted { $0.modified > $1.modified }
    }

    /// Case-insensitive search over titles and contents.
    public func search(_ query: String) -> [Note] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return list() }
        return list().filter { $0.title.localizedCaseInsensitiveContains(q) || $0.content.localizedCaseInsensitiveContains(q) }
    }

    static func parse(data: Data, file: URL) -> Note {
        let text = String(decoding: data, as: UTF8.self)
        var title = file.deletingPathExtension().lastPathComponent
        var content = text
        if text.hasPrefix("# "), let nl = text.firstIndex(of: "\n") {
            title = String(text[text.index(text.startIndex, offsetBy: 2)..<nl])
            content = String(text[text.index(after: nl)...])
        }
        let modified = (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date) ?? .distantPast
        return Note(title: title, content: content.trimmingCharacters(in: .whitespacesAndNewlines), modified: modified)
    }
}

// MARK: - MCP server (stdio, newline-delimited JSON-RPC 2.0)

/// The protocol half of the bundled memory server, kept pure so it's testable:
/// one JSON-RPC message in → at most one message out. Implements just what an
/// MCP client needs: initialize, tools/list, tools/call, ping.
public struct SharedMemoryServer {
    public let store: SharedMemoryStore
    public static let name = "claude-profiles-memory"

    public init(store: SharedMemoryStore) { self.store = store }

    static let instructions = """
    Shared notes for every Claude account on this Mac (managed by Claude Profiles). \
    When the user refers to earlier work, another account or "what we discussed", check \
    memory_search / memory_list first. When the user asks to remember, hand off or save \
    context, write it with memory_save (a short clear title, then the content).
    """

    static let tools: [[String: Any]] = [
        tool("memory_save", "Save a note to the shared memory (visible to every Claude account on this Mac). Replaces the note with the same title unless append is true.",
             ["title": ["type": "string", "description": "Short title"],
              "content": ["type": "string", "description": "Markdown content"],
              "append": ["type": "boolean", "description": "Append to the existing note instead of replacing it"]],
             required: ["title", "content"]),
        tool("memory_list", "List all shared notes (title, last modified, first line).", [:], required: []),
        tool("memory_read", "Read one shared note in full.",
             ["title": ["type": "string"]], required: ["title"]),
        tool("memory_search", "Search shared notes by text (titles and contents).",
             ["query": ["type": "string"]], required: ["query"]),
        tool("memory_delete", "Delete one shared note.",
             ["title": ["type": "string"]], required: ["title"]),
    ]

    private static func tool(_ name: String, _ description: String, _ props: [String: Any], required: [String]) -> [String: Any] {
        ["name": name, "description": description,
         "inputSchema": ["type": "object", "properties": props, "required": required]]
    }

    /// Handle one incoming line. Returns the response line, or nil for notifications.
    public func handle(_ line: String) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else {
            return encode(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        }
        let id = obj["id"]
        let method = obj["method"] as? String ?? ""
        let params = obj["params"] as? [String: Any] ?? [:]
        guard let id else { return nil }   // notifications (e.g. notifications/initialized)

        switch method {
        case "initialize":
            let version = params["protocolVersion"] as? String ?? "2024-11-05"
            return reply(id, ["protocolVersion": version,
                              "capabilities": ["tools": [String: Any]()],
                              "serverInfo": ["name": Self.name, "version": "1.0.0"],
                              "instructions": Self.instructions])
        case "ping":
            return reply(id, [String: Any]())
        case "tools/list":
            return reply(id, ["tools": Self.tools])
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            let (text, isError) = call(name, args)
            return reply(id, ["content": [["type": "text", "text": text]], "isError": isError])
        default:
            return encode(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found: \(method)"]])
        }
    }

    func call(_ name: String, _ args: [String: Any]) -> (String, Bool) {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        func str(_ k: String) -> String { (args[k] as? String) ?? "" }
        do {
            switch name {
            case "memory_save":
                let note = try store.save(title: str("title"), content: str("content"), append: args["append"] as? Bool ?? false)
                return ("Saved \"\(note.title)\" to shared memory.", false)
            case "memory_list":
                let notes = store.list()
                if notes.isEmpty { return ("Shared memory is empty.", false) }
                return (notes.map { n in
                    let first = n.content.split(separator: "\n").first.map(String.init) ?? ""
                    return "- \(n.title) (\(fmt.string(from: n.modified))): \(first.prefix(120))"
                }.joined(separator: "\n"), false)
            case "memory_read":
                let n = try store.read(title: str("title"))
                return ("# \(n.title)\n\n\(n.content)", false)
            case "memory_search":
                let hits = store.search(str("query"))
                if hits.isEmpty { return ("No shared notes match \"\(str("query"))\".", false) }
                return (hits.map { "## \($0.title)\n\($0.content.prefix(600))" }.joined(separator: "\n\n"), false)
            case "memory_delete":
                try store.delete(title: str("title"))
                return ("Deleted \"\(str("title"))\".", false)
            default:
                return ("Unknown tool: \(name)", true)
            }
        } catch SharedMemoryStore.StoreError.notFound(let t) {
            return ("No shared note titled \"\(t)\".", true)
        } catch SharedMemoryStore.StoreError.emptyTitle {
            return ("A title is required.", true)
        } catch {
            return ("Shared memory error: \(error.localizedDescription)", true)
        }
    }

    private func reply(_ id: Any, _ result: Any) -> String {
        encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private func encode(_ obj: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .withoutEscapingSlashes]) else {
            return "{\"jsonrpc\":\"2.0\",\"id\":null,\"error\":{\"code\":-32603,\"message\":\"encode\"}}"
        }
        return String(decoding: data, as: UTF8.self)
    }
}

// MARK: - Claude Desktop config

/// Adds / removes the shared-memory server in one profile's
/// `claude_desktop_config.json`, preserving everything else in the file.
/// Never used on the default Claude data dir (CLAUDE.md non-negotiable #5).
public enum ClaudeDesktopMCPConfig {
    public static let fileName = "claude_desktop_config.json"

    public enum ConfigError: Error, Equatable { case unreadable }

    /// - Returns: true if the file changed.
    @discardableResult
    public static func apply(enabled: Bool, serverPath: String, dataDir: URL) throws -> Bool {
        let file = dataDir.appendingPathComponent(fileName)
        var root: [String: Any] = [:]
        if let data = try? Data(contentsOf: file), !data.isEmpty {
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw ConfigError.unreadable   // never clobber a file we can't parse
            }
            root = obj
        } else if !enabled {
            return false
        }
        var servers = root["mcpServers"] as? [String: Any] ?? [:]
        let desired: [String: Any] = ["command": serverPath, "args": [String]()]
        if enabled {
            if let cur = servers[SharedMemoryServer.name] as? [String: Any],
               cur["command"] as? String == serverPath { return false }
            servers[SharedMemoryServer.name] = desired
        } else {
            guard servers[SharedMemoryServer.name] != nil else { return false }
            servers.removeValue(forKey: SharedMemoryServer.name)
        }
        root["mcpServers"] = servers
        try FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: file, options: .atomic)
        return true
    }
}
