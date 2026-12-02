import SwiftUI
import ProfilesCore

/// Codex's usage limits for one account: a thin bar per window (5 hours, weekly)
/// with the percent used and when it resets. Numbers are what Codex last wrote to
/// its own session files, so a stopped account shows where it stood.
public struct CodexUsageView: View {
    let usage: CodexUsage?
    let compact: Bool
    /// Shown while there are no numbers yet (nil: show nothing).
    let emptyText: String?
    @Environment(\.snapshotMode) private var snapshotMode

    public init(usage: CodexUsage?, compact: Bool = false,
                emptyText: String? = L10n.text("Usage appears after this account's first Codex reply.")) {
        self.usage = usage
        self.compact = compact
        self.emptyText = emptyText
    }

    /// In snapshots "now" is pinned to the observation so relative times are stable.
    private var now: Date { snapshotMode ? (usage?.observedAt ?? Date()) : Date() }

    public var body: some View {
        if let usage, usage.primary != nil || usage.secondary != nil {
            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                if let w = usage.primary { row(w) }
                if let w = usage.secondary { row(w) }
            }
            .accessibilityIdentifier("codex-usage")
        } else if let emptyText {
            HStack(spacing: 6) {
                Icon(.activity, size: 12)
                Text(emptyText)
            }
            .font(.system(size: 11))
            .foregroundStyle(Theme.text3)
            .accessibilityIdentifier("codex-usage-empty")
        }
    }

    private func row(_ w: CodexUsage.Window) -> some View {
        let used = w.used(at: now)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(Self.windowName(w.windowMinutes))
                    .foregroundStyle(Theme.text2)
                Spacer(minLength: 4)
                Text(L10n.format("%lld%% used", Int(used.rounded())))
                    .foregroundStyle(used >= 90 ? Theme.alert : Theme.text)
                    .fontWeight(.medium)
                if let reset = Self.resetText(w, now: now) {
                    Text("· " + reset).foregroundStyle(Theme.text3)
                }
            }
            .font(.system(size: 11))
            .monospacedDigit()
            .lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.hairline)
                    Capsule().fill(Self.tint(used))
                        .frame(width: max(used > 0 ? 4 : 0, geo.size.width * used / 100))
                }
            }
            .frame(height: 4)
        }
    }

    static func tint(_ used: Double) -> Color {
        used >= 90 ? Theme.alert : (used >= 70 ? Theme.amber : Theme.secondary)
    }

    /// 300 → "5-hour limit", 10080 → "Weekly limit".
    public static func windowName(_ minutes: Int) -> String {
        if minutes == 10080 { return L10n.text("Weekly limit") }
        if minutes >= 1440 && minutes % 1440 == 0 { return L10n.format("%lld-day limit", minutes / 1440) }
        if minutes >= 60 && minutes % 60 == 0 { return L10n.format("%lld-hour limit", minutes / 60) }
        return L10n.format("%lld-minute limit", max(minutes, 1))
    }

    /// "resets in 2 h 5 min" / "resets 12/5 14:00" / "reset" once past.
    public static func resetText(_ w: CodexUsage.Window, now: Date) -> String? {
        guard let at = w.resetsAt else { return nil }
        let left = at.timeIntervalSince(now)
        if left <= 0 { return L10n.text("reset") }
        if left < 24 * 3600 {
            let h = Int(left) / 3600, m = (Int(left) % 3600) / 60
            return h > 0 ? L10n.format("resets in %lld h %lld min", h, m) : L10n.format("resets in %lld min", max(m, 1))
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "M/d HH:mm"
        return L10n.format("resets %@", f.string(from: at))
    }

    /// One-line summary for compact rows: "5-hour 3% · Weekly 85%".
    public static func summary(_ usage: CodexUsage?, now: Date = Date()) -> String? {
        guard let usage else { return nil }
        let parts = [usage.primary, usage.secondary].compactMap { $0 }.map {
            L10n.format("%@ %lld%%", shortName($0.windowMinutes), Int($0.used(at: now).rounded()))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func shortName(_ minutes: Int) -> String {
        if minutes == 10080 { return L10n.text("Week") }
        if minutes >= 60 && minutes % 60 == 0 && minutes < 1440 { return L10n.format("%lldh", minutes / 60) }
        return windowName(minutes)
    }
}

// MARK: Claude profiles

/// Claude usage limits by profile slug (`effSlug`), recorded by each profile's
/// Claude Code status line. Provided by the scene; empty in plain snapshots.
private struct ClaudeUsageKey: EnvironmentKey {
    static let defaultValue: [String: CodexUsage] = [:]
}

public extension EnvironmentValues {
    var claudeUsage: [String: CodexUsage] {
        get { self[ClaudeUsageKey.self] }
        set { self[ClaudeUsageKey.self] = newValue }
    }
}
