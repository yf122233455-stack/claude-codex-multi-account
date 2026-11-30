import SwiftUI
import ProfilesCore

/// The detail column's layout mode — the toolbar Grid/List segmented control
/// toggles between the card grid (default) and the dense `ProfileListView`. Both
/// render the same `store.profiles` + share `selection`, so the inspector works
/// in either.
public enum ProfileViewMode: String, CaseIterable, Identifiable, Sendable {
    case grid, list
    public var id: String { rawValue }
    public var icon: RIcon { self == .grid ? .grid : .list }
    public var label: String { self == .grid ? L10n.text("Grid") : L10n.text("List") }
}

/// The dense List-view alternative to the card grid. A hand-built header + row
/// stack over the same `ProfileStat` models, with `selection` bound to the same
/// `String?` slug so the inspector works identically in either view mode.
///
/// Columns: identity (dot · badge · name) · status · CPU% · MEM · terminals ·
/// handle-pool (used/ceiling). Numeric columns are monospacedDigit so they don't
/// jitter as live values tick.
///
/// Hand-built rather than a native `Table`: the native Table renders EMPTY under
/// `ImageRenderer` (like `Menu`/`Form`), so it was never visually verified and
/// shipped as blank striped rows in the live app. This layout (promoted from the
/// former `ProfileListSnapshotContent`) renders headlessly AND is interactive —
/// each row taps to set `selection`, with the coral selection wash — so the golden
/// tests the real view.
public struct ProfileListView: View {
    let profiles: [ProfileStat]
    @Binding var selection: String?
    /// Right-click actions per row (Show Window / Open / Sign in / Restart / Quit).
    let onShowWindow: (String) -> Void
    let onOpen: (String) -> Void
    let onCardAction: (CardAction, String) -> Void
    /// Codex accounts, listed under the Claude rows (selection = "codex:<id>").
    let codex: [CodexStat]
    let onCodexOpen: (String) -> Void

    public init(profiles: [ProfileStat], selection: Binding<String?>,
                codex: [CodexStat] = [],
                onCodexOpen: @escaping (String) -> Void = { _ in },
                onShowWindow: @escaping (String) -> Void = { _ in },
                onOpen: @escaping (String) -> Void = { _ in },
                onCardAction: @escaping (CardAction, String) -> Void = { _, _ in }) {
        self.profiles = profiles
        self._selection = selection
        self.codex = codex
        self.onCodexOpen = onCodexOpen
        self.onShowWindow = onShowWindow
        self.onOpen = onOpen
        self.onCardAction = onCardAction
    }

    private var ordered: [ProfileStat] { sortProfiles(profiles) }

    // Column widths read true against the identity column (which fills remaining width).
    private enum Col {
        static let status: CGFloat = 84
        static let cpu: CGFloat = 64
        static let mem: CGFloat = 88
        static let term: CGFloat = 76
        static let handles: CGFloat = 88
    }

