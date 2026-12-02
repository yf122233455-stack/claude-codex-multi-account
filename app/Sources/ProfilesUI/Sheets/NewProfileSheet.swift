import SwiftUI
import ProfilesCore

/// The New Profile modal. A single name field with a **live identity-disc preview**:
/// as the user types, the badge color + initial update to exactly what the engine
/// will assign (`BadgePreview.slugify` → `badgeColorIndex` → `Theme.badgePalette`),
/// so the chosen color is no surprise. Pure view — `onCreate(name)` / `onCancel()`
/// closures; the scene owns the engine `create` call.
public struct NewProfileSheet: View {
    let onCreate: (String, Bool) -> Void
    let onCancel: () -> Void
    /// Snapshot-only: a fixed typed value so the golden renders a populated preview
    /// (the native `TextField` paints empty under `ImageRenderer`).
    let snapshotText: String?

    @Environment(\.snapshotMode) private var snapshotMode
    @State private var text = ""

    /// Claude Code conversations: shared with `~/.claude` (default) or the profile's own.
    @State private var shared = true

    public init(snapshotText: String? = nil,
                onCreate: @escaping (String, Bool) -> Void,
                onCancel: @escaping () -> Void) {
        self.snapshotText = snapshotText
        self.onCreate = onCreate
        self.onCancel = onCancel
    }

    /// The effective text: the fixed snapshot value, else the live field.
    private var typed: String { snapshotText ?? text }
    private var trimmed: String { typed.trimmingCharacters(in: .whitespaces) }
    private var slug: String { BadgePreview.slugify(trimmed) }
    /// Disabled until the name yields a non-empty slug (the engine would `err` otherwise).
    private var canCreate: Bool { !slug.isEmpty }

    private var previewIndex: Int { BadgePreview.badgeColorIndex(forSlug: slug) }
    private var previewColor: Color { Theme.badgeColor(for: previewIndex) }
    private var previewInitial: String { BadgePreview.initial(forName: trimmed) }

    /// Human-readable color name for the caption, in `Theme.badgePalette` order.
    private static let colorNames = ["blue", "mint", "amber", "purple", "pink", "teal"]
    /// The engine palette as hex, in the same order (BadgeDisc keys off a hex).
    private static let paletteHex = BadgePicker.paletteHex
    private var previewColorName: String { Self.colorNames[previewIndex] }
    /// "an" before a vowel-initial color name (amber), "a" otherwise.
    private var previewCaption: String {
        let color = L10n.text(previewColorName)
        if "aeiou".contains(previewColorName.first ?? "x") {
            return L10n.format("‘%@’ gets an %@ badge with %@.", trimmed, color, previewInitial)
        }
        return L10n.format("‘%@’ gets a %@ badge with %@.", trimmed, color, previewInitial)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            SheetHeader(L10n.text("New profile"), icon: .add,
                        subtitle: L10n.text("Each profile is a separate Claude Desktop with its own login. Pick a name — it gets a colored badge so you can tell its Dock icon apart."),
                        product: .claude)

            identityRow
                .padding(Theme.Space.md)
                .groupedSurface(radius: 10)

            if canCreate {
                Text(previewCaption)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text3)
            } else {
                Text(L10n.text("Use letters or numbers — they form the profile’s id."))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text3)
            }

            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                Text(L10n.text("Claude Code conversations")).eyebrow()
                StorageModeOption(selected: shared, title: L10n.text("Shared"),
                                  detail: L10n.text("claude --resume in this profile lists every Claude Code conversation on this Mac.")) { shared = true }
                StorageModeOption(selected: !shared, title: L10n.text("Separate"),
                                  detail: L10n.text("This profile's Claude Code keeps its own conversations, apart from your other accounts.")) { shared = false }
            }

            buttonRow
        }
        .padding(Theme.Space.xl)
        .frame(width: 440)
        .background(AmbientBackground())
    }

    // MARK: Identity row — live preview disc beside the name field

    private var identityRow: some View {
        HStack(spacing: Theme.Space.md) {
            previewDisc
            nameField
        }
    }

    /// The live badge preview. Drawn directly (not via `BadgeDisc`, which keys off a
    /// stored hex) so it reflects the *previewed* palette index as the user types.
    private var previewDisc: some View {
        Group {
            if canCreate {
                BadgeDisc(name: trimmed, colorHex: Self.paletteHex[previewIndex], size: 40)
            } else {
                RoundedRectangle(cornerRadius: Theme.Radius.disc * 40 / 34, style: .continuous)
                    .fill(Theme.surface3)
                    .frame(width: 40, height: 40)
                    .overlay {
                        Text("?")
                            .font(.system(size: 19, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.text3)
                    }
            }
        }
            .accessibilityIdentifier("newprofile-preview")
    }

    /// Editable name field in the live app; a static stand-in under `ImageRenderer`
    /// (the native `TextField` paints as an empty yellow box headless).
    @ViewBuilder private var nameField: some View {
        Group {
            if snapshotMode {
                Text(typed.isEmpty ? L10n.text("Profile name") : typed)
                    .font(.system(size: 14))
                    .foregroundStyle(typed.isEmpty ? Theme.text3 : Theme.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(L10n.text("Profile name"), text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.text)
                    .onSubmit { if canCreate { onCreate(trimmed, shared) } }
            }
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Theme.surface2)
        )
        .overlay(
            // Accent focus ring once the name is valid.
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(canCreate ? Theme.accent.opacity(0.6) : Theme.hairlineLit, lineWidth: canCreate ? 1.5 : 1)
        )
        .accessibilityIdentifier("newprofile-field")
    }

    // MARK: Buttons

    private var buttonRow: some View {
        HStack(spacing: Theme.Space.sm) {
            Spacer(minLength: 0)
            Button(role: .cancel) { onCancel() } label: { Text(L10n.text("Cancel")) }
                .buttonStyle(PillButtonStyle(.neutral))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("newprofile-cancel")

            Button { if canCreate { onCreate(trimmed, shared) } } label: { Text(L10n.text("Create Profile")) }
                .buttonStyle(PillButtonStyle(.prominentCoral))
                .keyboardShortcut(.defaultAction)
                .disabled(!canCreate)
                .accessibilityIdentifier("newprofile-create")
        }
    }
}
