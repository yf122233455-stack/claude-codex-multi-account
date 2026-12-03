import SwiftUI

/// An account the user can rename from its detail page.
public struct RenameTarget: Sendable, Equatable {
    public enum Product: Sendable { case claude, codex }
    public let product: Product
    /// Profile slug (Claude) or tile id (Codex).
    public let id: String
    public let name: String

    public init(product: Product, id: String, name: String) {
        self.product = product
        self.id = id
        self.name = name
    }
}

/// The scene's rename action (shows the dialog and performs it). Nil hides the button.
private struct RenameAccountKey: EnvironmentKey {
    static let defaultValue: ((RenameTarget) -> Void)? = nil
}

public extension EnvironmentValues {
    var renameAccount: ((RenameTarget) -> Void)? {
        get { self[RenameAccountKey.self] }
        set { self[RenameAccountKey.self] = newValue }
    }
}

/// A quiet "Rename" text button for a detail page header.
public struct RenameButton: View {
    let target: RenameTarget
    @Environment(\.renameAccount) private var rename

    public init(_ target: RenameTarget) { self.target = target }

    public var body: some View {
        if let rename {
            Button(L10n.text("Rename")) { rename(target) }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.text2)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(Theme.surface3))
                .pointerCursor()
                .accessibilityIdentifier("rename-\(target.id)")
        }
    }
}
