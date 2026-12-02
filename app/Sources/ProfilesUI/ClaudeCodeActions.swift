import SwiftUI

/// Claude Code (CLI) actions for a Claude profile: open Terminal running
/// `claude` as that profile's account, in the home folder, a recent project, or
/// a chosen folder. Provided by the scene through the environment; nil (the
/// default, e.g. in snapshots without it) hides the button.
public struct ClaudeCodeActions {
    /// Recent project folders (path, display name), newest first.
    public var projects: [CodexProjectItem]
    public var open: (String, String?) -> Void
    public var chooseFolder: (String) -> Void

    public init(projects: [CodexProjectItem], open: @escaping (String, String?) -> Void,
                chooseFolder: @escaping (String) -> Void) {
        self.projects = projects
        self.open = open
        self.chooseFolder = chooseFolder
    }

    @MainActor public func showMenu(_ slug: String) {
        var items: [PopupMenuItem] = [.header(L10n.text("Claude Code in Terminal")),
                                      .action(L10n.text("Home Folder")) { open(slug, nil) }]
        items += projects.map { p in .action(p.name) { open(slug, p.id) } }
        items += [.separator, .action(L10n.text("Choose Folder…")) { chooseFolder(slug) }]
        PopupMenu.show(items)
    }
}

private struct ClaudeCodeActionsKey: EnvironmentKey {
    static let defaultValue: ClaudeCodeActions? = nil
}

public extension EnvironmentValues {
    var claudeCode: ClaudeCodeActions? {
        get { self[ClaudeCodeActionsKey.self] }
        set { self[ClaudeCodeActionsKey.self] = newValue }
    }
}

/// The round "Claude Code" action for a profile (hidden when no actions are provided).
public struct ClaudeCodeButton: View {
    let slug: String
    @Environment(\.claudeCode) private var actions

    public init(slug: String) { self.slug = slug }

    public var body: some View {
        if let actions {
            ActionCircle(.terminal, L10n.text("Open Claude Code as this account in Terminal")) {
                actions.showMenu(slug)
            }
            .accessibilityIdentifier("claude-code-\(slug)")
        }
    }
}
