import SwiftUI
import ProfilesCore

/// The fleet instrument strip — the ONLY place aggregates live (cards carry
/// per-instance only). A surface1 band of hairline-divided cells computed from
/// the profiles. All numbers monospacedDigit.
public struct KPIStripView: View {
    let profiles: [ProfileStat]

    public init(profiles: [ProfileStat]) {
        self.profiles = profiles
    }

    // MARK: Aggregates
    private var running: [ProfileStat] { profiles.filter { $0.running } }
    private var totalMem: Double { running.reduce(0) { $0 + $1.mem } }
    private var totalCPU: Double { running.reduce(0) { $0 + $1.cpu } }
    private var totalTerminals: Int { profiles.reduce(0) { $0 + $1.ptys } }
    private var runningCount: Int { running.count }
    private var totalCount: Int { profiles.count }

    /// Worst handle-pool ratio across the fleet (used/ceiling).
    private var worstHandle: (used: Int, max: Int, ratio: Double) {
        var best = (used: 0, max: 0, ratio: 0.0)
        for p in profiles {
            let r = p.ptmxMax > 0 ? Double(p.ptmx) / Double(p.ptmxMax) : 0
            if r >= best.ratio { best = (p.ptmx, p.ptmxMax, r) }
        }
        return best
    }

    private var handleBarColor: Color {
        let r = worstHandle.ratio
        if r >= 0.90 { return Theme.coral }
        if r >= 0.75 { return Theme.amber }
        return Theme.text3
    }

    public var body: some View {
        HStack(spacing: 0) {
            cell(icon: .memory, tint: Theme.memLine, label: L10n.text("Memory in use"),
                 value: formatMemoryMB(totalMem)) {
                (Text(L10n.text("across ")) + Text("\(runningCount)").foregroundColor(Theme.mint)
                 + Text(L10n.text(" running")))
            }
            divider
            cell(icon: .activity, tint: Theme.mint, label: L10n.text("Running"),
                 value: "\(runningCount)/\(totalCount)") { EmptyView() }
            divider
            cell(icon: .cpu, tint: Theme.cpuLine, label: L10n.text("Total CPU"),
                 value: formatCPU(totalCPU)) { EmptyView() }
            divider
            cell(icon: .terminal, tint: Theme.text2, label: L10n.text("Terminals"),
                 value: "\(totalTerminals)") { EmptyView() }
            divider
            cell(icon: .handles, tint: handleBarColor == Theme.text3 ? Theme.text2 : handleBarColor,
                 label: L10n.text("Handle pool"),
                 value: "\(worstHandle.used)/\(worstHandle.max)") { handleBar }
        }
        .padding(.vertical, Theme.Space.md)
        .padding(.horizontal, Theme.Space.sm)
        .frame(maxWidth: .infinity)
        .groupedSurface()
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(width: 1, height: 36)
    }

    private func cell<Footer: View>(icon: RIcon, tint: Color, label: String, value: String,
                                    @ViewBuilder footer: () -> Footer) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Icon(icon, size: 15)
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint.opacity(0.13)))
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
                Text(value)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                footer()
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.text3)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var handleBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surface3)
                Capsule()
                    .fill(handleBarColor == Theme.text3 ? Theme.text3 : handleBarColor)
                    .frame(width: Swift.max(geo.size.width * Swift.min(worstHandle.ratio, 1), 2))
            }
        }
        .frame(width: 56, height: 3)
        .padding(.top, 3)
    }
}
