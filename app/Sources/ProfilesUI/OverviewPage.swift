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

    // MARK: Aggregates
    private var claudeRunning: [ProfileStat] { profiles.filter(\.running) }
    private var codexRunning: [CodexStat] { codex.filter(\.running) }
    private var claudeMem: Double { claudeRunning.reduce(0) { $0 + $1.mem } }
    private var codexMem: Double { codexRunning.reduce(0) { $0 + $1.mem } }
    private var totalCPU: Double { claudeRunning.reduce(0) { $0 + $1.cpu } + codexRunning.reduce(0) { $0 + $1.cpu } }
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
                                            profiles.count + codex.count, claudeRunning.count + codexRunning.count)) {
                EmptyView()
            }
            .entrance(0, distance: 8)
            memoryCard
                .entrance(1)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: Theme.Space.md)],
                      alignment: .leading, spacing: Theme.Space.md) {
                stat(.activity, Theme.mint, L10n.text("Running"), Double(claudeRunning.count + codexRunning.count),
                     format: { "\(Int($0.rounded()))" },
                     sub: L10n.format("Claude %lld · Codex %lld", claudeRunning.count, codexRunning.count))
                    .entrance(2)
                stat(.cpu, Theme.accent, "CPU", totalCPU, format: { formatCPU(($0 * 10).rounded() / 10) },
                     sub: L10n.text("per-core sum"))
                    .entrance(3)
                stat(.terminal, Theme.secondary, L10n.text("Terminals"), Double(terminals), format: { "\(Int($0.rounded()))" },
                     sub: L10n.text("in Claude profiles"))
                    .entrance(4)
                stat(.handles, leaking.isEmpty ? Theme.text2 : Theme.alert, L10n.text("Handles"), Double(worstHandle.used),
                     format: { "\(Int($0.rounded()))" },
                     sub: leaking.isEmpty ? L10n.format("of %lld", worstHandle.max)
                                          : L10n.format("%lld leaking", leaking.count),
                     alert: !leaking.isEmpty)
                    .entrance(5)
            }
            runningList
            recentList
            Spacer(minLength: 0)
        }
        .accessibilityIdentifier("overview-page")
    }

    // MARK: Hero card

    private var memoryCard: some View {
        let used = claudeMem + codexMem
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
                    Capsule().fill(Theme.surface3)
                }
            } }
            .frame(height: 6)
            HStack(spacing: Theme.Space.lg) {
                legend(Theme.cpuLine, "Claude", formatMemoryMB(claudeMem))
                legend(Theme.memLine, "Codex", formatMemoryMB(codexMem))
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

    private func stat(_ icon: RIcon, _ tint: Color, _ label: String, _ value: Double,
                      format: @escaping (Double) -> String, sub: String,
                      alert: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Icon(icon, size: 14, style: .outline).foregroundStyle(tint)
                Text(label).eyebrow()
            }
            Text(format(value))
                .font(.figure(28))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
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
        }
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
                    let tint = e.product == "Claude" ? Theme.accent : Theme.secondary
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
                    if e.running {
                        ActionCircle(.window, L10n.text("Show Window"), action: e.open)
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