    private func headerCell(_ s: String, width: CGFloat, align: Alignment = .leading) -> some View {
        Text(s)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.text2)
            .frame(width: width, alignment: align)
    }

    private var header: some View {
        HStack(spacing: Theme.Space.md) {
            Text(L10n.text("Profile"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.text2)
                .frame(maxWidth: .infinity, alignment: .leading)
            headerCell(L10n.text("Status"), width: Col.status)
            headerCell("CPU", width: Col.cpu, align: .trailing)
            headerCell(L10n.text("Memory"), width: Col.mem, align: .trailing)
            headerCell(L10n.text("Terms"), width: Col.term, align: .trailing)
            headerCell(L10n.text("Handles"), width: Col.handles, align: .trailing)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.sm + 2)
    }

    private func numCell(_ s: String, width: CGFloat) -> some View {
        Text(s)
            .font(.system(size: 12)).monospacedDigit()
            .foregroundStyle(Theme.text2)
            .frame(width: width, alignment: .trailing)
    }

    private func row(_ stat: ProfileStat) -> some View {
        let isSel = selection == stat.effSlug
        return HStack(spacing: Theme.Space.md) {
            HStack(spacing: Theme.Space.sm) {
                StatusDot(running: stat.running, size: 7)
                BadgeDisc(stat: stat, size: 22)
                Text(stat.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(stat.running ? L10n.text("Running") : L10n.text("Stopped"))
                .font(.system(size: 12))
                .foregroundStyle(stat.running ? Theme.mint : Theme.text3)
                .frame(width: Col.status, alignment: .leading)

            numCell(stat.running ? formatCPU(stat.cpu) : "—", width: Col.cpu)
            numCell(stat.running ? formatMemoryMB(stat.mem) : "—", width: Col.mem)
            numCell(stat.running ? "\(stat.ptys)" : "—", width: Col.term)
            numCell(stat.running ? "\(stat.ptmx)/\(stat.ptmxMax)" : "—", width: Col.handles)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, 9)
        .background(
            Rectangle()
                .fill(isSel ? Theme.accent.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture { selection = stat.effSlug }
        .contextMenu {
            if stat.running {
                Button(L10n.text("Show Window")) { onShowWindow(stat.effSlug) }
            } else {
                Button(L10n.text("Open")) { onOpen(stat.effSlug) }
            }
            Button(L10n.text("Sign in with this account")) { onCardAction(.signIn, stat.effSlug) }
            if stat.running {
                Divider()
                Button(L10n.text("Restart")) { onCardAction(.restart, stat.effSlug) }
                Button(L10n.text("Quit")) { onCardAction(.quit, stat.effSlug) }
                Button(L10n.text("Force Quit"), role: .destructive) { onCardAction(.force, stat.effSlug) }
            }
        }
        .pointerCursor()
        .accessibilityIdentifier("list-row-\(stat.effSlug)")
    }

    @Environment(\.snapshotMode) private var snapshotMode

    private func groupLabel(_ product: Product) -> some View {
        HStack(spacing: 6) {
            Icon(product.icon, size: 11)
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(product.tint.gradient))
            Text(product.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.top, Theme.Space.md)
        .padding(.bottom, 4)
    }

    private func codexRow(_ stat: CodexStat) -> some View {
        let key = "codex:" + stat.id
        let isSel = selection == key
        return HStack(spacing: Theme.Space.md) {
            HStack(spacing: Theme.Space.sm) {
                StatusDot(running: stat.running, size: 7)
                BadgeDisc(codex: stat, size: 22)
                Text(stat.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(stat.running ? L10n.text("Running") : L10n.text("Not running"))
                .font(.system(size: 12))
                .foregroundStyle(stat.running ? Theme.mint : Theme.text3)
                .frame(width: Col.status, alignment: .leading)
            numCell(stat.running ? formatCPU(stat.cpu) : "—", width: Col.cpu)
            numCell(stat.running ? formatMemoryMB(stat.mem) : "—", width: Col.mem)
            numCell("—", width: Col.term)
            numCell("—", width: Col.handles)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, 9)
        .background(Rectangle().fill(isSel ? Theme.accent.opacity(0.14) : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { selection = key }
        .contextMenu {
            Button(stat.running ? L10n.text("Show Window") : L10n.text("Open")) { onCodexOpen(stat.id) }
        }
        .pointerCursor()
        .accessibilityIdentifier("list-row-codex-\(stat.id)")
    }

    private var rowDivider: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, Theme.Space.lg + 15 + 22)
    }

    private var rows: some View {
        VStack(spacing: 1) {
            if !codex.isEmpty { groupLabel(.claude) }
            ForEach(ordered) { stat in
                row(stat)
                if stat.id != ordered.last?.id {
                    rowDivider
                }
            }
            if !codex.isEmpty {
                groupLabel(.codex)
                ForEach(codex) { c in
                    codexRow(c)
                    if c.id != codex.last?.id { rowDivider }
                }
            }
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Theme.hairline).frame(height: 1)
            // `ImageRenderer` (the snapshot harness) proposes a nil height into a
            // `ScrollView`, collapsing its content to empty — the very blank-rows
            // bug we're fixing. So render the rows directly under the snapshot, and
            // only wrap them in a live `ScrollView` for the real, scrollable app.
            if snapshotMode {
                rows
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    rows
                }
                .scrollContentBackground(.hidden)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .groupedSurface()
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.canvas)
        .accessibilityIdentifier("profile-table")
    }
}
