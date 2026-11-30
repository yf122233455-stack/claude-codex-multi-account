import SwiftUI
import Charts

// MARK: - HeroTrend

/// One detail-page hero trend chart: an eyebrow, a big monospaced value, a sub-line,
/// and a ~56pt `LineMark` + `AreaMark` + live `PointMark` (taller than the card
/// sparklines). Axes/legend hidden, Y pinned. An optional dashed `RuleMark` marks a
/// ceiling (the handle pool's `ptmxMax`) so a climbing trend reads against its limit.
public struct HeroTrend: View {
    let icon: RIcon
    let eyebrow: String
    let value: String
    let sub: String
    let subTint: Color
    let series: [Double]
    let tint: Color
    /// Optional dashed ceiling line (e.g. the ptmx max). The Y domain expands to
    /// include it so the rule is always visible above the trend.
    var ceiling: Double? = nil

    public init(icon: RIcon, eyebrow: String, value: String, sub: String, subTint: Color,
                series: [Double], tint: Color, ceiling: Double? = nil) {
        self.icon = icon; self.eyebrow = eyebrow; self.value = value; self.sub = sub
        self.subTint = subTint; self.series = series; self.tint = tint; self.ceiling = ceiling
    }

    /// Pin Y to 0…max(series, ceiling) so per-core CPU >100% never flattens and the
    /// ceiling rule stays on-chart.
    private var yMax: Double {
        let s = series.max() ?? 1
        return Swift.max(s, ceiling ?? 0, 1)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack(spacing: 6) {
                Icon(icon, size: 13)
                    .foregroundStyle(tint)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(tint.opacity(0.13)))
                Text(eyebrow)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            chart
                .frame(height: 60)
            Text(sub)
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(subTint)
                .lineLimit(1)
        }
        .padding(Theme.Space.md + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .groupedSurface()
    }

    private var chart: some View {
        Chart {
            if let ceiling {
                RuleMark(y: .value("ceiling", ceiling))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Theme.text4)
            }
            ForEach(Array(series.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("i", i), y: .value("v", v))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(tint)
                AreaMark(x: .value("i", i), y: .value("v", v))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        .linearGradient(
                            colors: [tint.opacity(0.24), tint.opacity(0.0)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            }
            if let last = series.indices.last {
                PointMark(x: .value("i", last), y: .value("v", series[last]))
                    .symbol(.circle)
                    .symbolSize(32)
                    .foregroundStyle(tint)
            }
        }
        .chartYScale(domain: 0...yMax)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .accessibilityHidden(true)
    }
}
