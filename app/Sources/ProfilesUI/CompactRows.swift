import SwiftUI
import ProfilesCore

/// One not-running account as a single compact row: avatar, name (+ tag), a
/// one-line summary, and the same actions its full card would offer. Running
/// accounts keep the full card with live charts; idle ones don't need 200pt of
/// empty card, so they collapse into these rows under the card grid.
struct CompactRowShell<Trailing: View>: View {
    let title: String
    let tag: String?
    let subtitle: String
    let running: Bool
    let trailing: Trailing

    init(title: String, tag: String? = nil, subtitle: String, running: Bool = false,
         @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.tag = tag
        self.subtitle = subtitle
        self.running = running
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if let tag { TagChip(tag) }
                }
                HStack(spacing: 5) {
                    StatusDot(running: running, size: 6)
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text2)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: Theme.Space.sm)
            trailing
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A grouped list of compact rows (one surface, inset hairlines between rows).
public struct CompactList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let row: (Item) -> Row

    public init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.row = row
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                if i > 0 {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                        .padding(.leading, Theme.Space.lg)
                }
                row(item)
            }
        }
        .groupedSurface()
    }
}

/// A stopped Claude profile (or the stopped default instance) as a compact row.
public struct ClaudeCompactRow: View {
    let stat: ProfileStat
    let onOpen: (String) -> Void
    let onRemote: (String) -> Void
    let onDetails: (String) -> Void

    public init(stat: ProfileStat, onOpen: @escaping (String) -> Void = { _ in },
                onRemote: @escaping (String) -> Void = { _ in },
                onDetails: @escaping (String) -> Void = { _ in }) {
        self.stat = stat
        self.onOpen = onOpen
        self.onRemote = onRemote
        self.onDetails = onDetails
    }

    private var idSlug: String { stat.isDefault ? "default" : stat.effSlug }

    @Environment(\.claudeUsage) private var claudeUsage

    private var subtitle: String {
        let usage = CodexUsageView.summary(claudeUsage[stat.effSlug])

        if stat.isDefault {
            return ([L10n.text("Stopped · default instance is protected")] + [usage].compactMap { $0 }).joined(separator: " · ")
        }
        var parts = [L10n.text("Stopped"), formatDiskMB(stat.disk)]
        if let usage { parts.append(usage) }
        if !stat.last.isEmpty { parts.append(L10n.format("last %@", stat.last)) }
        return parts.joined(separator: " · ")
    }

    public var body: some View {
        CompactRowShell(title: stat.displayName, tag: stat.isDefault ? L10n.text("System") : nil,
                        subtitle: subtitle) {
            HStack(spacing: Theme.Space.sm) {
                ActionCircle(.play, L10n.text("Open"), kind: .primary) { onOpen(stat.effSlug) }
                    .accessibilityIdentifier("card-\(idSlug)-open")
                if stat.isDefault || stat.remote {
                    ActionCircle(.remote, stat.remote ? L10n.text("Remote · live") : L10n.text("Remote"), badge: stat.remote) {
                        onRemote(stat.effSlug)
                    }
                    .accessibilityIdentifier("card-\(idSlug)-remote")
                }
                ClaudeCodeButton(slug: stat.effSlug)
                // The default instance never gets the drill-down (CLAUDE.md §5 contract
                // for the stopped default: no Details, no clean tiers).
                if !stat.isDefault {
                    ActionCircle(.chevronRight, L10n.text("Details")) { onDetails(stat.effSlug) }
                        .accessibilityIdentifier("card-\(idSlug)-details")
                }
            }
        }
        .accessibilityIdentifier("row-\(idSlug)")
    }
}

/// A Codex account that isn't the running one, as a compact row.
public struct CodexCompactRow: View {
    let stat: CodexStat
    let otherRunning: Bool
    let switching: Bool
    let projects: [CodexProjectItem]
    let actions: CodexSectionActions

    public init(stat: CodexStat, otherRunning: Bool, switching: Bool = false,
                projects: [CodexProjectItem] = [], actions: CodexSectionActions = CodexSectionActions()) {
        self.stat = stat
        self.otherRunning = otherRunning
        self.switching = switching
        self.projects = projects
        self.actions = actions
    }

    private var subtitle: String {
        var parts = [L10n.text("Not running"),
                     stat.shared ? L10n.text("Shares chats & projects · switches") : L10n.text("Own chats & projects · runs alongside")]
        if let usage = CodexUsageView.summary(stat.usage) { parts.append(usage) }
        if !stat.last.isEmpty { parts.append(L10n.format("last %@", stat.last)) }
        return parts.joined(separator: " · ")
    }

    public var body: some View {
        CompactRowShell(title: stat.name, tag: stat.isStock ? L10n.text("Default") : nil, subtitle: subtitle) {
            HStack(spacing: Theme.Space.sm) {
                ActionCircle(otherRunning ? .restart : .play,
                             otherRunning ? L10n.text("Switch") : L10n.text("Open"), kind: .primary) {
                    actions.open(stat.id)
                }
                .disabled(switching)
                .accessibilityIdentifier("codex-open-\(stat.id)")
                ActionCircle(.terminal, L10n.text("Open the Codex CLI as this account in Terminal")) {
                    actions.showTerminalMenu(stat.id, projects: projects)
                }
                .accessibilityIdentifier("codex-cli-\(stat.id)")
                ActionCircle(.chevronRight, L10n.text("Details")) { actions.details(stat.id) }
                    .accessibilityIdentifier("codex-details-\(stat.id)")
            }
        }
        .accessibilityIdentifier("codex-row-\(stat.id)")
    }
}
