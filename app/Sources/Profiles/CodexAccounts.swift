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
    }

    var existingAccountTitle: String { L10n.text("Current Codex installation") }

    /// Which tile's desktop is running now: an account's UUID string when the
    /// running app is the instance we launched for it, `CodexTile.stockID` for any
    /// other running Codex, nil when Codex isn't running.
    var activeTileID: String? {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID)
            .filter { !$0.isTerminated }
        guard let app = running.first else { return nil }
        if let instance, instance.matches(app) { return instance.accountID.uuidString }
        return CodexTile.stockID
    }

    /// The main window's Codex section, built from the current state.
    var sectionModel: CodexSectionModel {
        let active = activeTileID
        let tiles = [CodexTile(id: CodexTile.stockID, name: existingAccountTitle, active: active == CodexTile.stockID)]
            + accounts.map { CodexTile(id: $0.id.uuidString, name: $0.name, active: active == $0.id.uuidString) }
        return CodexSectionModel(
            tiles: tiles,
            projects: projectFolders.map { CodexProjectItem(path: $0.directory.path, name: $0.name) },
            switching: switching,
            error: errorMessage
        )
    }

    /// Open / switch to a tile by id (the stock installation or a named account).
    func open(tileID: String) async {
        if tileID == CodexTile.stockID {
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
            instance = account.flatMap { selected in
                app.launchDate.map { CodexInstance(pid: app.processIdentifier, launchedAt: $0, accountID: selected.id, sqliteLocation: sqlitePath) }
            }
            defaults.set(instance.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.instanceKey)
        } catch {
            errorMessage = L10n.text("Could not open Codex. Try opening the account again.")
        }
    }
}
