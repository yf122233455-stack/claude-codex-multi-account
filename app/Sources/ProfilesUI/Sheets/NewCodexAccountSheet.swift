import SwiftUI
import ProfilesCore

/// New Codex account — the Codex twin of `NewProfileSheet`: a name field with a
/// live avatar preview. `onCreate` returns an error message, or nil on success.
public struct NewCodexAccountSheet: View {
    let onCreate: (String) -> String?
    let onCancel: () -> Void
    let snapshotText: String?

    @Environment(\.snapshotMode) private var snapshotMode
    @State private var text = ""
    @State private var error: String?

    public init(snapshotText: String? = nil, onCreate: @escaping (String) -> String?, onCancel: @escaping () -> Void) {
        self.snapshotText = snapshotText
        self.onCreate = onCreate
        self.onCancel = onCancel
    }

    private var trimmed: String { (snapshotText ?? text).trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canCreate: Bool { !trimmed.isEmpty }

    private func create() {
        guard canCreate else { return }
        error = onCreate(trimmed)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            SheetHeader(L10n.text("New Codex account"), icon: .terminal,
                        subtitle: L10n.text("Each account signs in to ChatGPT separately the first time you open it. Chats and project folders are shared between accounts."),
                        tint: Product.codex.tint)

            HStack(spacing: Theme.Space.md) {
                if canCreate {
                    BadgeDisc(codex: CodexStat(id: "new-" + trimmed, name: trimmed, running: false), size: 40)
                } else {
                    RoundedRectangle(cornerRadius: Theme.Radius.disc * 40 / 34, style: .continuous)
                        .fill(Theme.surface3)
                        .frame(width: 40, height: 40)
                        .overlay { Text("?").font(.system(size: 19, weight: .semibold, design: .rounded)).foregroundStyle(Theme.text3) }
                }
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
        .background(Theme.canvas)
    }
}
