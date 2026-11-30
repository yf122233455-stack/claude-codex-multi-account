import AppKit
import Foundation
import Observation
import ProfilesCore
import ProfilesUI

struct CodexAccount: Identifiable, Codable {
    let id: UUID
    let name: String
}

private struct CodexInstance: Codable {
    let pid: Int32
    let launchedAt: Date
    let accountID: UUID
    let sqliteLocation: String?

    func matches(_ app: NSRunningApplication) -> Bool {
        app.processIdentifier == pid && app.launchDate == launchedAt
    }
}

@MainActor @Observable
final class CodexAccounts {
    private static let bundleID = "com.openai.codex"
    private static let accountsKey = "CodexAccounts"
    private static let instanceKey = "CodexAccountInstance"
    private static let homeKey = "CodexSharedStateLocation"
    private static let launchStatsKey = "CodexAccountLaunchStats"
    private static let historyLen = 60

    /// Local-only launch stats per tile id (the "analytics" CLAUDE.md allows):
    /// how many times Claude Profiles opened it, and the last day it did.
    private struct LaunchStat: Codable { var opens: Int; var last: String }
    private var launchStats: [String: LaunchStat] = [:]

    /// Live tree metrics of the running Codex desktop (sampled each dashboard tick).
    private(set) var live: (id: String, cpu: Double, mem: Double, procs: Int)?
    private(set) var cpuHistory: [String: [Double]] = [:]
    private(set) var memHistory: [String: [Double]] = [:]
    private var sampling = false

    private let defaults: UserDefaults
    private let storage: CodexProfileStorage
    private var instance: CodexInstance?

