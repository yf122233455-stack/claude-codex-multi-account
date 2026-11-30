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
    @Environment(\.snapshotMode) private var snapshotMode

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
        VStack(alignment: .leading, spacing: 0) {
            identityRow
                .padding(.bottom, Theme.Space.md)
            content
        }
        .padding(Theme.Space.lg)
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
        .background(cardSurface)
        .overlay(cardStroke)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.surface1)
                .shadow(color: Theme.shadow, radius: 3, y: 1)
        )
    }

    // MARK: Surfaces / stroke

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            .fill(Theme.surface1)
    }

    /// The leak accent border: amber when actively leaking, nothing otherwise. The
    /// restricted default instance never gets the accent border (its leak shows as an
    /// informational line in-card). The accent *selection* ring wins over it.
    private var severityStroke: (color: Color, width: CGFloat)? {
        guard !stat.isDefault else { return nil }
        return state == .leaking ? (Theme.amber, 1.5) : nil
    }

    private var cardStroke: some View {
        let resolved: (Color, CGFloat) = selected
            ? (Theme.accent, 2)
            : (severityStroke ?? (Theme.hairline, 1))
        return RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            .strokeBorder(resolved.0, lineWidth: resolved.1)
    }

    // MARK: Identity row (shared)

    private var identityRow: some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            BadgeDisc(stat: stat, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(stat.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if stat.isDefault {
                        Text(L10n.text("System"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.text2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Theme.surface3))
                    }
                }
                statusLine
            }
            Spacer(minLength: Theme.Space.sm)
            // Overflow (Restart / Quit / Force Quit) — running instances only.
            if showsOverflow {
                overflowControl
            }
        }
    }

    /// Only running instances (running profile OR the running default) expose the
    /// lifecycle overflow — there's nothing to quit/restart on a stopped card.
    private var showsOverflow: Bool { stat.running }

    private var overflowGlyph: some View {
        Icon(.more, size: 18)
            .foregroundStyle(Theme.text2)
            .padding(4)
    }

    /// Native `Menu` live; a plain glyph under `ImageRenderer` (a `Menu` paints empty
    /// headless, so snapshotMode keeps the deterministic glyph).
    @ViewBuilder private var overflowControl: some View {
        if snapshotMode {
            overflowGlyph
                .accessibilityIdentifier("card-\(stat.effSlug)-overflow")
        } else {
            Menu {
                Button(L10n.text("Sign in with this account")) { onCardAction(.signIn) }
                Divider()
                Button(L10n.text("Restart")) { onCardAction(.restart) }
                Button(L10n.text("Quit")) { onCardAction(.quit) }
                Button(L10n.text("Force Quit"), role: .destructive) { onCardAction(.force) }
            } label: {
                // AppKit-backed menu labels keep only Text/Image — a Canvas glyph
                // collapses — so the live menu uses the glyph as a template image.
                Image(nsImage: RIcon.more.templateImage(size: 18, weight: 1))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .pointerCursor()
            .accessibilityIdentifier("card-\(stat.effSlug)-overflow")
        }
    }

    // MARK: Variant routing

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
                (Text(L10n.text("Running")).foregroundColor(Theme.mint)
                 + Text(L10n.format(" · %lld Procs · %lld Terminals", stat.procs, stat.ptys)).foregroundColor(Theme.text2))
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .lineLimit(1)
            } else {
                Text(stat.isDefault ? L10n.text("Stopped · default instance") : L10n.text("Stopped"))
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
        }
    }

    // MARK: Running

    private var runningContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            metricRow
            HandleGauge(used: stat.ptmx, max: stat.ptmxMax, state: state)
            Spacer(minLength: 0)
            footer {
                showWindowButton
                remoteButton
                Spacer(minLength: 0)
                detailsButton
            }
        }
    }

    private var metricRow: some View {
        HStack(alignment: .top, spacing: Theme.Space.sm) {
            metricCell(icon: .cpu, label: "CPU", value: formatCPU(stat.cpu), series: cpu, tint: Theme.cpuLine)
            metricCell(icon: .memory, label: L10n.text("Memory"), value: formatMemoryMB(stat.mem), series: mem, tint: Theme.memLine)
        }
    }

    private func metricCell(icon: RIcon, label: String, value: String, series: [Double], tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Icon(icon, size: 12)
                Text(label)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.text2)
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            Sparkline(values: series, tint: tint)
                .padding(.top, 2)
        }
        .padding(Theme.Space.sm + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Theme.surface2)
        )
    }

    // MARK: Footer pieces

    private func footer<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: Theme.Space.md) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: Theme.Space.sm) { c() }
        }
    }

    private var showWindowButton: some View {
        Button {
            onShowWindow(stat.effSlug)
        } label: {
            Label { Text(L10n.text("Show Window")) } icon: { Icon(.window, size: 13) }
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(PillButtonStyle(.mint))
        .accessibilityIdentifier("card-\(stat.isDefault ? "default" : stat.effSlug)-showwindow")
    }

    private var openButton: some View {
        Button {
            onOpen(stat.effSlug)
        } label: {
            Label { Text(L10n.text("Open")) } icon: { Icon(.play, size: 13) }
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(PillButtonStyle(.mint))
        .accessibilityIdentifier("card-\(stat.isDefault ? "default" : stat.effSlug)-open")
    }

    private var remoteButton: some View {
        Button {
            onRemote(stat.effSlug)
        } label: {
            HStack(spacing: 5) {
                Icon(.remote, size: 13)
                Text(L10n.text("Remote"))
                if stat.remote {
                    Circle().fill(Theme.mint).frame(width: 6, height: 6)
                }
            }
        }
        .buttonStyle(PillButtonStyle(.neutral))
        .accessibilityIdentifier("card-\(stat.isDefault ? "default" : stat.effSlug)-remote")
    }

    private var detailsButton: some View {
        Button {
            onDetails(stat.effSlug)
        } label: {
            HStack(spacing: 2) {
                Text(L10n.text("Details"))
                Icon(.chevronRight, size: 11, weight: 1.3)
            }
        }
        .buttonStyle(LinkButtonStyle())
        .accessibilityIdentifier("card-\(stat.isDefault ? "default" : stat.effSlug)-details")
    }

    // MARK: Stopped

    private var stoppedContent: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            VStack(spacing: 0) {
                factRow(.disk, L10n.text("Disk"), formatDiskMB(stat.disk))
                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 30)
                factRow(.play, L10n.text("Opened"), "\(stat.opens)×")
                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 30)
                factRow(.clock, L10n.text("Last launch"), stat.last.isEmpty ? "—" : stat.last)
            }
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.surface2))
            Sparkline.ghosted(cpu)
            Spacer(minLength: 0)
            footer {
                openButton
                Spacer(minLength: 0)
                detailsButton
            }
        }
    }

    private func factRow(_ icon: RIcon, _ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Icon(icon, size: 13)
            Text(label)
            Spacer(minLength: 0)
            Text(value)
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.text2)
        .padding(.horizontal, Theme.Space.sm + 2)
        .padding(.vertical, 7)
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
            // Structurally no disk / clean tiers / badge / leak-RESTART — the
            // restricted default contract (CLAUDE.md §5). The line below is
            // INFORMATIONAL only (engine `ptmx`, a process metric).
            defaultLeakLine
            Spacer(minLength: 0)
            footer {
                showWindowButton
                remoteButton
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
            Spacer(minLength: 0)
            footer {
                openButton
                remoteButton
                Spacer(minLength: 0)
            }
        }
    }
}
