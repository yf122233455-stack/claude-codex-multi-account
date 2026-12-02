import SwiftUI
import ProfilesCore

/// New Codex account — the Codex twin of `NewProfileSheet`: a name field with a
/// live avatar preview. `onCreate` returns an error message, or nil on success.
public struct NewCodexAccountSheet: View {
    /// (name, shared) → error message, or nil on success.
    let onCreate: (String, Bool) -> String?
    let onCancel: () -> Void
    let snapshotText: String?

    @Environment(\.snapshotMode) private var snapshotMode
    @State private var text = ""
    @State private var error: String?
    @State private var shared = true

    public init(snapshotText: String? = nil, snapshotShared: Bool = true,
                onCreate: @escaping (String, Bool) -> String?, onCancel: @escaping () -> Void) {
        self.snapshotText = snapshotText
        self._shared = State(initialValue: snapshotShared)
        self.onCreate = onCreate
        self.onCancel = onCancel
    }

    private var trimmed: String { (snapshotText ?? text).trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canCreate: Bool { !trimmed.isEmpty }

    private func create() {
        guard canCreate else { return }
        error = onCreate(trimmed, shared)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            SheetHeader(L10n.text("New Codex account"), icon: .terminal,
                        subtitle: L10n.text("Each account signs in to ChatGPT separately the first time you open it. Choose whether it shares chats with your normal Codex or keeps its own."),
                        tint: Product.codex.tint, product: .codex)

            HStack(spacing: Theme.Space.md) {
                Group {
                    if snapshotMode {
                        Text(trimmed.isEmpty ? L10n.text("Account name") : trimmed)
                            .foregroundStyle(trimmed.isEmpty ? Theme.text3 : Theme.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        TextField(L10n.text("Account name"), text: $text)
                            .textFieldStyle(.plain)
                            .onSubmit(create)
                            .accessibilityIdentifier("codex-new-name")
                    }
                }
                .font(.system(size: 14))
                .padding(.horizontal, Theme.Space.md)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.surface2))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(canCreate ? Product.codex.tint.opacity(0.6) : Theme.hairlineLit, lineWidth: canCreate ? 1.5 : 1)
                )
            }
            .padding(Theme.Space.md)
            .groupedSurface(radius: 10)

            VStack(spacing: Theme.Space.sm) {
                modeOption(shared: true, title: L10n.text("Shared"),
                           detail: L10n.text("Uses the same chats, project folders, AGENTS.md and skills as your normal Codex. Opening it switches out the other shared account."))
                modeOption(shared: false, title: L10n.text("Separate"),
                           detail: L10n.text("Its own chats, project folders, AGENTS.md and skills. Can run at the same time as your other Codex accounts."))
            }

            if let error {
                HStack(spacing: 6) {
                    Icon(.warning, size: 13)
                    Text(error)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.amber)
            }

            HStack(spacing: Theme.Space.sm) {
                Spacer(minLength: 0)
                Button(role: .cancel) { onCancel() } label: { Text(L10n.text("Cancel")) }
                    .buttonStyle(PillButtonStyle(.neutral))
                    .keyboardShortcut(.cancelAction)
                Button(action: create) { Text(L10n.text("Add Account")) }
                    .buttonStyle(PillButtonStyle(.prominentCoral))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canCreate)
                    .accessibilityIdentifier("codex-new-create")
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 440)
        .background(AmbientBackground())
    }

    private func modeOption(shared value: Bool, title: String, detail: String) -> some View {
        StorageModeOption(selected: shared == value, title: title, detail: detail) { shared = value }
    }
}

/// One choice in a "shared or separate" picker: a radio dot, a title and a line
/// of detail, on a glass panel that tints when selected.
public struct StorageModeOption: View {
    let selected: Bool
    let title: String
    let detail: String
    let action: () -> Void

    public init(selected: Bool, title: String, detail: String, action: @escaping () -> Void) {
        self.selected = selected
        self.title = title
        self.detail = detail
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Theme.Space.md) {
                Circle()
                    .strokeBorder(selected ? Theme.accent : Theme.hairlineLit, lineWidth: selected ? 5 : 1.5)
                    .frame(width: 16, height: 16)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(Theme.Space.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GlassPanel(radius: 10, tint: selected ? Theme.accent : nil))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? Theme.accent.opacity(0.5) : .clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }
}
