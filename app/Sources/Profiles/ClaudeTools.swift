import AppKit
import Foundation
import Observation
import ProfilesCore
import ProfilesUI

/// Opens a throwaway `.command` script in Terminal (no Automation permission).
enum TerminalLauncher {
    @MainActor static func run(_ text: String, name: String) async throws {
        let script = FileManager.default.temporaryDirectory
            .appendingPathComponent(CodexTerminalScript.fileName(for: name))
        do {
            try Data(text.utf8).write(to: script, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
            let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
                ?? URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
            _ = try await NSWorkspace.shared.open([script], withApplicationAt: terminal,
                                                  configuration: NSWorkspace.OpenConfiguration())
        } catch {
            try? FileManager.default.removeItem(at: script)
            throw error
        }
    }

    @MainActor static func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.addButton(withTitle: L10n.text("OK"))
        a.runModal()
    }
}

/// Claude Code per profile: its own CLAUDE_CONFIG_DIR (own login), conversation
/// records shared with `~/.claude` (see `ClaudeCodeStorage`), launched in Terminal.
@MainActor @Observable
final class ClaudeCodeLauncher {
    private let storage = ClaudeCodeStorage.standard
    private(set) var projects: [CodexProjectItem] = []
    /// Claude usage limits by profile slug, as each profile's status line saved them.
    private(set) var usage: [String: CodexUsage] = [:]
    /// Profiles whose Claude Code already has its own status line (left alone, so
    /// no usage numbers for them).
    private(set) var foreignStatusLine: Set<String> = []

    /// The bundled status-line helper next to the app binary.
    static var statusHelper: String? {
        guard let exe = Bundle.main.executableURL else { return nil }
        let path = exe.deletingLastPathComponent().appendingPathComponent(ClaudeStatusLine.helperName).path
        return FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }

    func refreshProjects() {
        projects = storage.recentProjects().map { CodexProjectItem(path: $0.path, name: $0.lastPathComponent) }
    }

    /// Link every profile's records up front, so Remote sessions share history too.
    /// Conflicts are left untouched (reported when that profile is opened).
    func prepareAll(_ slugs: [String]) {
        for slug in slugs {
            try? storage.prepare(slug)
            installStatusLine(slug)
        }
        refreshUsage(slugs)
    }

    /// Point the profile's Claude Code status line at the bundled helper (only in
    /// `~/.claude-code-instances/<slug>`; a status line of the user's own is kept).
    private func installStatusLine(_ slug: String) {
        guard let helper = Self.statusHelper else { return }
        let dir = storage.profileHome(slug)
        guard FileManager.default.fileExists(atPath: dir.path) else { return }
        if (try? ClaudeStatusLine.apply(enabled: true, helper: helper, configDir: dir)) == .foreign {
            foreignStatusLine.insert(slug)
        } else {
            foreignStatusLine.remove(slug)
        }
    }

    /// Re-read the saved limits (tiny files, one per profile).
    func refreshUsage(_ slugs: [String]) {
        var next: [String: CodexUsage] = [:]
        for slug in slugs {
            if let u = ClaudeStatusLine.read(in: storage.profileHome(slug)) { next[slug] = u }
        }
        if next != usage { usage = next }
    }

    func open(slug: String, name: String, folder: URL?) async {
        do {
            try storage.prepare(slug)
        } catch ClaudeCodeStorage.StorageError.conflict(let item) {
            TerminalLauncher.alert(L10n.text("Claude Code history wasn't linked"),
                                   L10n.format("This profile already has its own %@ with the same names as your shared history, so it was left as is. Claude Code still opens with this account.", item))
        } catch {
            TerminalLauncher.alert(L10n.text("Could not open Terminal for Claude Code."), error.localizedDescription)
            return
        }
        let dir = folder ?? FileManager.default.homeDirectoryForCurrentUser
        let text = CodexTerminalScript.make(
            title: "Claude Code — \(name)",
            directory: dir.path,
            environment: [.init("CLAUDE_CONFIG_DIR", storage.profileHome(slug).path)],
            missingMessage: L10n.text("The claude command wasn't found. Install Claude Code, then run claude here."),
            command: "claude")
        do {
            try await TerminalLauncher.run(text, name: "claude-" + slug)
        } catch {
            TerminalLauncher.alert(L10n.text("Could not open Terminal for Claude Code."), error.localizedDescription)
        }
    }

    func chooseFolder(slug: String, name: String) async {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = L10n.text("Open in Terminal")
        if await panel.begin() == .OK, let folder = panel.url {
            await open(slug: slug, name: name, folder: folder)
        }
    }
}

/// The shared memory library: registers the bundled `ProfilesMemoryMCP` server in
/// every Claude profile's `claude_desktop_config.json` (never the default
/// Claude's — CLAUDE.md #5), so all accounts read and write the same notes.
@MainActor
enum SharedMemoryManager {
    static let defaultsKey = "ClaudeProfilesSharedMemory"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: defaultsKey) }

    /// The bundled server next to the app binary (works for the .app and `swift run`).
    static var serverPath: String? {
        guard let exe = Bundle.main.executableURL else { return nil }
        let path = exe.deletingLastPathComponent().appendingPathComponent("ProfilesMemoryMCP").path
        return FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }

    static var instancesDir: URL {
        if let env = ProcessInfo.processInfo.environment["CLAUDE_PROFILES_INSTANCES_DIR"], env.hasPrefix("/") {
            return URL(fileURLWithPath: env, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude-instances", isDirectory: true)
    }

    /// Apply the current setting to every non-default profile. Returns the names
    /// of profiles whose config couldn't be updated (unreadable JSON is left alone).
    @discardableResult
    static func sync(_ profiles: [ProfileStat], enabled: Bool) -> [String] {
        guard let server = serverPath else { return enabled ? [L10n.text("memory server missing")] : [] }
        var failed: [String] = []
        for p in profiles where !p.isDefault && !p.slug.isEmpty {
            let dir = instancesDir.appendingPathComponent(p.slug, isDirectory: true)
            guard FileManager.default.fileExists(atPath: dir.path) else { continue }
            do { try ClaudeDesktopMCPConfig.apply(enabled: enabled, serverPath: server, dataDir: dir) }
            catch { failed.append(p.name) }
        }
        return failed
    }

    static func openFolder() {
        let root = SharedMemoryStore.standard.root
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        NSWorkspace.shared.open(root)
    }
}
