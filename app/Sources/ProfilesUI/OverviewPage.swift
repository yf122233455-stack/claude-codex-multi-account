import SwiftUI
import ProfilesCore

/// The Overview page: one hero card (memory in use, split Claude / Codex on a
/// segmented bar against the Mac's RAM), a row of small quiet stat cards, then
/// plain lists of what's running now and what was used recently. Pure and
/// deterministic; the live scene passes the stats and actions.
public struct OverviewPage: View {
    let profiles: [ProfileStat]
    let codex: [CodexStat]
    /// Display names of Claude profiles that are actively leaking handles.
    let leaking: [String]
    /// The Mac's physical memory in MB (fixed in snapshots).
    let totalMemoryMB: Double
    let onShowWindow: (String) -> Void
    let onCodexOpen: (String) -> Void
    let onDetails: (String) -> Void
    let onCodexDetails: (String) -> Void

    public init(profiles: [ProfileStat], codex: [CodexStat], leaking: [String] = [],
                totalMemoryMB: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1_048_576,
                onShowWindow: @escaping (String) -> Void = { _ in },
                onCodexOpen: @escaping (String) -> Void = { _ in },
                onDetails: @escaping (String) -> Void = { _ in },
                onCodexDetails: @escaping (String) -> Void = { _ in }) {
        self.profiles = profiles
        self.codex = codex
        self.leaking = leaking
        self.totalMemoryMB = totalMemoryMB
        self.onShowWindow = onShowWindow
        self.onCodexOpen = onCodexOpen
        self.onDetails = onDetails
        self.onCodexDetails = onCodexDetails
    }

    @Environment(\.claudeUsage) private var claudeUsage
    @Environment(\.claudeCLI) private var claudeCLI

