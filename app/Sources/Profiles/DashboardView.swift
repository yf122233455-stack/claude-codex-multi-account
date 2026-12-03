import SwiftUI
import ProfilesCore
import ProfilesUI

/// The live detail column. Keeps a rolling ~60-point CPU/Mem/ptmx history per slug
/// (≈2 min at the 2s tick — long enough that the detail-page hero trends read
/// clearly; the card sparklines lengthen too, which is fine) and a per-slug
/// `PtmxHysteresis` (persisted across ticks in `@State` dictionaries keyed by slug),
/// feeds the latest sample each tick, and builds the deterministic `DashboardContent`.
/// The store re-renders this every 2s.
///
/// Master-detail (replacing the old `.inspector` 3rd column): the content lives in
/// a `NavigationStack(path:)` whose root is the card grid / list and whose
/// `String`-keyed destination is the maximized `ProfileDetailView`. A card's
/// "Details ›" or a list-row tap pushes the slug; the system back button pops to
/// the overview. `navPath` and `selection` are kept in sync so the list highlight
/// and the pushed page always agree (and back-to-overview clears the selection).
@MainActor
struct DashboardView: View {
    let store: StatsStore
    /// The sidebar page (Overview / Claude / Codex).
    @Binding var page: DashboardPage
    var onCleanup: () -> Void = {}
    var onSettings: () -> Void = {}
    /// The Codex (ChatGPT desktop) account switcher, shown as its own section.
    let codexAccounts: CodexAccounts
    @Binding var selection: String?
    /// The detail column's navigation stack. Empty = overview (grid/list); a single
    /// pushed slug = that profile's maximized detail page.
    @Binding var navPath: [String]
    /// Grid (cards) vs List (dense table); driven by the toolbar segmented control.
    @Binding var viewMode: ProfileViewMode
    /// Called when a card's Remote button is tapped (scene presents the Remote sheet).
    var onRemote: (String) -> Void = { _ in }
    /// Open the New Profile sheet (the empty-state CTA routes here, same as the toolbar).
    var onNewProfile: () -> Void = {}
    /// Open the New Codex account sheet.
    var onNewCodexAccount: () -> Void = {}
    /// A card's overflow menu (Restart / Quit / Force Quit), keyed by slug. The scene
    /// owns the verb mapping + the confirmationDialog for the disruptive ones, so this
    /// view stays pure of engine calls (matching Remote).
    var onCardAction: (CardAction, String) -> Void = { _, _ in }


    @State private var cpuHistory: [String: [Double]] = [:]
    @State private var memHistory: [String: [Double]] = [:]
    @State private var ptmxHistory: [String: [Double]] = [:]
    @State private var hysteresis: [String: PtmxHysteresis] = [:]
    @State private var states: [String: AlertState] = [:]

    // ~2 min of history at the 2s tick — long enough that the detail-page hero
    // trends read clearly (also lengthens the card sparklines, intentionally).
    private static let historyLen = 60

    /// A Claude profile (not the protected default) is actively leaking handles.
    private var claudeAlert: Bool {
        store.profiles.contains { !$0.isDefault && states[$0.effSlug] == .leaking }
    }