    private(set) var accounts: [CodexAccount]
    private(set) var switching = false
    private(set) var projectFolders: [CodexProjectFolder] = []
    var errorMessage: String?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let home = FileManager.default.homeDirectoryForCurrentUser
        let defaultCodexHome = home.appendingPathComponent(".codex", isDirectory: true)
        let inheritedHome = ProcessInfo.processInfo.environment["CODEX_HOME"]
        let resolvedHome = defaults.string(forKey: Self.homeKey) ?? inheritedHome
        let sharedHome = resolvedHome.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0, isDirectory: true) : nil }
        let appSupport = home.appendingPathComponent("Library/Application Support/Claude Profiles/Codex", isDirectory: true)
        storage = CodexProfileStorage(sharedHome: sharedHome ?? defaultCodexHome, profilesDirectory: appSupport)
        accounts = defaults.data(forKey: Self.accountsKey).flatMap {
            try? JSONDecoder().decode([CodexAccount].self, from: $0)
        } ?? []
        instance = defaults.data(forKey: Self.instanceKey).flatMap {
            try? JSONDecoder().decode(CodexInstance.self, from: $0)
        }
        launchStats = defaults.data(forKey: Self.launchStatsKey).flatMap {
            try? JSONDecoder().decode([String: LaunchStat].self, from: $0)
        } ?? [:]
    }

    // MARK: Dashboard stats

    /// One row per account (stock first), with live metrics on the running one.
    var stats: [CodexStat] {
        let active = activeTileID
        let ids = [(CodexStat.stockID, existingAccountTitle)] + accounts.map { ($0.id.uuidString, $0.name) }
        return ids.map { id, name in
            let l = launchStats[id]
            let running = active == id
            let m = (running && live?.id == id) ? live : nil
            return CodexStat(id: id, name: name, running: running,
                             cpu: m?.cpu ?? 0, mem: m?.mem ?? 0, procs: m?.procs ?? 0,
                             opens: l?.opens ?? 0, last: l?.last ?? "")
        }
    }

    /// Sample the running Codex desktop's process tree (one `ps`, off the main
    /// thread) and extend that account's CPU / memory history.
    func sample() async {
        guard !sampling else { return }
        sampling = true
        defer { sampling = false }
        guard let id = activeTileID,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID)
                .first(where: { !$0.isTerminated }) else {
            live = nil
            return
        }
        let pid = app.processIdentifier
        let table = await Task.detached { () -> ProcessTable in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/ps")
            p.arguments = ["-axo", "pid=,ppid=,pcpu=,rss="]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return ProcessTable(rows: []) }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return ProcessTable.parse(String(decoding: data, as: UTF8.self))
        }.value
        let t = table.totals(pid)
        guard t.procs > 0 else { live = nil; return }
        live = (id, t.cpu, t.memMB, t.procs)
        cpuHistory[id, default: []].append(t.cpu)
        memHistory[id, default: []].append(t.memMB)
        if cpuHistory[id]!.count > Self.historyLen { cpuHistory[id]!.removeFirst(cpuHistory[id]!.count - Self.historyLen) }
        if memHistory[id]!.count > Self.historyLen { memHistory[id]!.removeFirst(memHistory[id]!.count - Self.historyLen) }
    }

    private func recordLaunch(_ id: String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        var s = launchStats[id] ?? LaunchStat(opens: 0, last: "")
        s.opens += 1
        s.last = f.string(from: Date())
        launchStats[id] = s
        defaults.set(try? JSONEncoder().encode(launchStats), forKey: Self.launchStatsKey)
    }

    var existingAccountTitle: String { L10n.text("Current Codex installation") }

    /// Which tile's desktop is running now: an account's UUID string when the
    /// running app is the instance we launched for it, `CodexStat.stockID` for any
    /// other running Codex, nil when Codex isn't running.
    var activeTileID: String? {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID)
            .filter { !$0.isTerminated }
        guard let app = running.first else { return nil }
        if let instance, instance.matches(app) { return instance.accountID.uuidString }
        return CodexStat.stockID
    }

    /// The main window's Codex section, built from the current state.
    var sectionModel: CodexSectionModel {
        CodexSectionModel(
            stats: stats,
            cpu: cpuHistory,
            mem: memHistory,
            projects: projectFolders.map { CodexProjectItem(path: $0.directory.path, name: $0.name) },
            switching: switching,
            error: errorMessage
        )
    }

    // MARK: Codex CLI in Terminal

    /// Open Terminal running the Codex CLI as this account, in `folder` (home when
    /// nil). A named account gets its own CODEX_HOME — the same one its desktop app
    /// uses, so the CLI shares that login and the shared chat history. Only paths
    /// are exported; the login itself stays inside that CODEX_HOME.
    func openTerminal(tileID: String, folder: URL?) async {
        errorMessage = nil
        let name: String
        var env: [CodexTerminalScript.Variable] = []
        if tileID == CodexStat.stockID {
            name = existingAccountTitle
            env.append(.init("CODEX_HOME", storage.sharedHome.path))
        } else if let account = accounts.first(where: { $0.id.uuidString == tileID }) {
            name = account.name
            do {
                try storage.prepare(account.id)
            } catch {
                errorMessage = L10n.text("Could not prepare shared Codex chats. Check the profile folder and try again.")
                return
            }
            env.append(.init("CODEX_HOME", storage.profileHome(account.id).path))
            env.append(.init("CODEX_SQLITE_HOME", storage.sqliteHome.path))
        } else {
            return
        }
        let directory = folder ?? FileManager.default.homeDirectoryForCurrentUser
        let text = CodexTerminalScript.make(
            title: "Codex — \(name)",
            directory: directory.path,
            environment: env,
            missingMessage: L10n.text("The codex command wasn't found. Install the Codex CLI (npm i -g @openai/codex), then run codex here.")
        )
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
            errorMessage = L10n.text("Could not open Terminal for the Codex CLI.")
        }
    }

    /// Ask for a folder, then open the Codex CLI there.
    func chooseTerminalFolder(tileID: String) async {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = L10n.text("Open in Terminal")
        if await panel.begin() == .OK, let folder = panel.url {
            await openTerminal(tileID: tileID, folder: folder)
        }
    }

    /// Open / switch to a tile by id (the stock installation or a named account).
    func open(tileID: String) async {
        if tileID == CodexStat.stockID {
            await open(nil)
        } else if let account = accounts.first(where: { $0.id.uuidString == tileID }) {
            await open(account)
        }
    }

    func refreshProjects() {
        projectFolders = storage.projectFolders
    }

    func chooseProjectFolder() async {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = L10n.text("Open Project Folder")
        if await panel.begin() == .OK, let folder = panel.url {
            await openProjectFolder(folder)
        }
    }

    func openProjectFolder(_ folder: URL) async {
        guard !switching else { return }
        errorMessage = nil
        guard (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            errorMessage = L10n.text("This project folder is unavailable. Check its location.")
            return
        }
        let active = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID)
            .filter { !$0.isTerminated }
        guard active.count == 1, let desktop = active.first?.bundleURL else {
            errorMessage = L10n.text("Open one Codex account before opening a project folder.")
            return
        }
        var link = URLComponents()
        link.scheme = "codex"
        link.host = "threads"
        link.path = "/new"
        link.queryItems = [URLQueryItem(name: "path", value: folder.path)]
        link.percentEncodedQuery = link.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = link.url else { return }
        do {
            _ = try await NSWorkspace.shared.open(
                [url], withApplicationAt: desktop, configuration: NSWorkspace.OpenConfiguration()
            )
        } catch {
            errorMessage = L10n.text("Could not open the project folder in Codex.")
        }
    }

    func add(_ proposedName: String) -> Bool {
        let name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty,
              !accounts.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame })
        else {
            errorMessage = L10n.text("Enter a unique account name.")
            return false
        }
        let next = accounts + [CodexAccount(id: UUID(), name: name)]
        do {
            defaults.set(try JSONEncoder().encode(next), forKey: Self.accountsKey)
            defaults.set(storage.sharedHome.path, forKey: Self.homeKey)
            accounts = next
            errorMessage = nil
            return true
        } catch {
            errorMessage = L10n.text("Could not save this account.")
            return false
        }
    }

    /// Switch the running desktop rather than open two writers to the same
    /// history. The existing app is asked to quit normally and may decline.
    func open(_ account: CodexAccount?) async {
        guard !switching else { return }
        switching = true
        errorMessage = nil
        defer { switching = false }
        guard let desktop = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) else {
            errorMessage = L10n.text("Install the official ChatGPT desktop app to open Codex.")
            return
        }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID)
            .filter { !$0.isTerminated }
        guard running.count <= 1 else {
            errorMessage = L10n.text("Close extra Codex windows before switching accounts.")
            return
        }
        let active = running.first
        let activeID = active.flatMap { app in instance.flatMap { $0.matches(app) ? $0.accountID : nil } }
        // If a managed instance was relaunched externally, its old PID cannot
        // establish that the current process is the stock installation.
        let sqlitePath = storage.sqliteHome.path
        let currentStoreMatches = account == nil ? instance == nil : instance?.sqliteLocation == sqlitePath
        let alreadyOpen = active != nil && activeID == account?.id && currentStoreMatches
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        if !alreadyOpen, let account {
            do {
                try storage.prepare(account.id)
            } catch {
                errorMessage = L10n.text("Could not prepare shared Codex chats. Check the profile folder and try again.")
                return
            }
            let desktopData = storage.desktopData(account.id).path
            config.createsNewApplicationInstance = true
            config.environment = [
                "CODEX_HOME": storage.profileHome(account.id).path,
                "CODEX_SQLITE_HOME": sqlitePath,
                "CODEX_ELECTRON_USER_DATA_PATH": desktopData,
            ]
            config.arguments = ["--user-data-dir=\(desktopData)"]
        }

        if let active, !alreadyOpen {
            guard active.terminate() else {
                errorMessage = L10n.text("Codex did not close. Save your work and try again.")
                return
            }
            for _ in 0..<60 where !active.isTerminated {
                try? await Task.sleep(for: .milliseconds(200))
            }
            guard active.isTerminated else {
                errorMessage = L10n.text("Codex did not close. Save your work and try again.")
                return
            }
        }

        if alreadyOpen, let active {
            active.activate()
            return
        }
        if let account {
            do {
                try storage.restoreProjects(account.id)
            } catch {
                errorMessage = L10n.text("Could not restore the saved Codex projects.")
                return
            }
        }
        do {
            let app = try await NSWorkspace.shared.openApplication(at: desktop, configuration: config)
            recordLaunch(account?.id.uuidString ?? CodexStat.stockID)
            instance = account.flatMap { selected in
                app.launchDate.map { CodexInstance(pid: app.processIdentifier, launchedAt: $0, accountID: selected.id, sqliteLocation: sqlitePath) }
            }
            defaults.set(instance.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.instanceKey)
        } catch {
            errorMessage = L10n.text("Could not open Codex. Try opening the account again.")
        }
    }
}
