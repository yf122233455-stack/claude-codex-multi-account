import AppKit
import Foundation
import Observation
import ProfilesCore
import ProfilesUI

/// A named Codex login. `shared` accounts use the stock Codex chats and project
/// list and switch with each other (one at a time); separate accounts keep their
/// own and can run alongside anything.
struct CodexAccount: Identifiable, Codable {
    let id: UUID
    var name: String
    var shared: Bool

    init(id: UUID, name: String, shared: Bool) {
        self.id = id
        self.name = name
        self.shared = shared
    }

    // Accounts saved before modes existed were all shared.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        shared = try c.decodeIfPresent(Bool.self, forKey: .shared) ?? true
    }
}

/// A Codex desktop process we launched for an account (pid + launch date pin it,
/// so a relaunched process can't be mistaken for it).
private struct CodexInstance: Codable {
    let pid: Int32
    let launchedAt: Date
    let accountID: UUID

    func matches(_ app: NSRunningApplication) -> Bool {
        app.processIdentifier == pid && app.launchDate == launchedAt
    }
}

@MainActor @Observable
final class CodexAccounts {
    private static let bundleID = "com.openai.codex"
    private static let accountsKey = "CodexAccounts"
    private static let instancesKey = "CodexAccountInstances"
    private static let legacyInstanceKey = "CodexAccountInstance"
    private static let homeKey = "CodexSharedStateLocation"
    private static let launchStatsKey = "CodexAccountLaunchStats"
    private static let usageKey = "CodexAccountUsage"
    private static let launchLogKey = "CodexSharedLaunchLog"
    private static let historyLen = 60

    /// Local-only launch stats per tile id (the "analytics" CLAUDE.md allows).
    private struct LaunchStat: Codable { var opens: Int; var last: String }
    private var launchStats: [String: LaunchStat] = [:]

    /// Live tree metrics per running tile id (sampled each dashboard tick).
    private(set) var live: [String: (cpu: Double, mem: Double, procs: Int)] = [:]
    private(set) var cpuHistory: [String: [Double]] = [:]
    private(set) var memHistory: [String: [Double]] = [:]
    private var sampling = false

    /// Last usage limits seen per tile id, kept so a stopped account still shows
    /// where it stood. Read from Codex's own session files (see `CodexUsageReader`).
    private(set) var usage: [String: CodexUsage] = [:]
    private var usageReadAt = Date.distantPast
    /// Running Codex CLI sessions per tile id (CPU / memory of their trees).
    private(set) var cli: [String: CLIUsage] = [:]
    private(set) var cliSessions: [String: CLISession] = [:]
    private var cliCPU: [String: [Double]] = [:]
    private var cliMem: [String: [Double]] = [:]
    /// The last `ps` table (shared with the Claude side for its CLI sessions).
    private(set) var lastTable: ProcessTable?
    /// Starts of shared desktops (ours and any seen running), to credit usage events.
    private var launchLog: [CodexLaunchMark] = []

    private let defaults: UserDefaults
    private let storage: CodexProfileStorage
    private var instances: [CodexInstance] = []

