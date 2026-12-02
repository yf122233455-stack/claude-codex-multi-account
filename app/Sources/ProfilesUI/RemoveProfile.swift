import SwiftUI
import ProfilesCore

/// The stopped-profile destructive remove. A quiet muted text button at the very
/// bottom that expands to a `TextField` where the user types the **account's own
/// name** (not "DELETE" — guards the work/work2 prefix hazard). The "Remove
/// Permanently" button stays disabled until the typed text exactly matches `name`,
/// then renders desaturated red (never coral). Absent on the default instance.
public struct RemoveProfile: View {
    let name: String
    let onRemove: () -> Void
    /// Snapshot-only: render expanded with the field pre-filled to `name`.
    let snapshotExpanded: Bool

    public init(name: String, snapshotExpanded: Bool = false, onRemove: @escaping () -> Void) {
        self.name = name
        self.snapshotExpanded = snapshotExpanded
        self.onRemove = onRemove
    }

    /// Desaturated red — deliberately NOT the brand coral, so destructive never
    /// borrows the accent's affordance.
    private static let dangerRed = Color(nsColor: .systemRed)

    @Environment(\.snapshotMode) private var snapshotMode
    @State private var expanded = false
    @State private var typed = ""

    private var isExpanded: Bool { snapshotExpanded || expanded }
    private var effectiveTyped: String { snapshotExpanded ? name : typed }
    private var matches: Bool { effectiveTyped == name }

    public var body: some View {
        if isExpanded {
            expandedForm
        } else {
            Button {
                expanded = true
            } label: {
                IconTitle(L10n.text("Remove Profile…"), .trash)
            }
            .buttonStyle(PillButtonStyle(.destructive))
            .accessibilityIdentifier("inspector-remove-disclose")
        }
    }

    private var expandedForm: some View {
        VStack(alignment: .leading, spacing: Theme.Space.sm) {
            SectionHeader(L10n.text("Remove Profile…"), icon: .trash)
            Text(L10n.text("Type the profile's name to remove it (Tab fills it in)"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)

            nameField

            HStack(spacing: Theme.Space.sm) {
                Button {
                    if matches { onRemove() }
                } label: {
                    Text(L10n.text("Remove Permanently"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(matches ? Color.white : Theme.text3)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
                                .fill(matches ? Self.dangerRed : Theme.surface3)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!matches)
                .pointerCursor()
                .accessibilityIdentifier("inspector-remove-confirm")

                Button {
                    expanded = false
                    typed = ""
                } label: {
                    Text(L10n.text("Cancel"))
                }
                .buttonStyle(PillButtonStyle(.neutral))
                .accessibilityIdentifier("inspector-remove-cancel")
            }

            Text(L10n.text("This permanently deletes the profile and its data — it can't be undone."))
                .font(.system(size: 11))
                .foregroundStyle(Theme.text3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.Space.lg)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Self.dangerRed.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(Self.dangerRed.opacity(0.3), lineWidth: 1)
        )
    }

    /// The name-entry control. In the live app this is an editable `TextField`; in
    /// `snapshotMode` it's a static stand-in (the native field paints as an empty
    /// yellow box under `ImageRenderer`, so the golden draws the text directly).
    @ViewBuilder private var nameField: some View {
        Group {
            if snapshotMode {
                Text(snapshotExpanded ? name : "")
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // Tab fills in the name (the placeholder). Removing still takes a
                // separate click on "Remove Permanently", so it stays two steps.
                TabCompletingField(text: $typed, placeholder: name, completion: name)
                    .frame(height: 18)
            }
        }
        .padding(.horizontal, Theme.Space.sm)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Theme.surface1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Theme.hairlineLit, lineWidth: 1)
        )
        .accessibilityIdentifier("inspector-remove-field")
    }
}
