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

    public init(stats: [CodexStat], cpu: [String: [Double]] = [:], mem: [String: [Double]] = [:],
                projects: [CodexProjectItem] = [], switching: Bool = false, error: String? = nil) {
        self.stats = stats
        self.cpu = cpu
        self.mem = mem
        self.projects = projects
        self.switching = switching
        self.error = error
    }

    public var anyRunning: Bool { stats.contains { $0.running } }
    public var runningCount: Int { stats.filter(\.running).count }
}

/// The section's intents. The scene performs them (the views never touch Codex).
public struct CodexSectionActions {
    public var open: (String) -> Void
    public var details: (String) -> Void
    public var add: () -> Void
    public var openProject: (String) -> Void
    public var chooseFolder: () -> Void
    public var dismissError: () -> Void
    /// Codex CLI in Terminal: (account id, folder path or nil for home).
    public var terminal: (String, String?) -> Void
    /// Codex CLI in Terminal, asking for the folder first.
    public var terminalChooseFolder: (String) -> Void

    public init(open: @escaping (String) -> Void = { _ in },
                details: @escaping (String) -> Void = { _ in },
                add: @escaping () -> Void = {},
                openProject: @escaping (String) -> Void = { _ in },
                chooseFolder: @escaping () -> Void = {},
                dismissError: @escaping () -> Void = {},
                terminal: @escaping (String, String?) -> Void = { _, _ in },
                terminalChooseFolder: @escaping (String) -> Void = { _ in }) {
        self.open = open
        self.details = details
        self.add = add
        self.openProject = openProject
        self.chooseFolder = chooseFolder
        self.dismissError = dismissError
        self.terminal = terminal
        self.terminalChooseFolder = terminalChooseFolder
    }

    /// The "Codex CLI" menu for one account (home, remembered projects, choose…).
    @MainActor public func showTerminalMenu(_ id: String, projects: [CodexProjectItem]) {
        var items: [PopupMenuItem] = [.header(L10n.text("Codex CLI in Terminal")),
                                      .action(L10n.text("Home Folder")) { terminal(id, nil) }]
        items += projects.map { p in .action(p.name) { terminal(id, p.id) } }
        items += [.separator, .action(L10n.text("Choose Folder…")) { terminalChooseFolder(id) }]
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
            BadgeDisc(codex: stat, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(stat.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if stat.isStock { TagChip(L10n.text("Default")) }
                }
                HStack(spacing: 6) {
                    StatusDot(running: stat.running, size: 7)
                    if stat.running {
                        (Text(L10n.text("Running")).foregroundColor(Theme.mint)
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
            DetailsLink { actions.details(stat.id) }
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
            HStack(spacing: 6) {
                Icon(.user, size: 12)
                Text(loginText)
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
                .init(.play, L10n.text("Opened"), "\(stat.opens)×"),
                .init(.clock, L10n.text("Last opened"), stat.last.isEmpty ? "—" : stat.last),
            ])
            Spacer(minLength: 0)
            footer
        }
    }

    /// Show (running) / Switch (another account is running) / Open.
    private var primaryButton: some View {
        Button {
            actions.open(stat.id)
        } label: {
            if stat.running {
                IconTitle(L10n.text("Show Window"), .window)
            } else if otherRunning {
                IconTitle(L10n.text("Switch"), .restart)
            } else {
                IconTitle(L10n.text("Open"), .play)
            }
        }
        .buttonStyle(PillButtonStyle(.mint))
        .disabled(switching)
        .help(otherRunning && !stat.running
              ? L10n.text("Switching reopens the desktop app. Your local chats and project folders stay available.") : "")
        .accessibilityIdentifier("codex-open-\(stat.id)")
    }

    private var cliButton: some View {
        Button {
            actions.showTerminalMenu(stat.id, projects: projects)
        } label: {
            IconTitle("CLI", .terminal, chevron: true)
        }
        .buttonStyle(PillButtonStyle(.neutral))
        .help(L10n.text("Open the Codex CLI as this account in Terminal"))
        .accessibilityIdentifier("codex-cli-\(stat.id)")
    }
}

/// The Codex section of the dashboard: the same product header as Claude's, an
/// optional error banner, and the card grid.
public struct CodexSection: View {
    let model: CodexSectionModel
    let actions: CodexSectionActions
    let columns: [GridItem]

    public init(model: CodexSectionModel, actions: CodexSectionActions = CodexSectionActions(),
                columns: [GridItem] = [GridItem(.adaptive(minimum: 300), spacing: Theme.Space.lg)]) {
        self.model = model
        self.actions = actions
        self.columns = columns
    }

    private var summary: String {
        L10n.format("%lld accounts · %lld running", model.stats.count, model.runningCount)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            ProductHeader(.codex, summary: summary) {
                if model.switching {
                    Text(L10n.text("Switching Codex account…"))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.text2)
                }
                Button { actions.showProjectMenu(model.projects) } label: {
                    IconTitle(L10n.text("Open Project Folder"), .terminal, chevron: true)
                }
                .buttonStyle(PillButtonStyle(.neutral, compact: true))
                .disabled(model.switching || !model.anyRunning)
                .help(model.anyRunning ? L10n.text("Open Project Folder")
                                       : L10n.text("Open one Codex account before opening a project folder."))
                .accessibilityIdentifier("codex-open-project-folder")
                Button { actions.add() } label: { IconTitle(L10n.text("New Account"), .add) }
                    .buttonStyle(PillButtonStyle(.neutral, compact: true))
                    .accessibilityIdentifier("codex-add-account")
            }
            if let error = model.error {
                errorBanner(error)
            }
            if model.anyRunning {
            LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.lg) {
                ForEach(model.stats.filter(\.running)) { s in
                    CodexCardView(stat: s, cpu: model.cpu[s.id] ?? [], mem: model.mem[s.id] ?? [],
                                  otherRunning: model.anyRunning && !s.running, switching: model.switching,
                                  projects: model.projects, actions: actions, fillsHeight: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            }
            let idle = model.stats.filter { !$0.running }
            if !idle.isEmpty {
                CompactList(idle) { s in
                    CodexCompactRow(stat: s, otherRunning: model.anyRunning, switching: model.switching,
                                    projects: model.projects, actions: actions)
                }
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
            Button { actions.dismissError() } label: { Icon(.close, size: 14) }
                .buttonStyle(IconButtonStyle())
                .accessibilityIdentifier("codex-error-dismiss")
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.sm)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.amber.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.amber.opacity(0.35), lineWidth: 1))
    }
}
