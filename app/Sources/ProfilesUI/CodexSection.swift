import SwiftUI
import ProfilesCore

/// A remembered Codex project folder (path is the id).
public struct CodexProjectItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public init(path: String, name: String) {
        self.id = path
        self.name = name
    }
}

/// Everything the Codex section renders. Pure data, so it snapshots.
public struct CodexSectionModel: Sendable, Equatable {
    public var stats: [CodexStat]
    public var cpu: [String: [Double]]
    public var mem: [String: [Double]]
    public var projects: [CodexProjectItem]
    public var switching: Bool
    public var error: String?
    /// Codex CLI sessions per tile id (shown in their own "Command line" section).
    public var cli: [String: CLISession]

    public init(stats: [CodexStat], cpu: [String: [Double]] = [:], mem: [String: [Double]] = [:],
                projects: [CodexProjectItem] = [], switching: Bool = false, error: String? = nil,
                cli: [String: CLISession] = [:]) {
        self.cli = cli
        self.stats = stats
        self.cpu = cpu
        self.mem = mem
        self.projects = projects
        self.switching = switching
        self.error = error
    }

    public var anyRunning: Bool { stats.contains { $0.running } }
    /// A shared account (or the stock install) is running — the project menu's target.
    public var anySharedRunning: Bool { stats.contains { $0.running && $0.shared } }

    /// Opening `s` would switch out another shared account (only shared ones switch).
    public func wouldSwitch(_ s: CodexStat) -> Bool {
        s.shared && !s.running && stats.contains { $0.shared && $0.running && $0.id != s.id }
    }
    public var runningCount: Int { stats.filter(\.running).count }
}

/// The section's intents. The scene performs them (the views never touch Codex).
public struct CodexSectionActions {
    public var open: (String) -> Void
    public var details: (String) -> Void
    public var add: () -> Void
    public var openProject: (String) -> Void
    public var chooseFolder: () -> Void
    /// Per-account project folders (separate accounts have their own list).
    public var projectsFor: (String) -> [CodexProjectItem]
    /// Open a project folder in one specific running account.
    public var openProjectIn: (String, String) -> Void
    public var chooseFolderIn: (String) -> Void
    /// Change an account between shared and separate storage.
    public var setShared: (String, Bool) -> Void
    /// Remove an account (after the typed-name confirmation).
    public var remove: (String) -> Void
    public var dismissError: () -> Void
    /// Codex CLI in Terminal: (account id, folder path or nil for home).
    public var terminal: (String, String?) -> Void
    /// Codex CLI in Terminal, asking for the folder first.
    public var terminalChooseFolder: (String) -> Void
    /// Copy a pasteable "run codex as this account" command (nil hides the item).
    public var copyCommand: ((String) -> Void)?

    public init(open: @escaping (String) -> Void = { _ in },
                details: @escaping (String) -> Void = { _ in },
                add: @escaping () -> Void = {},
                openProject: @escaping (String) -> Void = { _ in },
                chooseFolder: @escaping () -> Void = {},
                projectsFor: @escaping (String) -> [CodexProjectItem] = { _ in [] },
                openProjectIn: @escaping (String, String) -> Void = { _, _ in },
                chooseFolderIn: @escaping (String) -> Void = { _ in },
                setShared: @escaping (String, Bool) -> Void = { _, _ in },
                remove: @escaping (String) -> Void = { _ in },
                dismissError: @escaping () -> Void = {},
                terminal: @escaping (String, String?) -> Void = { _, _ in },
                terminalChooseFolder: @escaping (String) -> Void = { _ in },
                copyCommand: ((String) -> Void)? = nil) {
        self.open = open
        self.details = details
        self.add = add
        self.openProject = openProject
        self.chooseFolder = chooseFolder
        self.projectsFor = projectsFor
        self.openProjectIn = openProjectIn
        self.chooseFolderIn = chooseFolderIn
        self.setShared = setShared
        self.remove = remove
        self.dismissError = dismissError
        self.terminal = terminal
        self.terminalChooseFolder = terminalChooseFolder
        self.copyCommand = copyCommand
    }

    /// The "Codex CLI" menu for one account (home, remembered projects, choose…).
    @MainActor public func showTerminalMenu(_ id: String, projects: [CodexProjectItem]) {
        var items: [PopupMenuItem] = [.header(L10n.text("Codex CLI in Terminal"))]
        // Near the top, so it's reachable even with a long project list.
        if let copyCommand {
            items += [.action(L10n.text("Copy Terminal Command")) { copyCommand(id) }, .separator]
        }
        items.append(.action(L10n.text("Home Folder")) { terminal(id, nil) })
        items += projects.map { p in .action(p.name) { terminal(id, p.id) } }
        items += [.separator, .action(L10n.text("Choose Folder…")) { terminalChooseFolder(id) }]
        PopupMenu.show(items)
    }