    var body: some View {
        NavigationSplitView {
            SidebarView(page: $page,
                        claudeRunning: store.profiles.filter(\.running).count,
                        codexRunning: codexAccounts.stats.filter(\.running).count,
                        claudeAlert: claudeAlert,
                        onCleanup: onCleanup, onSettings: onSettings,
                        onReselect: { popToRoot() })
                .frame(minWidth: 200)
                .navigationSplitViewColumnWidth(min: 200, ideal: 216, max: 260)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            NavigationStack(path: $navPath) {
                VStack(spacing: 0) {
                    signInBanner
                    detailContent
                }
                .background(AmbientBackground())
                // Push/pop fade the page as ONE layer (not card by card).
                .compositingGroup()
                .navigationDestination(for: String.self) { slug in
                    if slug.hasPrefix(Self.codexPrefix) {
                        codexDetail(for: String(slug.dropFirst(Self.codexPrefix.count)))
                    } else {
                        profileDetail(for: slug)
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        // Switching pages returns to that page's overview (pops any detail).
        .onChange(of: page) { _, _ in
            // Leave a detail page instantly: the page crossfade does the visual work.
            // Animating the pop too ran two transitions at once, and the system pop
            // fades each card separately, so the overview showed through mid-way.
            popToRoot()
        }
        // (No inactive-window dim: `.opacity` on the stack is applied per layer, so a
        // pushed detail page turned see-through and the overview bled through it.)
        .onChange(of: store.profiles) { _, fresh in
            ingest(fresh)
            // Same 2s cadence for the Codex desktop's tree metrics.
            Task { await codexAccounts.sample() }
        }
        .onAppear { ingest(store.profiles) }
        // A list-row selection drives the push; clearing it pops to the overview.
        // Guarded so it doesn't fight the back button (which already mutates
        // navPath → selection).
        .onChange(of: selection) { _, slug in
            let desired = slug.map { [$0] } ?? []
            if navPath != desired { navPath = desired }
        }
        // The system back button pops navPath; mirror that back into selection so the
        // list highlight clears (and a re-selection re-pushes cleanly).
        .onChange(of: navPath) { _, path in
            let top = path.last
            if selection != top { selection = top }
        }
        // Load the pushed instance's terminals whenever the open profile changes.
        .task(id: navPath.last) {
            if let slug = navPath.last,
               store.profiles.contains(where: { $0.effSlug == slug }) {
                await store.loadTerminals(for: slug)
            }
        }
    }

    /// Shown above the overview while a sign-in has closed other instances.
    @ViewBuilder private var signInBanner: some View {
        if let mode = store.signInMode {
            let name = mode.target.flatMap { t in
                store.profiles.first { $0.effSlug == t }?.displayName
            }
            SignInBanner(
                targetName: name,
                closedCount: mode.closed.count,
                onRestore: { Task { await store.restoreSignIn() } },
                onDismiss: { Task { await store.dismissSignIn() } }
            )
            .padding(.horizontal, Theme.Space.xl)
            .padding(.top, Theme.Space.lg)
        }
    }

    /// Back to the current page's root, without the system pop animation.
    private func popToRoot() {
        if !navPath.isEmpty {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { navPath = [] }
        }
        selection = nil
    }

    /// Open a profile's maximized detail page (card "Details ›" or a list row tap).
    private func open(_ slug: String) {
        if navPath.last != slug { navPath = [slug] }
    }

    /// State gating, then Grid vs List. The decision lives in `dashboardMode` (pure +
    /// unit-tested in ProfilesCore) so the empty-state gate can't regress to dead
    /// code: the engine always emits the default instance, so the onboarding state
    /// must key off "only the default exists", not "no profiles". This is the
    /// `NavigationStack` ROOT — the grid/list overview. The toolbar Grid/List toggle
    /// applies here; opening a profile pushes `ProfileDetailView` on top.
    @ViewBuilder private var detailContent: some View {
        switch dashboardMode(profiles: store.profiles, hasLoadedOnce: store.hasLoadedOnce) {
        case .loading:
            LoadingSkeletonView()
        case .content, .empty:
            liveContent
        }
    }

    @ViewBuilder private var liveContent: some View {
        switch page == .overview ? .grid : viewMode {
        case .grid:
            DashboardContent(profiles: store.profiles, cards: cards, selection: selection,
                             onDetails: { open($0) },
                             onRemote: onRemote,
                             onShowWindow: showWindow,
                             onOpen: openInstance,
                             onCardAction: onCardAction,
                             onNewProfile: onNewProfile,
                             codex: codexAccounts.sectionModel,
                             codexActions: codexActions,
                             page: page)
                .onAppear { codexAccounts.refreshProjects() }
        case .list:
            // A row selection pushes that profile's detail page (matching the grid's
            // Details tap). `selection` → `navPath` is wired in `body`'s onChange.
            VStack(spacing: 0) {
                ProfileListView(profiles: page == .claude ? store.profiles : [], selection: $selection,
                                codex: page == .codex ? codexAccounts.stats : [],
                                onCodexOpen: { id in Task { await codexAccounts.open(tileID: id) } },
                                onShowWindow: showWindow,
                                onOpen: openInstance,
                                onCardAction: onCardAction)
            }
            .background(AmbientBackground())
        }
    }

    // MARK: Codex section

    static let codexPrefix = "codex:"

    private var codexSection: some View {
        CodexSection(model: codexAccounts.sectionModel, actions: codexActions)
            .onAppear { codexAccounts.refreshProjects() }
    }

    @ViewBuilder private func codexDetail(for id: String) -> some View {
        let model = codexAccounts.sectionModel
        if let stat = model.stats.first(where: { $0.id == id }) {
            CodexDetailView(stat: stat, cpu: model.cpu[id] ?? [], mem: model.mem[id] ?? [],
                            otherRunning: model.wouldSwitch(stat),
                            switching: model.switching, projects: model.projects,
                            actions: codexActions)
                .onAppear { codexAccounts.refreshProjects() }
        } else {
            Text(L10n.text("Select a profile"))
                .foregroundStyle(Theme.text3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AmbientBackground())
        }
    }

    private var codexActions: CodexSectionActions {
        let accounts = codexAccounts
        return CodexSectionActions(
            open: { id in Task { await accounts.open(tileID: id) } },
            details: { id in open(Self.codexPrefix + id) },
            add: onNewCodexAccount,
            openProject: { path in
                Task { await accounts.openProjectFolder(URL(fileURLWithPath: path, isDirectory: true)) }
            },
            chooseFolder: { Task { await accounts.chooseProjectFolder() } },
            projectsFor: { id in accounts.projects(for: id) },
            openProjectIn: { id, path in
                Task { await accounts.openProjectFolder(URL(fileURLWithPath: path, isDirectory: true), tileID: id) }
            },
            chooseFolderIn: { id in Task { await accounts.chooseProjectFolder(tileID: id) } },
            setShared: { id, shared in accounts.setShared(shared, tileID: id) },
            remove: { id in
                // Back to the Codex page once the account is gone.
                if accounts.remove(tileID: id) { navPath = [] }
            },
            dismissError: { accounts.errorMessage = nil },
            terminal: { id, path in
                Task { await accounts.openTerminal(tileID: id, folder: path.map { URL(fileURLWithPath: $0, isDirectory: true) }) }
            },
            terminalChooseFolder: { id in Task { await accounts.chooseTerminalFolder(tileID: id) } },
            copyCommand: { id in accounts.copyCLICommand(tileID: id) }
        )
    }

    /// Build the maximized detail page for a pushed slug. Resolves the live stat; a
    /// vanished slug (deleted while open) falls back to a quiet placeholder so the
    /// pushed view never crashes on a missing profile.
    @ViewBuilder private func profileDetail(for slug: String) -> some View {
        if let stat = store.profiles.first(where: { $0.effSlug == slug }) {
            ProfileDetailView(
                stat: stat,
                cpu: cpuHistory[stat.effSlug] ?? [stat.cpu],
                mem: memHistory[stat.effSlug] ?? [stat.mem],
                ptmx: ptmxHistory[stat.effSlug] ?? [Double(stat.ptmx)],
                state: states[stat.effSlug] ?? .calm,
                terminals: store.terminals,
                onShowWindow: showWindow,
                onRemote: onRemote,
                onOpen: openInstance,
                // The detail-page overflow (Quit / Force Quit) reuses the SAME scene
                // handler the cards do — confirmation + default-verb mapping included.
                onCardAction: { onCardAction($0, stat.effSlug) },
                onAction: { handle($0, for: stat) }
            )
        } else {
            VStack {
                Spacer()
                Text(L10n.text("Select a profile"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text3)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AmbientBackground())
        }
    }

    // MARK: Show Window (in-process focus)

    /// Resolve the instance's main PID, then raise its windows in-process. This is
    /// the IN-PROCESS path (NSRunningApplication + a System Events fallback) — it does
    /// NOT shell `engine focus`. Targets the PID, never the shared bundle id. A
    /// stopped instance resolves to nil → no-op (its card shows Open, not Show Window).
    private func showWindow(_ slug: String) {
        Task {
            if let pid = await store.mainPid(slug) {
                Focus.show(pid: pid)
            }
        }
    }

    // MARK: Open (relaunch)

    /// Relaunch a stopped instance. A real profile uses `engine open <slug>`; the
    /// DEFAULT instance has its own verb — `engine open default` is wrong (there's no
    /// `default` wrapper), so it routes through `opendefault`, which relaunches the
    /// real Claude.app with its default data dir. This is the only Open mapping that
    /// honors the restricted default contract.
    private func openInstance(_ slug: String) {
        Task {
            await store.perform(slug == "default" ? ["opendefault"] : ["open", slug])
        }
    }

    // MARK: Drill-down actions

    /// Map an inspector action to the engine, then refresh stats + terminals. The
    /// view stays pure; the scene owns every engine call (CLAUDE.md non-negotiables).
    private func handle(_ action: InspectorAction, for stat: ProfileStat) {
        let slug = stat.effSlug
        Task {
            switch action {
            case .closeTerminal(let dev):
                await store.perform(["closeterm", slug, dev])
            case .throttle:
                await store.perform(["throttle", slug])
            case .restart:
                await store.perform(["restart", slug])
            case .clean(let tier):
                await store.perform(["clean", slug, tier])
            case .setBadge(let index):
                await store.perform(["setbadge", slug, String(index)])
            case .remove:
                // Both `remove` and `purge` must succeed before we pop: a failed
                // `purge` may have orphaned the (precious) data dir, so keep the
                // detail page open and let `store.lastError` surface it. Return early —
                // never `loadTerminals` against the just-deleted slug; popping the
                // stack (on success) re-routes back to the grid.
                if await store.removeProfile(slug) {
                    navPath = []
                    selection = nil
                }
                return
            }
            // Keep the open terminals table fresh after an action.
            await store.loadTerminals(for: slug)
        }
    }

    // MARK: Card models

    private var cards: [CardModel] {
        store.profiles.map { stat in
            CardModel(
                stat: stat,
                cpu: cpuHistory[stat.effSlug] ?? [stat.cpu],
                mem: memHistory[stat.effSlug] ?? [stat.mem],
                state: states[stat.effSlug] ?? .calm
            )
        }
    }

    private func ingest(_ fresh: [ProfileStat]) {
        for stat in fresh {
            let key = stat.effSlug
            // rolling CPU/Mem
            var c = cpuHistory[key] ?? []
            c.append(stat.cpu)
            if c.count > Self.historyLen { c.removeFirst(c.count - Self.historyLen) }
            cpuHistory[key] = c

            var m = memHistory[key] ?? []
            m.append(stat.mem)
            if m.count > Self.historyLen { m.removeFirst(m.count - Self.historyLen) }
            memHistory[key] = m

            // rolling leaked-handle (ptmx) series — feeds the detail handle trend.
            var p = ptmxHistory[key] ?? []
            p.append(Double(stat.ptmx))
            if p.count > Self.historyLen { p.removeFirst(p.count - Self.historyLen) }
            ptmxHistory[key] = p

            // per-slug active-leak detection. The verdict compares held masters
            // (`ptmx`) against live terminals (`ptys`) + a climbing floor — see
            // PtmxHysteresis. The default instance feeds it too (the engine emits
            // ptmx for it); its UI surfaces the leak informationally, never as a CTA.
            var h = hysteresis[key] ?? PtmxHysteresis()
            states[key] = h.ingest(PtmxSample(used: stat.ptmx, max: stat.ptmxMax, terminals: stat.ptys))
            hysteresis[key] = h
        }

        // Prune per-slug state for profiles that have disappeared (deleted /
        // transient slug) so these dicts can't grow unbounded over the window's
        // lifetime. Render is unaffected (it maps over store.profiles).
        let live = Set(fresh.map(\.effSlug))
        cpuHistory  = cpuHistory.filter  { live.contains($0.key) }
        memHistory  = memHistory.filter  { live.contains($0.key) }
        ptmxHistory = ptmxHistory.filter { live.contains($0.key) }
        hysteresis  = hysteresis.filter  { live.contains($0.key) }
        states      = states.filter      { live.contains($0.key) }
    }
}