    private(set) var accounts: [CodexAccount]
    private(set) var switching = false
    /// The shared (stock) project list.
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
        instances = defaults.data(forKey: Self.instancesKey).flatMap {
            try? JSONDecoder().decode([CodexInstance].self, from: $0)
        } ?? (defaults.data(forKey: Self.legacyInstanceKey).flatMap {
            try? JSONDecoder().decode(CodexInstance.self, from: $0)
        }.map { [$0] } ?? [])
        launchStats = defaults.data(forKey: Self.launchStatsKey).flatMap {
            try? JSONDecoder().decode([String: LaunchStat].self, from: $0)
        } ?? [:]
        usage = defaults.data(forKey: Self.usageKey).flatMap {
            try? JSONDecoder().decode([String: CodexUsage].self, from: $0)
        } ?? [:]
        launchLog = defaults.data(forKey: Self.launchLogKey).flatMap {
            try? JSONDecoder().decode([CodexLaunchMark].self, from: $0)
        } ?? []
        // Bring existing shared accounts up to date with AGENTS.md / skills
        // (best effort; collisions are left untouched).
        for account in accounts where account.shared
            && FileManager.default.fileExists(atPath: storage.profileHome(account.id).path) {
            storage.linkInstructions(account.id)
        }
    }

    var existingAccountTitle: String { L10n.text("Current Codex installation") }

    // MARK: Which Codex is which

    private var runningApps: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).filter { !$0.isTerminated }
    }

    /// Running Codex processes by tile id. A process we launched for an account
    /// maps to it; any other running Codex is the stock installation.
    var runningByTile: [String: NSRunningApplication] {
        var out: [String: NSRunningApplication] = [:]
        for app in runningApps {
            if let inst = instances.first(where: { $0.matches(app) }) {
                out[inst.accountID.uuidString] = app
            } else if out[CodexStat.stockID] == nil {
                out[CodexStat.stockID] = app
            }
        }
        return out
    }

    /// Running Codex windows to tile, in dashboard order (stock first): the
    /// account name (for skip messages) and its process id.
    var windowTargets: [(name: String, pid: Int32)] {
        let running = runningByTile
        return stats.compactMap { stat in
            running[stat.id].map { (stat.name, $0.processIdentifier) }
        }
    }

    private func isShared(_ tileID: String) -> Bool {
        tileID == CodexStat.stockID || accounts.first { $0.id.uuidString == tileID }?.shared ?? true
    }

    /// Running processes that belong to the shared group (stock + shared accounts).
    private var runningShared: [(id: String, app: NSRunningApplication)] {
        runningByTile.filter { isShared($0.key) }.map { ($0.key, $0.value) }
    }

    // MARK: Dashboard stats

    /// One row per account (stock first), with live metrics on running ones.
    var stats: [CodexStat] {
        let running = runningByTile
        let ids = [(CodexStat.stockID, existingAccountTitle, true)] + accounts.map { ($0.id.uuidString, $0.name, $0.shared) }
        return ids.map { id, name, shared in
            let l = launchStats[id]
            let m = running[id] != nil ? live[id] : nil
            return CodexStat(id: id, name: name, running: running[id] != nil,
                             cpu: m?.cpu ?? 0, mem: m?.mem ?? 0, procs: m?.procs ?? 0,
                             opens: l?.opens ?? 0, last: l?.last ?? "", shared: shared,
                             usage: usage[id], cli: cli[id])
        }
    }

    /// Sample every running Codex's process tree (one `ps`, off the main thread).
    func sample() async {
        guard !sampling else { return }
        sampling = true
        defer { sampling = false }
        await refreshUsage()
        let running = runningByTile
        let table = await Task.detached { () -> ProcessTable in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/ps")
            p.arguments = ProcessTable.psArguments
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return ProcessTable(rows: []) }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return ProcessTable.parse(String(decoding: data, as: UTF8.self))
        }.value
        lastTable = table
        await sampleCLI(table)
        guard !running.isEmpty else { live = [:]; return }
        var next: [String: (cpu: Double, mem: Double, procs: Int)] = [:]
        for (id, app) in running {
            let t = table.totals(app.processIdentifier)
            guard t.procs > 0 else { continue }
            next[id] = (t.cpu, t.memMB, t.procs)
            cpuHistory[id, default: []].append(t.cpu)
            memHistory[id, default: []].append(t.memMB)
            if cpuHistory[id]!.count > Self.historyLen { cpuHistory[id]!.removeFirst(cpuHistory[id]!.count - Self.historyLen) }
            if memHistory[id]!.count > Self.historyLen { memHistory[id]!.removeFirst(memHistory[id]!.count - Self.historyLen) }
        }
        live = next
    }

    // MARK: Codex CLI sessions

    /// Which account each running Codex CLI process belongs to (pid → tile id,
    /// nil = not one of ours). A process keeps its home for life, so `lsof` runs
    /// once per new pid.
    private var cliOwner: [Int32: String?] = [:]

    /// Attribute running `codex` CLI processes to accounts by the lock file each
    /// keeps under its CODEX_HOME, then total their CPU / memory.
    private func sampleCLI(_ table: ProcessTable) async {
        let procs = table.codexCLIProcesses()
        let alive = Set(procs.map(\.pid))
        cliOwner = cliOwner.filter { alive.contains($0.key) }
        let homes = [(id: CodexStat.stockID, path: storage.sharedHome.path)]
            + accounts.map { (id: $0.id.uuidString, path: storage.profileHome($0.id).path) }
        let fresh = procs.map(\.pid).filter { cliOwner[$0] == nil }
        if !fresh.isEmpty {
            let found = await Task.detached { () -> [(Int32, String?)] in
                fresh.map { pid in (pid, codexCLIOwner(openFiles: Self.openFiles(pid), homes: homes)) }
            }.value
            for (pid, owner) in found { cliOwner[pid] = .some(owner) }
        }
        var roots: [String: [Int32]] = [:]
        for p in procs { if case .some(.some(let id)) = cliOwner[p.pid] { roots[id, default: []].append(p.root) } }
        var next: [String: CLIUsage] = [:]
        for (id, r) in roots { if let u = table.usage(of: r) { next[id] = u } }
        if next != cli { cli = next }
        let sessions = CLISession.fold(next, cpu: &cliCPU, mem: &cliMem)
        if sessions != cliSessions { cliSessions = sessions }
    }

    /// Paths of a process's open files (`lsof -Fn`, names only).
    nonisolated private static func openFiles(_ pid: Int32) -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        p.arguments = ["-w", "-n", "-P", "-Fn", "-p", String(pid)]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n")
            .compactMap { $0.hasPrefix("n/") ? String($0.dropFirst()) : nil }
    }

    /// Re-read usage limits at most every 15 s (a few file tails, off the main thread).
    private func refreshUsage() async {
        guard Date().timeIntervalSince(usageReadAt) >= 15 else { return }
        usageReadAt = Date()
        let shared = CodexUsageReader(home: storage.sharedHome)
        let separate = accounts.filter { !$0.shared }.map {
            ($0.id.uuidString, CodexUsageReader(home: storage.profileHome($0.id)))
        }
        let read = await Task.detached { () -> (CodexUsage?, [(String, CodexUsage)]) in
            (shared.latest(), separate.compactMap { id, reader in reader.latest().map { (id, $0) } })
        }.value
        var next = usage
        func keep(_ id: String, _ u: CodexUsage) {
            if let old = next[id], old.observedAt >= u.observedAt { return }
            next[id] = u
        }
        // Note every shared desktop seen running (also ones opened outside this app).
        var log = launchLog
        for (id, app) in runningShared {
            if let since = app.launchDate { log = codexRecordLaunch(CodexLaunchMark(id: id, since: since), in: log) }
        }
        if log != launchLog {
            launchLog = log
            defaults.set(try? JSONEncoder().encode(log), forKey: Self.launchLogKey)
        }
        // The shared sessions folder: credit the shared account running at the time.
        if let u = read.0 { keep(codexUsageOwner(of: u, launches: launchLog), u) }
        for (id, u) in read.1 { keep(id, u) }
        if next != usage {
            usage = next
            defaults.set(try? JSONEncoder().encode(usage), forKey: Self.usageKey)
        }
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

    private func saveInstances() {
        // Forget processes that are gone.
        let apps = runningApps
        instances = instances.filter { inst in apps.contains { inst.matches($0) } }
        defaults.set(try? JSONEncoder().encode(instances), forKey: Self.instancesKey)
        defaults.removeObject(forKey: Self.legacyInstanceKey)
    }

    /// The main window's Codex section, built from the current state.
    var sectionModel: CodexSectionModel {
        CodexSectionModel(
            stats: stats,
            cpu: cpuHistory,
            mem: memHistory,
            projects: projectFolders.map { CodexProjectItem(path: $0.directory.path, name: $0.name) },
            switching: switching,
            error: errorMessage,
            cli: cliSessions
        )
    }

    /// Project folders for one tile: the shared list, or a separate account's own.
    func projects(for tileID: String) -> [CodexProjectItem] {
        if !isShared(tileID), let account = accounts.first(where: { $0.id.uuidString == tileID }) {
            return storage.isolatedProjectFolders(account.id).map { CodexProjectItem(path: $0.directory.path, name: $0.name) }
        }
        return projectFolders.map { CodexProjectItem(path: $0.directory.path, name: $0.name) }
    }

    // MARK: Account mode

    /// Switch an account between shared and separate. Shared → separate keeps the
    /// shared chats where they are; separate → shared is refused once the account
    /// has chats of its own (two histories can't be merged safely).
    func setShared(_ shared: Bool, tileID: String) {
        guard let i = accounts.firstIndex(where: { $0.id.uuidString == tileID }), accounts[i].shared != shared else { return }
        errorMessage = nil
        if runningByTile[tileID] != nil {
            errorMessage = L10n.text("Quit this Codex account before changing how it stores chats.")
            return
        }
        let id = accounts[i].id
        do {
            if shared { try storage.makeShared(id) } else { try storage.makeIsolated(id) }
        } catch CodexProfileStorage.ModeError.hasOwnHistory {
            errorMessage = L10n.text("This account already has its own chats, so it can't share the common ones. Create a new shared account instead.")
            return
        } catch {
            errorMessage = L10n.text("Could not change this account's storage. Check the profile folder and try again.")
            return
        }
        var next = accounts
        next[i].shared = shared
        save(next)
    }

    private func save(_ next: [CodexAccount]) {
        if let data = try? JSONEncoder().encode(next) {
            defaults.set(data, forKey: Self.accountsKey)
            defaults.set(storage.sharedHome.path, forKey: Self.homeKey)
            accounts = next
        } else {
            errorMessage = L10n.text("Could not save this account.")
        }
    }

    // MARK: Codex CLI in Terminal

    /// Open Terminal running the Codex CLI as this account, in `folder` (home when
    /// nil). It uses the same CODEX_HOME as the account's desktop app — shared
    /// accounts share the stock chats, separate ones use their own. Only paths are
    /// exported; the login itself stays inside that CODEX_HOME.
    /// The account's display name and the variables that make `codex` run as it
    /// (preparing its folder first). Nil (with errorMessage set) on failure.
    private func cliEnvironment(tileID: String) -> (name: String, env: [CodexTerminalScript.Variable])? {
        if tileID == CodexStat.stockID {
            return (existingAccountTitle, [.init("CODEX_HOME", storage.sharedHome.path)])
        }
        guard let account = accounts.first(where: { $0.id.uuidString == tileID }) else { return nil }
        do {
            if account.shared { try storage.prepare(account.id) } else { try storage.prepareIsolated(account.id) }
        } catch {
            errorMessage = L10n.text("Could not prepare shared Codex chats. Check the profile folder and try again.")
            return nil
        }
        return (account.name, [.init("CODEX_HOME", storage.profileHome(account.id).path),
                               .init("CODEX_SQLITE_HOME", account.shared ? storage.sqliteHome.path
                                                                         : storage.isolatedSqliteHome(account.id).path)])
    }

    /// Copy a one-line command that runs the Codex CLI as this account, for
    /// pasting into any terminal (Cursor, iTerm, …).
    func copyCLICommand(tileID: String) {
        errorMessage = nil
        guard let (_, env) = cliEnvironment(tileID: tileID) else { return }
        let line = CodexTerminalScript.pasteableCommand(environment: env, command: "codex")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(line, forType: .string)
    }

    func openTerminal(tileID: String, folder: URL?) async {
        errorMessage = nil
        guard let (name, env) = cliEnvironment(tileID: tileID) else { return }
        let directory = folder ?? FileManager.default.homeDirectoryForCurrentUser
        let text = CodexTerminalScript.make(
            title: "Codex — \(name)",
            directory: directory.path,
            environment: env,
            missingMessage: L10n.text("The codex command wasn't found. Install the Codex CLI (npm i -g @openai/codex), then run codex here.")
        )
        do {
            try await TerminalLauncher.run(text, name: name)
        } catch {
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

    // MARK: Project folders

    func refreshProjects() {
        projectFolders = storage.projectFolders
    }

    func chooseProjectFolder(tileID: String? = nil) async {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = L10n.text("Open Project Folder")
        if await panel.begin() == .OK, let folder = panel.url {
            await openProjectFolder(folder, tileID: tileID)
        }
    }

    /// Open `folder` as a new thread in a running Codex: the given account's
    /// window, or the running shared one when no account is given. With several
    /// Codex windows open, the link goes straight to the right process.
    func openProjectFolder(_ folder: URL, tileID: String? = nil) async {
        guard !switching else { return }
        errorMessage = nil
        guard (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            errorMessage = L10n.text("This project folder is unavailable. Check its location.")
            return
        }
        let running = runningByTile
        let target: NSRunningApplication?
        if let tileID { target = running[tileID] } else { target = runningShared.first?.app }
        guard let target, let desktop = target.bundleURL else {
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
        if running.count > 1 {
            // Several Codex windows: macOS would pick one at random, so deliver the
            // link to this process directly (asks once for Automation permission).
            if URLRouter.forward(url, toPID: target.processIdentifier) {
                target.activate()
            } else {
                errorMessage = L10n.text("Could not open the project folder in Codex.")
            }
            return
        }
        do {
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: desktop, configuration: NSWorkspace.OpenConfiguration())
        } catch {
            errorMessage = L10n.text("Could not open the project folder in Codex.")
        }
    }

    // MARK: Accounts

    func add(_ proposedName: String, shared: Bool = true) -> Bool {
        let name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = L10n.text("Enter a unique account name.")
            return false
        }
        // "Codex-B" / "Codex B" / "codex_b" are the same name to a person.
        let key = CodexProfileStorage.nameKey(name)
        if let clash = accounts.first(where: { CodexProfileStorage.nameKey($0.name) == key })
            ?? (CodexProfileStorage.nameKey(existingAccountTitle) == key ? CodexAccount(id: UUID(), name: existingAccountTitle, shared: true) : nil) {
            errorMessage = L10n.format("An account with a similar name already exists: %@", clash.name)
            return false
        }
        errorMessage = nil
        save(accounts + [CodexAccount(id: UUID(), name: name, shared: shared)])
        return errorMessage == nil
    }

    /// Rename an added account. Returns an error message, or nil on success.
    /// Near-duplicate names (case, spaces, -, _) are refused like on add.
    func rename(tileID: String, to proposedName: String) -> String? {
        let name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return L10n.text("Enter a unique account name.") }
        guard let i = accounts.firstIndex(where: { $0.id.uuidString == tileID }) else { return nil }
        let key = CodexProfileStorage.nameKey(name)
        if let clash = accounts.first(where: { $0.id.uuidString != tileID && CodexProfileStorage.nameKey($0.name) == key }) {
            return L10n.format("An account with a similar name already exists: %@", clash.name)
        }
        if CodexProfileStorage.nameKey(existingAccountTitle) == key {
            return L10n.format("An account with a similar name already exists: %@", existingAccountTitle)
        }
        var next = accounts
        next[i] = CodexAccount(id: accounts[i].id, name: name, shared: accounts[i].shared)
        save(next)
        return nil
    }

    /// Remove an account: its own folder (login, desktop state, and a separate
    /// account's own chats) is deleted; shared chats are never touched.
    /// Refused while that account's Codex is running.
    @discardableResult
    func remove(tileID: String) -> Bool {
        guard let account = accounts.first(where: { $0.id.uuidString == tileID }) else { return false }
        errorMessage = nil
        if runningByTile[tileID] != nil {
            errorMessage = L10n.text("Quit this Codex account before removing it.")
            return false
        }
        do {
            try storage.remove(account.id)
        } catch {
            errorMessage = L10n.text("Could not remove this account's folder. Check its permissions and try again.")
            return false
        }
        save(accounts.filter { $0.id != account.id })
        launchStats.removeValue(forKey: tileID)
        defaults.set(try? JSONEncoder().encode(launchStats), forKey: Self.launchStatsKey)
        cpuHistory.removeValue(forKey: tileID)
        memHistory.removeValue(forKey: tileID)
        if usage.removeValue(forKey: tileID) != nil {
            defaults.set(try? JSONEncoder().encode(usage), forKey: Self.usageKey)
        }
        instances.removeAll { $0.accountID == account.id }
        saveInstances()
        return true
    }

    // MARK: Open / switch

    /// Open / switch to a tile by id (the stock installation or a named account).
    func open(tileID: String) async {
        if tileID == CodexStat.stockID {
            await open(nil)
        } else if let account = accounts.first(where: { $0.id.uuidString == tileID }) {
            await open(account)
        }
    }

    /// Separate accounts open alongside whatever is running. Shared accounts (and
    /// the stock install) switch: the running shared one is asked to quit first,
    /// so two writers never touch the same chat history.
    func open(_ account: CodexAccount?) async {
        guard !switching else { return }
        switching = true
        errorMessage = nil
        defer { switching = false }
        guard let desktop = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) else {
            errorMessage = L10n.text("Install the official ChatGPT desktop app to open Codex.")
            return
        }
        let tileID = account?.id.uuidString ?? CodexStat.stockID
        if let app = runningByTile[tileID] {
            app.activate()
            return
        }
        let shared = account?.shared ?? true

        if shared {
            let others = runningShared
            guard others.count <= 1 else {
                errorMessage = L10n.text("Close extra Codex windows before switching accounts.")
                return
            }
            if let active = others.first?.app {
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
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        // Always a new process: with a separate account already running, opening
        // the bundle would otherwise just bring that window forward.
        config.createsNewApplicationInstance = true
        if let account {
            do {
                if account.shared {
                    try storage.prepare(account.id)
                    try storage.restoreProjects(account.id)
                } else {
                    try storage.prepareIsolated(account.id)
                }
            } catch {
                errorMessage = L10n.text("Could not prepare shared Codex chats. Check the profile folder and try again.")
                return
            }
            let desktopData = storage.desktopData(account.id).path
            config.environment = [
                "CODEX_HOME": storage.profileHome(account.id).path,
                "CODEX_SQLITE_HOME": account.shared ? storage.sqliteHome.path : storage.isolatedSqliteHome(account.id).path,
                "CODEX_ELECTRON_USER_DATA_PATH": desktopData,
            ]
            config.arguments = ["--user-data-dir=\(desktopData)"]
        }
        do {
            let app = try await NSWorkspace.shared.openApplication(at: desktop, configuration: config)
            recordLaunch(tileID)
            if let account, let launched = app.launchDate {
                instances.append(CodexInstance(pid: app.processIdentifier, launchedAt: launched, accountID: account.id))
            }
            saveInstances()
        } catch {
            errorMessage = L10n.text("Could not open Codex. Try opening the account again.")
        }
    }
}
