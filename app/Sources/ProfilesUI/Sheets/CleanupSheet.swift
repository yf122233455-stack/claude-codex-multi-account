import SwiftUI
import ProfilesCore

/// A bulk maintenance action this sheet can request. The scene maps each to the
/// matching engine verb (`quitall` / `cleanall` / `killswitch`).
public enum CleanupAction: Equatable, Sendable {
    case quitAll        // engine quitall — graceful TERM to every running profile (default untouched)
    case cleanAll       // engine cleanall — clear caches on every STOPPED profile
    case emergencyStop  // engine killswitch — SIGKILL every Claude tree, default included
}

/// The Cleanup modal — three bulk actions. Quit All and Clear Caches fire on tap;
/// **Emergency Stop is 2-step (arm → confirm)** and rendered in desaturated red
/// (never coral) since it force-quits everything including the default instance.
/// Pure view: `onAction(CleanupAction)`; the scene performs the engine call.
public struct CleanupSheet: View {
    let onAction: (CleanupAction) -> Void
    let onClose: () -> Void
    /// Snapshot-only: render the Emergency Stop row in its armed ("Confirm" / red) state.
    let snapshotEmergencyArmed: Bool

    @Environment(\.snapshotMode) private var snapshotMode
    @State private var emergencyArmed = false

    public init(snapshotEmergencyArmed: Bool = false,
                onAction: @escaping (CleanupAction) -> Void,
                onClose: @escaping () -> Void) {
        self.snapshotEmergencyArmed = snapshotEmergencyArmed
        self.onAction = onAction
        self.onClose = onClose
    }

    /// Desaturated red — deliberately NOT the brand coral (matches `RemoveProfile`).
    private static let dangerRed = Color(nsColor: .systemRed)
    private var isArmed: Bool { snapshotEmergencyArmed || emergencyArmed }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            SheetHeader(L10n.text("Cleanup"), icon: .broom,
                        subtitle: L10n.text("Bulk maintenance across all profiles. None of these touch your data or sign-ins."),
                        tint: Theme.memLine)

            FormGroup {
                quitAllRow
                FormDivider()
                cleanAllRow
            }
            emergencyRow

            HStack {
                Spacer(minLength: 0)
                Button { onClose() } label: { Text(L10n.text("Done")) }
                    .buttonStyle(PillButtonStyle(.neutral))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("cleanup-done")
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 460)
        .background(AmbientBackground())
    }

    // MARK: Rows

    private var quitAllRow: some View {
        actionRow(
            icon: .power,
            title: L10n.text("Quit All Profiles"),
            sub: L10n.text("Gracefully quits every running profile. The default Claude keeps running."),
            actionLabel: L10n.text("Quit All"),
            kind: .neutral,
            id: "cleanup-quitall"
        ) { onAction(.quitAll) }
    }

    private var cleanAllRow: some View {
        actionRow(
            icon: .broom,
            title: L10n.text("Clear Caches on Stopped"),
            sub: L10n.text("Frees disk by clearing regenerable caches on stopped profiles. Running profiles are skipped."),
            actionLabel: L10n.text("Clear Caches"),
            kind: .neutral,
            id: "cleanup-cleanall"
        ) { onAction(.cleanAll) }
    }

    /// A generic bordered action row (Quit All / Clear Caches). The Emergency row is
    /// separate because it's 2-step + danger-styled.
    private func actionRow(icon: RIcon, title: String, sub: String, actionLabel: String,
                           kind: PillButtonStyle.Kind, id: String,
                           perform: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            Icon(icon, size: 16)
                .foregroundStyle(Theme.text2)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text)
                Text(sub)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.sm)
            Button { perform() } label: { Text(actionLabel) }
                .buttonStyle(PillButtonStyle(kind))
                .accessibilityIdentifier(id)
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Emergency Stop (desaturated-red, 2-step arm → confirm)

    private var emergencyRow: some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            Icon(.warning, size: 16)
                .foregroundStyle(Self.dangerRed)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.text("Emergency Stop"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Self.dangerRed)
                Text(isArmed
                     ? L10n.text("Force-quits ALL Claude instances including the default — unsaved work in any of them is lost.")
                     : L10n.text("Force-quits all profile instances and the default. A last resort when something is wedged."))
                    .font(.system(size: 11))
                    .foregroundStyle(isArmed ? Self.dangerRed : Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Theme.Space.sm)
            emergencyButton
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Self.dangerRed.opacity(isArmed ? 0.12 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Self.dangerRed.opacity(isArmed ? 0.6 : 0.3), lineWidth: 1)
        )
    }

    private var emergencyButton: some View {
        Button {
            if isArmed {
                onAction(.emergencyStop)
                emergencyArmed = false
            } else {
                emergencyArmed = true
                guard !snapshotMode else { return }
                Task {
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                    emergencyArmed = false
                }
            }
        } label: {
            Text(isArmed ? L10n.text("Confirm Stop") : L10n.text("Emergency Stop"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isArmed ? Color.white : Self.dangerRed)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
                        .fill(isArmed ? Self.dangerRed : Self.dangerRed.opacity(0.14))
                )
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .accessibilityIdentifier("cleanup-emergency")
    }
}