    // MARK: Aggregates
    private var claudeRunning: [ProfileStat] { profiles.filter(\.running) }
    private var codexRunning: [CodexStat] { codex.filter(\.running) }
    private var claudeMem: Double { claudeRunning.reduce(0) { $0 + $1.mem } }
    private var codexMem: Double { codexRunning.reduce(0) { $0 + $1.mem } }
    /// Command-line sessions (Claude Code + Codex CLI), all accounts.
    private var cliUsages: [CLIUsage] { claudeCLI.values.map(\.usage) + codex.compactMap(\.cli) }
    private var cliMem: Double { cliUsages.reduce(0) { $0 + $1.memMB } }
    private var cliSessions: Int { cliUsages.reduce(0) { $0 + $1.sessions } }
    private var desktopRunning: Int { claudeRunning.count + codexRunning.count }
    private var totalCPU: Double {
        claudeRunning.reduce(0) { $0 + $1.cpu } + codexRunning.reduce(0) { $0 + $1.cpu } + cliUsages.reduce(0) { $0 + $1.cpu }
    }
    /// Every account, for the quota overview.
    private var quotaAccounts: [QuotaAccount] {
        sortProfiles(profiles).map { QuotaAccount(id: "c-" + $0.effSlug, name: $0.displayName, product: .claude,
                                                  usage: claudeUsage[$0.effSlug]) }
            + codex.map { QuotaAccount(id: "x-" + $0.id, name: $0.name, product: .codex, usage: $0.usage) }
    }
    @Environment(\.snapshotMode) private var snapshotMode
    /// "Now" for quota math (pinned to the data in snapshots).
    private var now: Date {
        snapshotMode ? (quotaAccounts.compactMap { $0.usage?.observedAt }.max() ?? Date()) : Date()
    }
    private var terminals: Int { profiles.reduce(0) { $0 + $1.ptys } }
    private var worstHandle: (used: Int, max: Int) {
        profiles.max { a, b in
            (a.ptmxMax > 0 ? Double(a.ptmx) / Double(a.ptmxMax) : 0) < (b.ptmxMax > 0 ? Double(b.ptmx) / Double(b.ptmxMax) : 0)
        }.map { ($0.ptmx, $0.ptmxMax) } ?? (0, 0)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxl) {
            PageHeader(L10n.text("Overview"),
                       summary: L10n.format("%lld accounts · %lld running",
                                            profiles.count + codex.count, desktopRunning + cliSessions)) {
                EmptyView()
            }
            .entrance(0, distance: 8)
            memoryCard
                .entrance(1)
            statTiles
            quotaCard
                .entrance(6)
            runningList
            recentList
            Spacer(minLength: 0)
        }
        .accessibilityIdentifier("overview-page")
    }

    // MARK: Stat tiles

    /// Four tiles that always fill the row (2×2 when the window is narrow).
    private var statTiles: some View {
        let healthy = leaking.isEmpty
        let tight = QuotaRanking.tightest(quotaAccounts, now: now)
        let tightLeft = tight?.usage?.headroom(at: now)
        return TileGrid(minTileWidth: 150, spacing: Theme.Space.md) {
            stat(.activity, Theme.mint, L10n.text("Running"), "\(desktopRunning + cliSessions)",
                 sub: L10n.format("Desktop %lld · Command line %lld", desktopRunning, cliSessions))
                .entrance(2)
            stat(.cpu, Theme.accent, "CPU", formatCPU((totalCPU * 10).rounded() / 10),
                 sub: L10n.text("per-core sum"))
                .entrance(3)
            stat(.handles, healthy ? Theme.mint : Theme.alert, L10n.text("Health"),
                 healthy ? L10n.text("Normal") : L10n.format("%lld leaking", leaking.count),
                 sub: L10n.format("%lld terminals · handles %lld/%lld", terminals, worstHandle.used, worstHandle.max),
                 alert: !healthy)
                .entrance(4)
            stat(.clock, (tightLeft ?? 100) < 20 ? Theme.alert : Theme.amber, L10n.text("Tightest quota"),
                 tightLeft.map { L10n.format("%lld%% left", Int($0.rounded())) } ?? "—",
                 sub: tight?.name ?? L10n.text("No usage data yet"),
                 alert: (tightLeft ?? 100) < 20)
                .entrance(5)
        }
    }

    // MARK: Quota overview

    /// Every account's 5-hour / weekly limits side by side, most headroom first,
    /// with a "use next" pick on top.
    @ViewBuilder private var quotaCard: some View {
        let r = QuotaRanking.rank(quotaAccounts, now: now)
        if !r.ranked.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                HStack(spacing: 8) {
                    Text(L10n.text("Usage limits")).eyebrow()
                    Spacer(minLength: 4)
                    if let next = QuotaRanking.suggestion(quotaAccounts, now: now) {
                        HStack(spacing: 6) {
                            Icon(.check, size: 12, style: .outline).foregroundStyle(Theme.mint)
                            Text(L10n.format("Use next: %@", next.name)).foregroundStyle(Theme.text)
                            Text(L10n.format("%lld%% left", Int((next.usage?.headroom(at: now) ?? 0).rounded())))
                                .foregroundStyle(Theme.text3)
                        }
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.mint.opacity(0.12)))
                        .accessibilityIdentifier("overview-use-next")
                    } else {
                        Text(L10n.text("Every account is at its limit"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.alert)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(Array(r.ranked.enumerated()), id: \.element.id) { i, a in
                        if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1) }
                        quotaRow(a)
                    }
                }
                if !r.unknown.isEmpty {
                    Text(L10n.format("No usage data yet: %@", r.unknown.map(\.name).joined(separator: ", ")))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.text3)
                        .lineLimit(2)
                }
            }
            .padding(Theme.Space.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .quietCard()
            .accessibilityIdentifier("overview-quota")
        }
    }

    private func quotaRow(_ a: QuotaAccount) -> some View {
        let left = a.usage?.headroom(at: now) ?? 0
        let tint = a.product == .claude ? Theme.accent : Theme.secondary
        let name = HStack(spacing: Theme.Space.sm) {
            Text(a.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .layoutPriority(1)
            Text(a.product == .claude ? "Claude" : "Codex")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(tint.opacity(0.13)))
                .fixedSize()
        }
        let remaining = Text(L10n.format("%lld%% left", Int(left.rounded())))
            .font(.system(size: 12, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(left < 20 ? Theme.alert : (left < 40 ? Theme.amber : Theme.text))
            .fixedSize()
        // Wide: name, both windows, what's left. Narrow: name and what's left.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.md) {
                name.fixedSize()
                Spacer(minLength: Theme.Space.md)
                if let w = a.usage?.primary { miniBar(L10n.text("5h"), w) }
                if let w = a.usage?.secondary { miniBar(L10n.text("Week"), w) }
                remaining.frame(minWidth: 76, alignment: .trailing)
            }
            HStack(spacing: Theme.Space.md) {
                name
                Spacer(minLength: Theme.Space.sm)
                remaining
            }
        }
        .padding(.vertical, 8)
    }

    private func miniBar(_ label: String, _ w: CodexUsage.Window) -> some View {
        let used = w.used(at: now)
        return HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.text3)
                .frame(width: 34, alignment: .trailing)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.hairline)
                Capsule().fill(CodexUsageView.tint(used))
                    .frame(width: max(used > 0 ? 3 : 0, 90 * used / 100))
            }
            .frame(width: 90, height: 4)
            Text("\(Int(used.rounded()))%")
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(Theme.text2)
                .frame(width: 34, alignment: .trailing)
        }
    }

    // MARK: Hero card

    private var memoryCard: some View {
        let used = claudeMem + codexMem + cliMem
        let total = max(totalMemoryMB, used, 1)
        return VStack(alignment: .leading, spacing: Theme.Space.md) {
            Text(L10n.text("Memory")).eyebrow()
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(formatMemoryMB(used))
                    .font(.figure(40))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                Text(L10n.format("of %@", formatMemoryMB(totalMemoryMB)))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text3)
            }
            FillProgress(delay: 0.25) { p in GeometryReader { geo in
                let w = geo.size.width * p
                HStack(spacing: 3) {
                    Capsule().fill(LinearGradient(colors: [Theme.accent.opacity(0.75), Theme.accent],
                                                  startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(w * claudeMem / total, claudeMem > 0 ? 4 : 0))
                        .shadow(color: Theme.accent.opacity(0.55), radius: 5)
                    Capsule().fill(LinearGradient(colors: [Theme.secondary.opacity(0.75), Theme.secondary],
                                                  startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(w * codexMem / total, codexMem > 0 ? 4 : 0))
                        .shadow(color: Theme.secondary.opacity(0.55), radius: 5)
                    if cliMem > 0 {
                        Capsule().fill(LinearGradient(colors: [Theme.mint.opacity(0.7), Theme.mint],
                                                      startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(w * cliMem / total, 4))
                            .shadow(color: Theme.mint.opacity(0.45), radius: 5)
                    }
                    Capsule().fill(Theme.surface3)
                }
            } }
            .frame(height: 6)
            HStack(spacing: Theme.Space.lg) {
                legend(Theme.cpuLine, "Claude", formatMemoryMB(claudeMem))
                legend(Theme.memLine, "Codex", formatMemoryMB(codexMem))
                if cliMem > 0 { legend(Theme.mint, L10n.text("Command line"), formatMemoryMB(cliMem)) }
            }
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GlassPanel(radius: 18, tint: Theme.accent))
        .overlay(alignment: .topTrailing) {
            // A soft second-hue bloom in the corner of the hero card.
            RadialGradient(colors: [Theme.secondary.opacity(0.18), .clear], center: .topTrailing,
                           startRadius: 0, endRadius: 260)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .allowsHitTesting(false)
        }
        .accessibilityIdentifier("overview-memory")
    }

    private func legend(_ color: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).foregroundStyle(Theme.text2)
            Text(value).foregroundStyle(Theme.text3).monospacedDigit()
        }
        .font(.system(size: 11))
    }

    private func stat(_ icon: RIcon, _ tint: Color, _ label: String, _ value: String,
                      sub: String, alert: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Icon(icon, size: 14, style: .outline).foregroundStyle(tint)
                Text(label).eyebrow()
            }
            Text(value)
                .font(.figure(28))
                .monospacedDigit()
                .foregroundStyle(alert ? Theme.alert : Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(spacing: 5) {
                if alert { Circle().fill(Theme.alert).frame(width: 6, height: 6) }
                Text(sub)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(alert ? Theme.text2 : Theme.text3)
                    .lineLimit(1)
            }
        }
        .padding(Theme.Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .quietCard()
    }

    // MARK: Lists

    private struct Entry: Identifiable {
        let id: String
        let name: String
        let product: String
        let detail: String
        let running: Bool
        /// A command-line session (no window to show).
        var cli: Bool = false
        let open: () -> Void
        let details: () -> Void
    }

    private var runningEntries: [Entry] {
        sortProfiles(claudeRunning).map { s in
            Entry(id: "c-" + s.effSlug, name: s.displayName, product: "Claude",
                  detail: "\(formatCPU(s.cpu)) CPU · \(formatMemoryMB(s.mem))", running: true,
                  open: { onShowWindow(s.effSlug) }, details: { onDetails(s.effSlug) })
        } + codexRunning.map { s in
            Entry(id: "x-" + s.id, name: s.name, product: "Codex",
                  detail: "\(formatCPU(s.cpu)) CPU · \(formatMemoryMB(s.mem))", running: true,
                  open: { onCodexOpen(s.id) }, details: { onCodexDetails(s.id) })
        } + sortProfiles(profiles).compactMap { s in
            claudeCLI[s.effSlug].map { c in
                Entry(id: "cc-" + s.effSlug, name: s.displayName, product: "Claude Code",
                      detail: cliDetail(c.usage), running: true, cli: true,
                      open: {}, details: { onDetails(s.effSlug) })
            }
        } + codex.compactMap { s in
            s.cli.map { c in
                Entry(id: "xc-" + s.id, name: s.name, product: "Codex CLI",
                      detail: cliDetail(c), running: true, cli: true,
                      open: {}, details: { onCodexDetails(s.id) })
            }
        }
    }

    private func cliDetail(_ u: CLIUsage) -> String {
        let sessions = u.sessions > 1 ? L10n.format("%lld sessions", u.sessions) + " · " : ""
        return sessions + "\(formatCPU(u.cpu)) CPU · \(formatMemoryMB(u.memMB))"
    }

    private var recentEntries: [Entry] {
        let claude = profiles.filter { !$0.running && !$0.last.isEmpty }.map { s in
            (s.last, Entry(id: "c-" + s.effSlug, name: s.displayName, product: "Claude",
                           detail: L10n.format("last %@", s.last), running: false,
                           open: { onDetails(s.effSlug) }, details: { onDetails(s.effSlug) }))
        }
        let cx = codex.filter { !$0.running && !$0.last.isEmpty }.map { s in
            (s.last, Entry(id: "x-" + s.id, name: s.name, product: "Codex",
                           detail: L10n.format("last %@", s.last), running: false,
                           open: { onCodexDetails(s.id) }, details: { onCodexDetails(s.id) }))
        }
        return (claude + cx).sorted { $0.0 > $1.0 }.prefix(5).map(\.1)
    }

    @ViewBuilder private var runningList: some View {
        if !runningEntries.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                Text(L10n.text("Running now")).eyebrow()
                listBody(runningEntries)
            }
        }
    }

    @ViewBuilder private var recentList: some View {
        if !recentEntries.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                Text(L10n.text("Recently used")).eyebrow()
                listBody(recentEntries)
            }
        }
    }

    private func listBody(_ entries: [Entry]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1) }
                HStack(spacing: Theme.Space.md) {
                    StatusDot(running: e.running, size: 6)
                    Text(e.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    let tint = e.cli ? Theme.mint : (e.product == "Claude" ? Theme.accent : Theme.secondary)
                    Text(e.product)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(tint.opacity(0.13)))
                    Spacer(minLength: Theme.Space.md)
                    Text(e.detail)
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text3)
                        .lineLimit(1)
                    if e.running && !e.cli {
                        ActionCircle(.window, L10n.text("Show Window"), action: e.open)
                    } else if e.cli {
                        Icon(.terminal, size: 14, style: .outline)
                            .foregroundStyle(Theme.text3)
                            .frame(width: 30, height: 30)
                    }
                    ActionCircle(.chevronRight, L10n.text("Details"), action: e.details)
                }
                .padding(.vertical, 8)
                .entrance(6 + i, distance: 10)
            }
        }
    }
}

