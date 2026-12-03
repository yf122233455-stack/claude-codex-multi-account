import SwiftUI
import ProfilesCore

/// The Codex account's detail page — the same anatomy as the Claude
/// `ProfileDetailView`: identity header, a one-row action bar, hero trend charts
/// for the running desktop, and a stat strip, so the two products read as one app.
public struct CodexDetailView: View {
    let stat: CodexStat
    let cpu: [Double]
    let mem: [Double]
    let otherRunning: Bool
    let switching: Bool
    let projects: [CodexProjectItem]
    let actions: CodexSectionActions

    @Environment(\.snapshotMode) private var snapshotMode

    public init(stat: CodexStat, cpu: [Double], mem: [Double], otherRunning: Bool,
                switching: Bool = false, projects: [CodexProjectItem] = [],
                actions: CodexSectionActions = CodexSectionActions()) {
        self.stat = stat
        self.cpu = cpu.isEmpty ? [stat.cpu] : cpu
        self.mem = mem.isEmpty ? [stat.mem] : mem
        self.otherRunning = otherRunning
        self.switching = switching
        self.projects = projects
        self.actions = actions
    }

    private var loginText: String { stat.isStock ? L10n.text("Default login") : L10n.text("Separate login") }

    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            header
                .entrance(0, distance: 8)
            actionBar
                .entrance(1, distance: 8)
            if stat.running {
                AdaptiveRow(minItemWidth: 210) {
                    HeroTrend(icon: .cpu, eyebrow: "CPU", value: formatCPU(stat.cpu),
                              sub: L10n.format("peak %@ · last %llds", formatCPU(cpu.max() ?? stat.cpu), max(cpu.count, 1) * 2),
                              subTint: Theme.text3, series: cpu, tint: Theme.cpuLine)
                    HeroTrend(icon: .memory, eyebrow: L10n.text("Memory"), value: formatMemoryMB(stat.mem),
                              sub: memSub, subTint: Theme.text3, series: mem, tint: Theme.memLine)
                }
                .entrance(2)
            } else {
                notRunningNote
            }
            if let c = stat.cli {
                CLIUsageLine("Codex CLI", usage: c)
                    .entrance(3)
            }
            usageCard
                .entrance(3)
            statStrip
                .entrance(3)
            aboutCard
                .entrance(4)
            if !stat.isStock {
                // Same typed-name confirmation as Claude profiles (Tab fills it in).
                RemoveProfile(name: stat.name) { actions.remove(stat.id) }
                    .disabled(stat.running)
                    .help(stat.running ? L10n.text("Quit this Codex account before removing it.") : "")
                    .entrance(5)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.xxl)
        .frame(maxWidth: 900, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    public var body: some View {
        Group {
            if snapshotMode { content } else { ScrollView { content } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AmbientBackground())
        // Push/pop fade the page as one layer, so cards never turn see-through.
        .compositingGroup()
        .navigationTitle(stat.name)
        .accessibilityIdentifier("codex-detail-\(stat.id)")
    }

    private var memSub: String {
        guard let first = mem.first, let last = mem.last, mem.count >= 2 else { return formatMemoryMB(stat.mem) }
        let delta = last - first
        if abs(delta) < 1 { return L10n.format("flat over %llds", mem.count * 2) }
        return L10n.format("%@%@ over %llds", delta > 0 ? "+" : "−", formatMemoryMB(abs(delta)), mem.count * 2)
    }

    // MARK: Usage limits

    private var usageCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            HStack(spacing: 6) {
                Text(L10n.text("Usage limits")).eyebrow()
                Spacer(minLength: 4)
                if let u = stat.usage {
                    Text([u.plan.map { $0.capitalized }, L10n.format("as of %@", Self.observed(u.observedAt))]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text3)
                }
            }
            CodexUsageView(usage: stat.usage)
        }
        .cardChrome()
    }

