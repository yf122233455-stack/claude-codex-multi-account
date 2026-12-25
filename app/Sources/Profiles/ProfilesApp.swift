import SwiftUI
import os
import ProfilesCore
import ProfilesUI

@main
struct ProfilesApp: App {
    @State private var store = StatsStore(
        engine: EngineClient(enginePath: resolveEnginePath()),
        clock: WindowVisibility.shared.clock
    )
    @State private var codexAccounts = CodexAccounts()
    /// Claude Code per profile (Terminal + shared conversation history).
    @State private var claudeCode = ClaudeCodeLauncher()
    /// Settings › Shared memory (the bundled MCP server in every Claude profile).
    @AppStorage(SharedMemoryManager.defaultsKey) private var sharedMemory = false
    @Environment(\.openWindow) private var openWindow
    @State private var selection: String?
    /// The detail column's master-detail navigation stack. Empty = the overview
    /// (card grid / list); a single pushed slug = that profile's maximized detail
    /// page. Kept in sync with `selection` by `DashboardView`.
    @State private var navPath: [String] = []
    /// Detail layout: card grid (default) or the dense list. Toolbar-driven.
    @State private var viewMode: ProfileViewMode = .grid
    /// Sidebar page.
    @State private var page: DashboardPage = .overview
    /// Which modal (if any) is presented. The scene owns this — the sheet views are
    /// pure and never call the engine themselves (CLAUDE.md non-negotiables).
    @State private var activeSheet: DashboardSheet?
    /// The loaded Remote info + display name, set by `presentRemote` before the
    /// Remote sheet opens (so the sheet renders already populated).
    @State private var loadedRemote: (name: String, info: RemoteInfo)?
    /// A card overflow action awaiting confirmation. Force Quit and Restart kill /
    /// cycle the user's live Claude, so they route through a `.confirmationDialog`
    /// before firing; graceful Quit fires directly (no pending). Cleared on confirm
    /// or cancel.
    @State private var pendingCardAction: PendingCardAction?

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    /// Whether Claude Profiles is the registered `claude://` handler (the router).
    @State private var routingEnabled = URLRouter.isEnabled()
    /// Settings › Appearance: follow the system (default), or force light / dark.
    @AppStorage(AppearanceChoice.defaultsKey) private var appearanceRaw = AppearanceChoice.system.rawValue
    private var appearance: AppearanceChoice { AppearanceChoice(rawValue: appearanceRaw) ?? .system }
    /// Settings › Theme (warm / cool palette).
    @AppStorage(Theme.Palette.defaultsKey) private var paletteRaw = Theme.Palette.ember.rawValue
    private var palette: Theme.Palette {
        let p = Theme.Palette(rawValue: paletteRaw) ?? .ember
        Theme.palette = p   // tokens read this on access
        return p
    }