public extension View {
    /// The quiet card: flat surface + hairline, no shadow in dark, a whisper in light.
    func quietCard(radius: CGFloat = 14) -> some View {
        self
            .background(GlassPanel(radius: radius))
    }
}

/// Equal-width tiles in one row when they fit at `minTileWidth`, otherwise two
/// per row. Each row takes its tallest tile's height. One measuring pass (unlike
/// `ViewThatFits`, which lays the content out once per candidate).
struct TileGrid: Layout {
    let minTileWidth: CGFloat
    let spacing: CGFloat

    private func columns(_ width: CGFloat, _ n: Int) -> Int {
        guard n > 0 else { return 1 }
        let all = minTileWidth * CGFloat(n) + spacing * CGFloat(n - 1)
        return width >= all ? n : min(2, n)
    }

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> (cols: Int, tileW: CGFloat, heights: [CGFloat]) {
        let cols = columns(width, subviews.count)
        let tileW = (width - spacing * CGFloat(cols - 1)) / CGFloat(cols)
        var heights: [CGFloat] = []
        for start in stride(from: 0, to: subviews.count, by: cols) {
            let row = subviews[start..<min(start + cols, subviews.count)]
            heights.append(row.map { $0.sizeThatFits(ProposedViewSize(width: tileW, height: nil)).height }.max() ?? 0)
        }
        return (cols, tileW, heights)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? (minTileWidth * CGFloat(subviews.count))
        let r = rows(width, subviews)
        return CGSize(width: width, height: r.heights.reduce(0, +) + spacing * CGFloat(max(r.heights.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = rows(bounds.width, subviews)
        var y = bounds.minY
        for (rowIndex, h) in r.heights.enumerated() {
            for c in 0..<r.cols {
                let i = rowIndex * r.cols + c
                guard i < subviews.count else { break }
                subviews[i].place(at: CGPoint(x: bounds.minX + CGFloat(c) * (r.tileW + spacing), y: y),
                                  proposal: ProposedViewSize(width: r.tileW, height: h))
            }
            y += h + spacing
        }
    }
}
