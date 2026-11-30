import SwiftUI
import ProfilesCore

/// The fleet bar — one slim strip at the top of the overview: how many accounts
/// run (Claude + Codex), and the memory / CPU they use together. Terminal counts
/// and the handle pool live on the cards and detail pages; the bar only raises an
/// amber alert when a profile is actually leaking handles.
///
/// Responsive: one row when it fits, otherwise the metrics wrap to a second row.
public struct KPIStripView: View {
    let profiles: [ProfileStat]
    let codex: [CodexStat]
    /// Display names of profiles whose handle pool is actively leaking.
    let leaking: [String]

    public init(profiles: [ProfileStat], codex: [CodexStat] = [], leaking: [String] = []) {
        self.profiles = profiles
        self.codex = codex
        self.leaking = leaking
    }

    // MARK: Aggregates
    private var running: [ProfileStat] { profiles.filter { $0.running } }
    private var codexRunning: [CodexStat] { codex.filter { $0.running } }
    private var totalMem: Double { running.reduce(0) { $0 + $1.mem } + codexRunning.reduce(0) { $0 + $1.mem } }
    private var totalCPU: Double { running.reduce(0) { $0 + $1.cpu } + codexRunning.reduce(0) { $0 + $1.cpu } }
    private var runningCount: Int { running.count + codexRunning.count }
    private var totalCount: Int { profiles.count + codex.count }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                metrics(divided: true)
                Spacer(minLength: Theme.Space.md)
                alert
            }
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                HStack(spacing: 0) { metrics(divided: true) }
                alert
            }
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .groupedSurface()
        .accessibilityIdentifier("fleet-bar")
    }

    @ViewBuilder private func metrics(divided: Bool) -> some View {
        item(icon: .activity, tint: Theme.mint, label: L10n.text("Running"),
             value: "\(runningCount)/\(totalCount)",
             detail: codex.isEmpty ? nil : L10n.format("Claude %lld · Codex %lld", running.count, codexRunning.count))
        divider
        item(icon: .memory, tint: Theme.memLine, label: L10n.text("Memory"), value: formatMemoryMB(totalMem), detail: nil)
        divider
        item(icon: .cpu, tint: Theme.cpuLine, label: "CPU", value: formatCPU(totalCPU), detail: nil)
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 28)
            .padding(.horizontal, Theme.Space.lg)
    }

    private func item(icon: RIcon, tint: Color, label: String, value: String, detail: String?) -> some View {
        HStack(spacing: 10) {
            Icon(icon, size: 14)
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint.opacity(0.13)))
            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.text2)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(value)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text3)
                    }
                }
            }
            .fixedSize()
        }
    }

    @ViewBuilder private var alert: some View {
        if !leaking.isEmpty {
            HStack(spacing: 6) {
                Icon(.warning, size: 13)
                Text(L10n.format("Handle leak: %@", leaking.joined(separator: ", ")))
                    .lineLimit(1)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.amber)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.amber.opacity(0.12)))
            .fixedSize()
            .accessibilityIdentifier("fleet-leak-alert")
        }
    }
}

/// The page title above the instruments: "Overview" + a one-line fleet summary.
public struct OverviewHeader: View {
    let profiles: [ProfileStat]
    let codex: [CodexStat]

    public init(profiles: [ProfileStat], codex: [CodexStat] = []) {
        self.profiles = profiles
        self.codex = codex
    }

    public var body: some View {
        let total = profiles.count + codex.count
        let running = profiles.filter(\.running).count + codex.filter(\.running).count
        VStack(alignment: .leading, spacing: 2) {
            Text(L10n.text("Overview"))
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Theme.text)
            Text(L10n.format("%lld accounts · %lld running", total, running))
                .font(.system(size: 13))
                .monospacedDigit()
                .foregroundStyle(Theme.text2)
        }
    }
}