    var body: some Scene {
        // A new id starts from `defaultSize` instead of a remembered small frame.
        WindowGroup("Claude & Codex Multi-Account", id: "dashboard") {
            // Tile-first: no sidebar. The overview is the card grid or the list;
            // a card's "Details ›" (or a list row) pushes the detail page.
            DashboardView(store: store, page: $page,
                          onCleanup: { activeSheet = .cleanup },
                          onSettings: { presentSettings() },
                          codexAccounts: codexAccounts,
                          selection: $selection, navPath: $navPath,
                          viewMode: $viewMode,
                          onRemote: { slug in presentRemote(slug) },
                          onNewProfile: { activeSheet = .newProfile },
                          onNewCodexAccount: { activeSheet = .newCodexAccount },
                          onCardAction: { action, slug in handleCardAction(action, slug) })
                .navigationTitle("")
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        if page != .overview {
                        Picker(L10n.text("View"), selection: $viewMode) {
                            ForEach(ProfileViewMode.allCases) { mode in
                                Image(nsImage: mode.icon.templateImage(size: 15))
                                    .accessibilityLabel(mode.label)
                                    .tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .help(L10n.text("View"))
                        .accessibilityIdentifier("toolbar-viewmode")
                        }
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        Menu {
                            Button(L10n.text("Claude windows")) { arrange(.desktop) }
                            Button(L10n.text("Codex windows")) { arrange(.codex) }
                            Button(L10n.text("Terminals")) { arrange(.terminals) }
                            Divider()
                            Button(L10n.text("Everything")) { arrange(.both) }
                        } label: {
                            toolbarLabel(L10n.text("Stack"), .stack)
                        }
                        .help(L10n.text("Stack"))
                        .accessibilityIdentifier("toolbar-stack")
                        .pointerCursor()


                    }
                }
            // Tall enough that sheets (Settings, Remote) always fit inside the window.
            .frame(minWidth: 760, idealWidth: 1200, maxWidth: .infinity,
                   minHeight: 660, idealHeight: 820, maxHeight: .infinity)
            .background(Theme.canvas)
            .preferredColorScheme(appearance.colorScheme)
            .environment(\.claudeCode, claudeCodeActions)
            .environment(\.renameAccount, { target in renameAccount(target) })
            .environment(\.claudeUsage, claudeCode.usage)
            .environment(\.claudeCLI, claudeCode.cliSessions)
            // Each stats tick: pick up limits the profiles' status lines saved.
            .onChange(of: store.profiles) { _, fresh in
                claudeCode.refreshUsage(fresh.map(\.effSlug), table: codexAccounts.lastTable)
            }
            // New / removed profiles: link their Claude Code history and keep the
            // shared-memory registration in step with the setting.
            .onChange(of: store.profiles.map(\.effSlug)) { _, slugs in
                claudeCode.prepareAll(slugs)
                claudeCode.refreshProjects()
                if sharedMemory { SharedMemoryManager.sync(store.profiles, enabled: true) }
            }
            // Let the ambient glow run under a transparent title bar.
            .toolbarBackground(.hidden, for: .windowToolbar)
            // Re-create the tree when the palette changes so every token re-resolves.
            .id(palette)
            .onAppear {
                routingEnabled = URLRouter.isEnabled()
                WindowVisibility.shared.start()
                store.start()
                // Deliver `claude://` links (and any that launched us) to the router.
                let routed = store
                CallbackBridge.shared.handler = { url in
                    Task { @MainActor in await CallbackRouter(store: routed).route(url) }
                }
            }
            .sheet(item: $activeSheet) { sheet in
                sheetContent(for: sheet)
            }
            // Disruptive card actions (Force Quit / Restart) confirm before firing.
            // Graceful Quit never reaches here — it fires directly in `handleCardAction`.
            .confirmationDialog(
                pendingCardAction?.title ?? "",
                isPresented: pendingDialogBinding,
                titleVisibility: .visible,
                presenting: pendingCardAction
            ) { pending in
                Button(pending.confirmLabel, role: pending.confirmRole) {
                    runCardAction(pending)
                }
                Button(L10n.text("Cancel"), role: .cancel) { pendingCardAction = nil }
            } message: { pending in
                Text(pending.message)
            }
        }
        .defaultSize(width: 1200, height: 820)
        .windowToolbarStyle(.unified)
        // Min size follows the content's minimum, freely resizable above it.
        .windowResizability(.contentMinSize)
        .commands {
            // "New" lives in each section header now; the menu keeps the shortcuts.
            CommandGroup(replacing: .appSettings) {
                Button(L10n.text("Settings…")) { presentSettings() }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .newItem) {
                Button(L10n.text("New Profile")) { activeSheet = .newProfile }
                    .keyboardShortcut("n", modifiers: .command)
                Button(L10n.text("New Codex account")) { activeSheet = .newCodexAccount }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandMenu("Codex") {
                Button(L10n.text("Manage Codex Accounts…"), action: showCodexAccounts)
            }
        }

        Window(L10n.text("Codex Accounts"), id: "codex-accounts") {
            CodexAccountsSheet(accounts: codexAccounts)
                .preferredColorScheme(appearance.colorScheme)
        }
        .windowResizability(.contentSize)

        // Menu-bar switcher. Shares the one `@Observable StatsStore` with the window,
        // so the running dots match by construction (no second poll loop). Rebuilds
        // from `store.profiles` each open; tapping a row raises that instance's
        // windows in-process (focus by PID — never the shared bundle id). The
        // template SF Symbol tints to the menu bar automatically.
        MenuBarExtra {
            ForEach(sortProfiles(store.profiles)) { stat in
                Button {
                    focusInstance(stat.effSlug)
                } label: {
                    // `.menu` style renders these as native menu items; the running
                    // state reads as a mint-dot suffix (custom swatches don't survive
                    // the native menu), keeping the tell consistent with the window.
                    Text(stat.running ? "\(stat.displayName)  ●" : stat.displayName)
                }
                .accessibilityIdentifier("menubar-row-\(stat.effSlug)")
            }
            Divider()
            Menu(L10n.text("Sign in with…")) {
                ForEach(sortProfiles(store.profiles)) { stat in
                    Button(stat.displayName) { signIn(stat.effSlug, name: stat.displayName) }
                        .accessibilityIdentifier("menubar-signin-\(stat.effSlug)")
                }
            }
            Menu("Codex") {
                Button(codexAccounts.existingAccountTitle) { openCodex(nil) }
                    .disabled(codexAccounts.switching)
                ForEach(codexAccounts.accounts) { account in
                    Button(account.name) { openCodex(account) }
                        .disabled(codexAccounts.switching)
                }
                Divider()
                Button(L10n.text("Manage Codex Accounts…"), action: showCodexAccounts)
            }
            Button(L10n.text("Stack Windows")) { arrange(.both) }
                .accessibilityIdentifier("menubar-stack")
            Divider()
            Button(L10n.text("New Profile")) { activeSheet = .newProfile }
                .keyboardShortcut("n", modifiers: .command)
                .accessibilityIdentifier("menubar-new-profile")
            Button(L10n.text("Quit")) { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q", modifiers: .command)
                .accessibilityIdentifier("menubar-quit")
        } label: {
            Image(nsImage: RIcon.logo.templateImage(size: 17, weight: 1.15))
                .accessibilityLabel("Claude & Codex Multi-Account")
        }
    }

    /// A toolbar item label: Reicon glyph as a template image (so the toolbar tints
    /// it natively, incl. pressed / disabled states) + the title for "Icon and Text".
    private func toolbarLabel(_ title: String, _ icon: RIcon) -> some View {
        Label { Text(title) } icon: { Image(nsImage: icon.templateImage(size: 17)) }
    }

    // MARK: Card overflow (Restart / Quit / Force Quit)
    //
    // The scene owns the engine call (CLAUDE.md non-negotiables); the card just emits
    // the intent. Graceful Quit fires immediately; the disruptive pair (Force Quit /
    // Restart) route through a `.confirmationDialog` since they kill / cycle the user's
    // live Claude.

    /// Binding the `.confirmationDialog` reads: presented iff a pending action exists.
    /// Setting it false (Cancel / dismiss) clears the pending action.
    private var pendingDialogBinding: Binding<Bool> {
        Binding(
            get: { pendingCardAction != nil },
            set: { if !$0 { pendingCardAction = nil } }
        )
    }

    /// Route a card's overflow action. Quit (graceful) fires straight away; Force Quit
    /// and Restart stash a `PendingCardAction` so the confirmationDialog gates them.
    @MainActor private func handleCardAction(_ action: CardAction, _ slug: String) {
        let stat = store.profiles.first { $0.effSlug == slug }
        let isDefault = stat?.isDefault ?? (slug == "default")
        let name = stat?.displayName ?? slug
        switch action {
        case .quit:
            // Graceful — no confirmation needed.
            let verbs = quitVerbs(slug: slug, isDefault: isDefault)
            Task { await store.perform(verbs) }
        case .signIn:
            signIn(slug, name: name)
        case .force, .restart:
            pendingCardAction = PendingCardAction(
                action: action, slug: slug, name: name, isDefault: isDefault
            )
        }
    }

    /// Fire a confirmed (Force Quit / Restart) action, then clear the pending state.
    @MainActor private func runCardAction(_ pending: PendingCardAction) {
        let verbs: [String]
        switch pending.action {
        case .force: verbs = forceVerbs(slug: pending.slug, isDefault: pending.isDefault)
        case .restart: verbs = restartVerbs(slug: pending.slug, isDefault: pending.isDefault)
        case .quit, .signIn: verbs = quitVerbs(slug: pending.slug, isDefault: pending.isDefault)
        }
        Task { await store.perform(verbs) }
        pendingCardAction = nil
    }

    // Engine verb mapping — the default instance is signal-only (`quitdefault` /
    // `forcedefault`), while `restart` accepts the literal `default` slug. Regular
    // profiles take their own slug. (Verbs confirmed in src/engine.sh dispatch.)
    private func quitVerbs(slug: String, isDefault: Bool) -> [String] {
        isDefault ? ["quitdefault"] : ["quit", slug]
    }
    private func forceVerbs(slug: String, isDefault: Bool) -> [String] {
        isDefault ? ["forcedefault"] : ["force", slug]
    }
    private func restartVerbs(slug: String, isDefault: Bool) -> [String] {
        isDefault ? ["restart", "default"] : ["restart", slug]
    }

    /// Resolve an instance's main PID and raise its windows in-process (shared by the
    /// menu-bar switcher). Stopped instances resolve to nil → no-op.
    @MainActor private func focusInstance(_ slug: String) {
        Task {
            if let pid = await store.mainPid(slug) {
                Focus.show(pid: pid)
            }
        }
    }

    // MARK: Sign in

    /// Sign in with `slug`'s account. With the router on, nothing is closed: the
    /// target is recorded, started if needed, and brought forward — the router sends
    /// the browser callback to it. With the router off, fall back to closing the other
    /// running Claudes (after a confirmation) so the callback has one home.
    @MainActor private func signIn(_ slug: String, name: String) {
        if routingEnabled {
            Task {
                if await store.routeSignIn(slug), let pid = await store.mainPid(slug) {
                    Focus.show(pid: pid)
                }
            }
            return
        }
        let others = store.profiles.filter { $0.running && $0.effSlug != slug }
        guard !others.isEmpty else {
            // Nothing else running: the callback is unambiguous already.
            Task {
                await store.beginSignIn(slug)
                if let pid = await store.mainPid(slug) { Focus.show(pid: pid) }
            }
            return
        }
        let alert = NSAlert()
        alert.messageText = L10n.format("Sign in to %@?", name)
        alert.informativeText = others.count == 1
            ? L10n.text("macOS sends the browser login to only one running Claude, so one other instance closes first. Restore reopens it, still signed in. (Turn on sign-in routing in Settings to skip this.)")
            : L10n.format("macOS sends the browser login to only one running Claude, so %lld other instances close first. Restore reopens them, still signed in. (Turn on sign-in routing in Settings to skip this.)", others.count)
        alert.addButton(withTitle: L10n.text("Close Others and Sign in"))
        alert.addButton(withTitle: L10n.text("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task {
            await store.beginSignIn(slug)
            if let pid = await store.mainPid(slug) { Focus.show(pid: pid) }
        }
    }

    // MARK: Stack (side-by-side windows)

    enum ArrangeMode { case desktop, codex, terminals, both }

    /// Tile the running Claude windows, Codex windows and/or Claude Code terminals
    /// side by side on the screen the dashboard is on.
    @MainActor private func arrange(_ mode: ArrangeMode) {
        Task {
            var targets: [ArrangeTarget] = []
            let live = sortProfiles(store.profiles)
            if mode == .desktop || mode == .both {
                for stat in live where stat.running {
                    if let pid = await store.mainPid(stat.effSlug) {
                        targets.append(.desktop(slug: stat.effSlug, pid: pid))
                    }
                }
            }
            if mode == .codex || mode == .both {
                for codex in codexAccounts.windowTargets {
                    targets.append(.desktop(slug: codex.name, pid: codex.pid))
                }
            }
            if mode == .terminals || mode == .both {
                for stat in live where stat.remote {
                    let tty = await store.remoteTty(stat.effSlug)
                    // "Everything" only arranges terminal windows that are already
                    // open; opening a new Terminal for a background Remote session
                    // is left to the explicit "Terminals" choice.
                    if tty == nil && mode == .both { continue }
                    targets.append(.terminal(slug: stat.effSlug, tty: tty))
                }
            }
            guard !targets.isEmpty else {
                notice(L10n.text("Nothing to stack"), L10n.text("Open at least one Claude or Codex, or start a Remote terminal session, first."))
                return
            }
            let needsAX = targets.contains { if case .desktop = $0 { return true } else { return false } }
            stackLog.notice("stack: mode=\(String(describing: mode), privacy: .public) targets=\(targets.count) needsAX=\(needsAX) trusted=\(Arrange.isTrusted)")
            if needsAX && !Arrange.isTrusted {
                // First time: only macOS's own prompt (it also adds the app to the
                // Accessibility list). Later attempts: our note, with a button that
                // opens that settings page — never both dialogs on top of each other.
                if !askedForAccessibility {
                    askedForAccessibility = true
                    Arrange.requestTrust()
                } else {
                    accessibilityNotice()
                }
                return
            }
            let screen = NSApp.keyWindow?.screen ?? NSScreen.main
            guard let bounds = screen?.visibleFrame else { return }
            let result = Arrange.stack(targets, in: bounds)
            stackLog.notice("stack: placed=\(result.placed) skipped=\(result.skipped.joined(separator: " | "), privacy: .public)")
            if !result.skipped.isEmpty {
                notice(L10n.text("Some windows weren't moved"), result.skipped.joined(separator: "\n"))
            }
        }
    }

    // MARK: Rename

    /// Ask for a new name (native dialog, current name prefilled) and apply it.
    @MainActor private func renameAccount(_ t: RenameTarget) {
        let a = NSAlert()
        a.messageText = L10n.text("Rename account")
        a.informativeText = L10n.format("New name for “%@”:", t.name)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = t.name
        a.accessoryView = field
        a.addButton(withTitle: L10n.text("Rename"))
        a.addButton(withTitle: L10n.text("Cancel"))
        a.window.initialFirstResponder = field
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != t.name else { return }
        switch t.product {
        case .codex:
            if let error = codexAccounts.rename(tileID: t.id, to: name) {
                notice(L10n.text("Couldn't rename the account"), error)
            }
        case .claude:
            // Engine: new display name + wrapper file name; slug, data and login unchanged.
            Task {
                if !(await store.perform(["rename", t.id, name])) {
                    let taken = (store.lastError ?? "").contains("already exists")
                    notice(L10n.text("Couldn't rename the account"),
                           taken ? L10n.text("Another profile already uses that name.") : (store.lastError ?? ""))
                }
            }
        }
    }

    /// Diagnostics for Stack (Console: subsystem local.claude-profiles.manager).
    private var stackLog: Logger { Logger(subsystem: "local.claude-profiles.manager", category: "stack") }

    /// Whether macOS's Accessibility prompt was already shown this launch.
    @State private var askedForAccessibility = false

    /// "Allow Accessibility" note with a button straight to the settings page.
    @MainActor private func accessibilityNotice() {
        let a = NSAlert()
        a.messageText = L10n.text("Allow Accessibility to stack windows")
        a.informativeText = L10n.text("Claude & Codex Multi-Account needs Accessibility access to move windows. Turn it on in System Settings, Privacy & Security, Accessibility, then choose Stack again.")
        a.addButton(withTitle: L10n.text("Open System Settings"))
        a.addButton(withTitle: L10n.text("Cancel"))
        if a.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @MainActor private func notice(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.addButton(withTitle: L10n.text("OK"))
        a.runModal()
    }

    // MARK: Sheet routing
    //
    // The scene owns every engine call; the sheet views are pure (fixtures +
    // closures). Settings/Remote load their data BEFORE presenting so the sheet
    // opens already populated.

    @MainActor @ViewBuilder private func sheetContent(for sheet: DashboardSheet) -> some View {
        switch sheet {
        case .newProfile:
            NewProfileSheet(
                onCreate: { name, shared in
                    activeSheet = nil
                    Task {
                        if let slug = await store.engineCreate(name), !shared {
                            claudeCode.setShared(false, slug: slug)
                        }
                    }
                },
                onCancel: { activeSheet = nil }
            )
        case .newCodexAccount:
            NewCodexAccountSheet(
                onCreate: { name, shared in
                    if codexAccounts.add(name, shared: shared) {
                        activeSheet = nil
                        return nil
                    }
                    let message = codexAccounts.errorMessage
                    codexAccounts.errorMessage = nil
                    return message ?? L10n.text("Enter a unique account name.")
                },
                onCancel: { activeSheet = nil }
            )
        case .settings:
            SettingsSheet(
                config: store.config,
                routing: routingEnabled,
                onRoutingChange: { on in
                    if on { URLRouter.enable() } else { URLRouter.disable() }
                    routingEnabled = URLRouter.isEnabled()
                },
                sharedMemory: sharedMemory,
                onSharedMemoryChange: { on in
                    sharedMemory = on
                    let failed = SharedMemoryManager.sync(store.profiles, enabled: on)
                    if !failed.isEmpty {
                        notice(L10n.text("Some profiles weren't updated"),
                               L10n.format("Their Claude settings file couldn't be read, so it was left unchanged: %@", failed.joined(separator: ", ")))
                    }
                },
                onOpenMemoryFolder: { SharedMemoryManager.openFolder() },
                onChange: { key, value in Task { await store.setConfig(key, value) } },
                onClose: { activeSheet = nil }
            )
        case .cleanup:
            CleanupSheet(
                onAction: { action in
                    let verb: String
                    switch action {
                    case .quitAll: verb = "quitall"
                    case .cleanAll: verb = "cleanall"
                    case .emergencyStop: verb = "killswitch"
                    }
                    Task { await store.perform([verb]) }
                },
                onClose: { activeSheet = nil }
            )
        case .remote(let slug):
            if let loaded = loadedRemote {
                RemoteSheet(
                    name: loaded.name,
                    info: loaded.info,
                    onCopy: { text in Task { await store.copy(text) } },
                    onStop: { Task { await store.remoteStop(slug); activeSheet = nil } },
                    onClose: { activeSheet = nil }
                )
            } else {
                EmptyView()
            }
        }
    }

    /// Claude Code actions handed to every Claude card / row / detail page.
    private var claudeCodeActions: ClaudeCodeActions {
        let launcher = claudeCode
        let profiles = store.profiles
        func name(_ slug: String) -> String { profiles.first { $0.effSlug == slug }?.displayName ?? slug }
        return ClaudeCodeActions(
            projects: launcher.projects,
            open: { slug, path in
                Task { await launcher.open(slug: slug, name: name(slug),
                                           folder: path.map { URL(fileURLWithPath: $0, isDirectory: true) }) }
            },
            chooseFolder: { slug in Task { await launcher.chooseFolder(slug: slug, name: name(slug)) } },
            projectsFor: { launcher.projects(for: $0) },
            isShared: { launcher.isShared($0) },
            setShared: { slug, shared in launcher.setShared(shared, slug: slug) },
            copyCommand: { launcher.copyCommand(slug: $0) })
    }

    @MainActor private func showCodexAccounts() {
        codexAccounts.errorMessage = nil
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "codex-accounts")
    }

    @MainActor private func openCodex(_ account: CodexAccount?) {
        Task {
            await codexAccounts.open(account)
            if codexAccounts.errorMessage != nil {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "codex-accounts")
            }
        }
    }

    @MainActor private func presentSettings() {
        Task {
            await store.loadConfig()
            activeSheet = .settings
        }
    }

    @MainActor private func presentRemote(_ slug: String) {
        // Load the connect info (starts/reuses the screen session) BEFORE presenting
        // so the sheet opens already populated. The display name comes from the
        // matching profile (the engine's RemoteInfo carries only the slug).
        let name = store.profiles.first { $0.effSlug == slug }?.displayName ?? slug
        Task {
            let info = await store.remoteInfo(for: slug)
            loadedRemote = (name, info)
            activeSheet = .remote(slug)
        }
    }
}

/// A card overflow action (Force Quit / Restart) awaiting confirmation. Carries the
/// resolved display name + the default-vs-regular flag so the dialog copy and the
/// engine verb mapping both read off one value. (Graceful Quit never becomes a
/// pending action — it fires without a dialog.)
struct PendingCardAction: Identifiable {
    let action: CardAction
    let slug: String
    let name: String
    let isDefault: Bool
    var id: String { "\(slug)-\(verbKey)" }

    private var verbKey: String {
        switch action {
        case .quit: return "quit"
        case .force: return "force"
        case .restart: return "restart"
        case .signIn: return "signin"
        }
    }

    var title: String {
        switch action {
        case .force: return L10n.format("Force-quit %@?", name)
        case .restart: return L10n.format("Restart %@?", name)
        case .quit: return L10n.format("Quit %@?", name)
        case .signIn: return L10n.format("Sign in to %@?", name)
        }
    }

    var message: String {
        switch action {
        case .force: return L10n.text("Unsaved work in that Claude may be lost.")
        case .restart: return L10n.text("Its windows and terminals close and reopen; login and chats are kept.")
        case .quit, .signIn: return ""
        }
    }

    var confirmLabel: String {
        switch action {
        case .force: return L10n.text("Force Quit")
        case .restart: return L10n.text("Restart")
        case .quit: return L10n.text("Quit")
        case .signIn: return L10n.text("Sign in")
        }
    }

    var confirmRole: ButtonRole? {
        action == .force ? .destructive : nil
    }
}

/// Which modal the dashboard scene is presenting. `Identifiable` so it drives
/// `.sheet(item:)` directly.
enum DashboardSheet: Identifiable {
    case newProfile
    case newCodexAccount
    case settings
    case cleanup
    case remote(String)   // the slug whose Remote sheet is open

    var id: String {
        switch self {
        case .newProfile: return "newProfile"
        case .newCodexAccount: return "newCodexAccount"
        case .settings: return "settings"
        case .cleanup: return "cleanup"
        case .remote(let slug): return "remote-\(slug)"
        }
    }
}