    private static func observed(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "M/d HH:mm"
        return f.string(from: d)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.lg) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                HStack(spacing: Theme.Space.sm) {
                    Text(stat.name)
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if !stat.isStock {
                        RenameButton(RenameTarget(product: .codex, id: stat.id, name: stat.name))
                    }
                    HStack(spacing: 4) {
                        ProductIcon(.codex, size: 14)
                        Text("Codex")
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.text2)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Theme.surface3))
                }
                HStack(spacing: Theme.Space.xs) {
                    StatusDot(running: stat.running, size: 8)
                    Text(stat.running ? L10n.format("Running · %lld Procs", stat.procs) : L10n.text("Not running"))
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(stat.running ? Theme.text2 : Theme.text3)
                }
            }
            Spacer(minLength: Theme.Space.lg)
        }
    }

    // MARK: Action bar

    private var actionBar: some View {
        HStack(spacing: Theme.Space.sm) {
            ActionCircle(stat.running ? .window : (otherRunning ? .restart : .play),
                         stat.running ? L10n.text("Show Window") : (otherRunning ? L10n.text("Switch") : L10n.text("Open")),
                         kind: .primary) { actions.open(stat.id) }
                .disabled(switching)
                .accessibilityIdentifier("codex-detail-open-\(stat.id)")
            ActionCircle(.terminal, L10n.text("Open the Codex CLI as this account in Terminal")) {
                actions.showTerminalMenu(stat.id, projects: projects)
            }
            .accessibilityIdentifier("codex-detail-cli-\(stat.id)")
            if stat.running {
                ActionCircle(.folder, L10n.text("Open Project Folder")) { actions.showProjectMenu(for: stat.id) }
                    .accessibilityIdentifier("codex-detail-project-\(stat.id)")
            }
            Spacer(minLength: 0)
        }
    }

    private var notRunningNote: some View {
        HStack(spacing: Theme.Space.sm) {
            Icon(.info, size: 14)
                .foregroundStyle(Theme.text2)
            Text(otherRunning
                 ? L10n.text("Another Codex account is open. Switch to see this account's live CPU and memory.")
                 : L10n.text("Open this account to see its live CPU and memory."))
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .groupedSurface()
    }

    // MARK: Stat strip

    private var statStrip: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: Theme.Space.md)],
                  alignment: .leading, spacing: Theme.Space.md) {
            cell(.activity, L10n.text("Procs"), stat.running ? "\(stat.procs)" : "—")
            cell(.user, L10n.text("Login"), loginText)
            cell(stat.shared ? .handles : .stack, L10n.text("Chats & projects"),
                 stat.shared ? L10n.text("Shared") : L10n.text("Separate"))
            cell(.play, L10n.text("Opened"), "\(stat.opens)×")
            cell(.clock, L10n.text("Last opened"), stat.last.isEmpty ? "—" : stat.last)
        }
        .padding(.vertical, Theme.Space.md)
        .padding(.horizontal, Theme.Space.lg)
        .frame(maxWidth: .infinity)
        .groupedSurface()
    }

    private func cell(_ icon: RIcon, _ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(spacing: 4) {
                Icon(icon, size: 12)
                Text(label).lineLimit(1)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.text2)
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: About

    private var aboutText: String {
        if stat.isStock {
            return L10n.text("This is your normal Codex installation and its usual login. Shared accounts use its chats and projects. The CLI button runs codex with the same login.")
        }
        return stat.shared
            ? L10n.text("Shared: this account signs in separately but uses the same chats, project folders, AGENTS.md and skills as your normal Codex. Only one shared account runs at a time — opening another switches. The CLI button uses this same login.")
            : L10n.text("Separate: this account has its own login, chats, project folders, AGENTS.md and skills, and can run at the same time as your other Codex accounts. The CLI button uses this same login.")
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            SectionHeader(L10n.text("How this account works"), icon: .info)
            Text(aboutText)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
            if !stat.isStock {
                HStack(spacing: Theme.Space.sm) {
                    ModeChip(shared: stat.shared)
                    Spacer(minLength: 0)
                    Button(stat.shared ? L10n.text("Make Separate") : L10n.text("Make Shared")) {
                        actions.setShared(stat.id, !stat.shared)
                    }
                    .buttonStyle(PillButtonStyle(.neutral, compact: true))
                    .disabled(stat.running || switching)
                    .help(stat.running ? L10n.text("Quit this Codex account before changing how it stores chats.") : "")
                    .accessibilityIdentifier("codex-detail-mode-\(stat.id)")
                }
                .padding(.top, 4)
            }
        }
        .padding(Theme.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .groupedSurface()
    }
}