    /// The project menu for one running account (its own list when separate).
    @MainActor public func showProjectMenu(for tileID: String) {
        var items: [PopupMenuItem] = projectsFor(tileID).map { p in .action(p.name) { openProjectIn(tileID, p.id) } }
        if !items.isEmpty { items.append(.separator) }
        items.append(.action(L10n.text("Choose Another Folder…")) { chooseFolderIn(tileID) })
        PopupMenu.show(items)
    }

    /// The project-folder menu (opens the folder in the running Codex desktop).
    @MainActor public func showProjectMenu(_ projects: [CodexProjectItem]) {
        var items: [PopupMenuItem] = projects.map { p in .action(p.name) { openProject(p.id) } }
        if !items.isEmpty { items.append(.separator) }
        items.append(.action(L10n.text("Choose Another Folder…")) { chooseFolder() })
        PopupMenu.show(items)
    }
}

/// One Codex account card — built from the same pieces as the Claude
/// `ProfileCardView` (chrome, identity row, metric wells, fact list, footer), so
/// the two products read as one dashboard.
public struct CodexCardView: View {
    let stat: CodexStat
    let cpu: [Double]
    let mem: [Double]
    /// Whether another account's desktop is running (Open becomes Switch).
    let otherRunning: Bool
    let switching: Bool
    let projects: [CodexProjectItem]
    let actions: CodexSectionActions
    let fillsHeight: Bool

    public init(stat: CodexStat, cpu: [Double] = [], mem: [Double] = [], otherRunning: Bool = false,
                switching: Bool = false, projects: [CodexProjectItem] = [],
                actions: CodexSectionActions = CodexSectionActions(), fillsHeight: Bool = false) {
        self.stat = stat
        self.cpu = cpu
        self.mem = mem
        self.otherRunning = otherRunning
        self.switching = switching
        self.projects = projects
        self.actions = actions
        self.fillsHeight = fillsHeight
    }

    private var loginText: String { stat.isStock ? L10n.text("Default login") : L10n.text("Separate login") }
    /// How this account stores chats and projects.
    private var storageText: String {
        stat.shared ? L10n.text("Shares chats & projects · switches") : L10n.text("Own chats & projects · runs alongside")
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            identityRow
            if stat.running { runningContent } else { stoppedContent }
        }
        .cardChrome(fillsHeight: fillsHeight)
        .accessibilityIdentifier("codex-card-\(stat.id)")
    }

    private var identityRow: some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(stat.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if stat.isStock { TagChip(L10n.text("Default")) }
                    ModeChip(shared: stat.shared)
                }
                HStack(spacing: 6) {
                    StatusDot(running: stat.running, size: 7)
                    if stat.running {
                        (Text(L10n.text("Running")).foregroundColor(Theme.text2)
                         + Text(L10n.format(" · %lld Procs", stat.procs)).foregroundColor(Theme.text2))
                            .font(.system(size: 11.5))
                            .monospacedDigit()
                            .lineLimit(1)
                    } else {
                        Text(L10n.text("Not running"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(Theme.text2)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: Theme.Space.sm)
        }
    }

    private var footer: some View {
        CardFooter {
            primaryButton
            cliButton
            Spacer(minLength: 0)
            ActionCircle(.chevronRight, L10n.text("Details")) { actions.details(stat.id) }
                .accessibilityIdentifier("codex-details-\(stat.id)")
        }
    }

    private var runningContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            HStack(alignment: .top, spacing: Theme.Space.sm) {
                MetricWell(icon: .cpu, label: "CPU", value: formatCPU(stat.cpu),
                           series: cpu.isEmpty ? [stat.cpu] : cpu, tint: Theme.cpuLine)
                MetricWell(icon: .memory, label: L10n.text("Memory"), value: formatMemoryMB(stat.mem),
                           series: mem.isEmpty ? [stat.mem] : mem, tint: Theme.memLine)
            }
            CodexUsageView(usage: stat.usage, compact: true)
            HStack(spacing: 6) {
                Icon(stat.shared ? .handles : .stack, size: 12)
                Text(storageText)
                Text(L10n.format("· opened %lld×", stat.opens))
                    .foregroundStyle(Theme.text3)
                    .monospacedDigit()
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.text2)
            Spacer(minLength: 0)
            footer
        }
    }

    private var stoppedContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            FactList([
                .init(.user, L10n.text("Login"), loginText),
                .init(stat.shared ? .handles : .stack, L10n.text("Chats & projects"),
                      stat.shared ? L10n.text("Shared") : L10n.text("Separate")),
                .init(.play, L10n.text("Opened"), "\(stat.opens)×"),
                .init(.clock, L10n.text("Last opened"), stat.last.isEmpty ? "—" : stat.last),
            ])
            if stat.usage != nil { CodexUsageView(usage: stat.usage, compact: true) }
            Spacer(minLength: 0)
            footer
        }
    }

    /// Show (running) / Switch (another account is running) / Open.
    private var primaryButton: some View {
        ActionCircle(stat.running ? .window : (otherRunning ? .restart : .play),
                     stat.running ? L10n.text("Show Window") : (otherRunning ? L10n.text("Switch") : L10n.text("Open")),
                     kind: .primary) { actions.open(stat.id) }
            .disabled(switching)
            .accessibilityIdentifier("codex-open-\(stat.id)")
    }

    private var cliButton: some View {
        ActionCircle(.terminal, L10n.text("Open the Codex CLI as this account in Terminal")) {
            actions.showTerminalMenu(stat.id, projects: projects)
        }
        .accessibilityIdentifier("codex-cli-\(stat.id)")
    }
}

