import SwiftUI
import ProfilesCore

/// Lifecycle actions raised by a card's overflow (ellipsis) menu. The scene maps
/// these to engine verbs (accounting for the default instance) and confirms the
/// disruptive ones before firing.
public enum CardAction: Sendable, Equatable {
    case quit, force, restart, signIn
}

/// One profile card. Renders the running / stopped / default layout off a
/// `ProfileStat` + precomputed `AlertState` + rolling CPU/Mem series. Deterministic:
/// no time/env/material reads inside the snapshotted content.
public struct ProfileCardView: View {
    let stat: ProfileStat
    let cpu: [Double]
    let mem: [Double]
    let state: AlertState
    let selected: Bool
    let onDetails: (String) -> Void
    let onRemote: (String) -> Void
    /// Running/default: raise the instance's windows by PID (in-process focus).
    let onShowWindow: (String) -> Void
    /// Stopped: launch the wrapper (`engine open <slug>`).
    let onOpen: (String) -> Void
    /// Overflow menu (running/default only): Restart / Quit / Force Quit.
    let onCardAction: (CardAction) -> Void
    /// When true (the grid), the card SURFACE stretches to fill its cell so every card
    /// in a row is exactly the same height regardless of content. False (single-card
    /// snapshots) keeps natural height.
    let fillsHeight: Bool

    public init(stat: ProfileStat, cpu: [Double], mem: [Double], state: AlertState,
                selected: Bool = false, onDetails: @escaping (String) -> Void = { _ in },
                onRemote: @escaping (String) -> Void = { _ in },
                onShowWindow: @escaping (String) -> Void = { _ in },
                onOpen: @escaping (String) -> Void = { _ in },
                onCardAction: @escaping (CardAction) -> Void = { _ in },
                fillsHeight: Bool = false) {
        self.stat = stat
        self.cpu = cpu
        self.mem = mem
        self.state = state
        self.selected = selected
        self.onDetails = onDetails
        self.onRemote = onRemote
        self.onShowWindow = onShowWindow
        self.onOpen = onOpen
        self.onCardAction = onCardAction
        self.fillsHeight = fillsHeight
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            identityRow
            content
        }
        .cardChrome(selected: selected,
                    severity: (!stat.isDefault && state == .leaking) ? Theme.alert : nil,
                    fillsHeight: fillsHeight)
    }

    // MARK: Identity row

    private var identityRow: some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(stat.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if stat.isDefault { TagChip(L10n.text("System")) }
                    // Only the exception is marked: Claude Code with its own conversations.
                    if let cc = claudeCode, !stat.isDefault, !cc.isShared(stat.effSlug) {
                        ModeChip(shared: false)
                    }
                }
                statusLine
            }
            Spacer(minLength: Theme.Space.sm)
        }
    }

    private var overflowButton: some View {
        Button {
            PopupMenu.show([
                .action(L10n.text("Sign in with this account")) { onCardAction(.signIn) },
                .separator,
                .action(L10n.text("Restart")) { onCardAction(.restart) },
                .action(L10n.text("Quit")) { onCardAction(.quit) },
                .action(L10n.text("Force Quit"), destructive: true) { onCardAction(.force) },
            ])
        } label: {
            Icon(.more, size: 15, weight: 1.05, style: .outline)
        }
        .buttonStyle(CircleIconButtonStyle(.neutral))
        .help(L10n.text("More"))
        .accessibilityLabel(L10n.text("More"))
        .accessibilityIdentifier("card-\(stat.effSlug)-overflow")
    }

    // MARK: Variant routing

    @Environment(\.claudeUsage) private var claudeUsage
    @Environment(\.claudeCode) private var claudeCode

    /// The profile's Claude usage limits, when its Claude Code has recorded some.
    @ViewBuilder private var usageBars: some View {
        if let u = claudeUsage[stat.effSlug] {
            CodexUsageView(usage: u, compact: true, emptyText: nil)
        }
    }

    @ViewBuilder private var content: some View {
        if stat.isDefault {
            if stat.running { defaultContent } else { defaultStoppedContent }
        } else if stat.running {
            runningContent
        } else {
            stoppedContent
        }
    }

    /// The one-line status under the name: dot + state + process/terminal counts.
    @ViewBuilder private var statusLine: some View {
        HStack(spacing: 6) {
            StatusDot(running: stat.running, size: 7)
            if stat.running {
                (Text(L10n.text("Running")).foregroundColor(Theme.text2)
                 + Text(L10n.format(" · %lld Procs · %lld Terminals", stat.procs, stat.ptys)).foregroundColor(Theme.text2))
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .lineLimit(1)
            } else {
                Text(stat.isDefault ? L10n.text("Stopped · default instance") : L10n.text("Stopped"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
        }
    }

    private var metricRow: some View {
        HStack(alignment: .top, spacing: Theme.Space.sm) {
            MetricWell(icon: .cpu, label: "CPU", value: formatCPU(stat.cpu), series: cpu, tint: Theme.cpuLine)
            MetricWell(icon: .memory, label: L10n.text("Memory"), value: formatMemoryMB(stat.mem), series: mem, tint: Theme.memLine)
        }
    }

    // MARK: Running

    private var runningContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            metricRow
            usageBars
            HandleGauge(used: stat.ptmx, max: stat.ptmxMax, state: state)
            Spacer(minLength: 0)
            CardFooter {
                showWindowButton
                remoteButton
                ClaudeCodeButton(slug: stat.effSlug)
                overflowButton
                Spacer(minLength: 0)
                detailsButton
            }
        }
    }

    // MARK: Footer pieces

    private var idSlug: String { stat.isDefault ? "default" : stat.effSlug }

    private var showWindowButton: some View {
        ActionCircle(.window, L10n.text("Show Window"), kind: .primary) { onShowWindow(stat.effSlug) }
            .accessibilityIdentifier("card-\(idSlug)-showwindow")
    }

    private var openButton: some View {
        ActionCircle(.play, L10n.text("Open"), kind: .primary) { onOpen(stat.effSlug) }
            .accessibilityIdentifier("card-\(idSlug)-open")
    }

    private var remoteButton: some View {
        ActionCircle(.remote, stat.remote ? L10n.text("Remote · live") : L10n.text("Remote"), badge: stat.remote) {
            onRemote(stat.effSlug)
        }
        .accessibilityIdentifier("card-\(idSlug)-remote")
    }

    private var detailsButton: some View {
        ActionCircle(.chevronRight, L10n.text("Details")) { onDetails(stat.effSlug) }
            .accessibilityIdentifier("card-\(idSlug)-details")
    }

    // MARK: Stopped

    private var stoppedContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            FactList([
                .init(.disk, L10n.text("Disk"), formatDiskMB(stat.disk)),
                .init(.play, L10n.text("Opened"), "\(stat.opens)×"),
                .init(.clock, L10n.text("Last launch"), stat.last.isEmpty ? "—" : stat.last),
            ])
            usageBars
            Spacer(minLength: 0)
            CardFooter {
                openButton
                Spacer(minLength: 0)
                detailsButton
            }
        }
    }

    // MARK: Default

    /// The informational leak line under the default card's metrics. Honors the
    /// restricted-default contract (CLAUDE.md §5) — DISPLAY-ONLY from the engine's
    /// `ptmx`, no restart/clean/Details affordance.
    @ViewBuilder private var defaultLeakLine: some View {
        if state == .leaking {
            HStack(spacing: 6) {
                Icon(.warning, size: 12)
                    .foregroundStyle(Theme.amber)
                Text(L10n.format("%lld leaked", stat.ptmx))
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.amber)
                Text(L10n.text("· read-only, can't restart the default"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
            .accessibilityIdentifier("card-default-leak")
        } else {
            HStack(spacing: 6) {
                Icon(.lock, size: 12)
                    .foregroundStyle(Theme.text2)
                Text(L10n.text("Read-only · protected"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text2)
                    .layoutPriority(1)
                Text(L10n.format("· %lld handles", stat.ptmx))
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text3)
            }
            .accessibilityIdentifier("card-default-leak")
        }
    }

    private var defaultContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            metricRow
            usageBars
            // Structurally no disk / clean tiers / badge / leak-RESTART — the
            // restricted default contract (CLAUDE.md §5).
            defaultLeakLine
            Spacer(minLength: 0)
            CardFooter {
                showWindowButton
                remoteButton
                ClaudeCodeButton(slug: stat.effSlug)
                overflowButton
                Spacer(minLength: 0)
                detailsButton
            }
        }
    }

    // MARK: Default — stopped

    /// The default instance after the user quits it: the relaunch affordance. Same
    /// restricted contract — no clean tiers, no Details, no badge picker, no disk read.
    private var defaultStoppedContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            HStack(spacing: 6) {
                Icon(.lock, size: 12)
                Text(L10n.text("Read-only · default instance is protected"))
                    .font(.system(size: 11))
            }
            .foregroundStyle(Theme.text2)
            usageBars
            Spacer(minLength: 0)
            CardFooter {
                openButton
                remoteButton
                ClaudeCodeButton(slug: stat.effSlug)
                Spacer(minLength: 0)
            }
        }
    }
}