/// The Codex section of the dashboard: the same product header as Claude's, an
/// optional error banner, and the card grid.
public struct CodexSection: View {
    let model: CodexSectionModel
    let actions: CodexSectionActions
    let columns: [GridItem]

    let showsHeader: Bool

    public init(model: CodexSectionModel, actions: CodexSectionActions = CodexSectionActions(),
                columns: [GridItem] = [GridItem(.adaptive(minimum: 300), spacing: Theme.Space.lg)],
                showsHeader: Bool = true) {
        self.model = model
        self.actions = actions
        self.columns = columns
        self.showsHeader = showsHeader
    }

    private var summary: String {
        L10n.format("%lld accounts · %lld running", model.stats.count, model.runningCount)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            if showsHeader {
            ProductHeader(.codex, summary: summary) {
                if model.switching {
                    Text(L10n.text("Switching Codex account…"))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.text2)
                }
                ActionCircle(.folder, model.anySharedRunning ? L10n.text("Open Project Folder")
                                                       : L10n.text("Open one Codex account before opening a project folder.")) {
                    actions.showProjectMenu(model.projects)
                }
                .disabled(model.switching || !model.anySharedRunning)
                .accessibilityIdentifier("codex-open-project-folder")
                ActionCircle(.add, L10n.text("New Codex account")) { actions.add() }
                    .accessibilityIdentifier("codex-add-account")
            }
            }
            if let error = model.error {
                errorBanner(error)
            }
            let cliStats = model.stats.filter { model.cli[$0.id] != nil }
            if model.anyRunning || !cliStats.isEmpty {
            LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.lg) {
                ForEach(Array(model.stats.filter(\.running).enumerated()), id: \.element.id) { i, s in
                    CodexCardView(stat: s, cpu: model.cpu[s.id] ?? [], mem: model.mem[s.id] ?? [],
                                  otherRunning: model.wouldSwitch(s), switching: model.switching,
                                  projects: model.projects, actions: actions, fillsHeight: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .entrance(1 + i)
                }
                // Codex CLI sessions get their own cards in the same grid.
                ForEach(cliStats) { s in
                    if let session = model.cli[s.id] {
                        CLICardView(name: s.name, tool: "Codex CLI", session: session, quota: s.usage) {
                            ActionCircle(.terminal, L10n.text("Open the Codex CLI as this account in Terminal")) {
                                actions.showTerminalMenu(s.id, projects: model.projects)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .entrance(2)
                    }
                }
            }
            }
            let idle = model.stats.filter { !$0.running }
            if !idle.isEmpty {
                CompactList(idle) { s in
                    CodexCompactRow(stat: s, otherRunning: model.wouldSwitch(s), switching: model.switching,
                                    projects: model.projects, actions: actions)
                }
                .entrance(2)
            }
        }
        .accessibilityIdentifier("codex-section")
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.sm) {
            Icon(.warning, size: 14)
                .foregroundStyle(Theme.amber)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { actions.dismissError() } label: { Icon(.close, size: 15, style: .outline) }
                .buttonStyle(IconButtonStyle())
                .accessibilityIdentifier("codex-error-dismiss")
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.sm)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.amber.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.amber.opacity(0.35), lineWidth: 1))
    }
}

/// "Shared" / "Separate" tag next to a Codex account's name.
public struct ModeChip: View {
    let shared: Bool
    public init(shared: Bool) { self.shared = shared }
    public var body: some View {
        Text(shared ? L10n.text("Shared") : L10n.text("Separate"))
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(shared ? Theme.secondary : Theme.accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill((shared ? Theme.secondary : Theme.accent).opacity(0.13)))
    }
}
