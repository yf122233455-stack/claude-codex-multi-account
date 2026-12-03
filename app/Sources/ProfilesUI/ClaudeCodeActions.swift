import SwiftUI
import ProfilesCore

/// Claude Code (CLI) actions for a Claude profile: open Terminal running
/// `claude` as that profile's account, in the home folder, a recent project, or
/// a chosen folder. Provided by the scene through the environment; nil (the
/// default, e.g. in snapshots without it) hides the button.
public struct ClaudeCodeActions {
    /// Recent project folders (path, display name), newest first.
    public var projects: [CodexProjectItem]
    public var open: (String, String?) -> Void
    public var chooseFolder: (String) -> Void
    /// Per-profile project list (a separate profile has its own); nil = `projects`.
    public var projectsFor: ((String) -> [CodexProjectItem])?
    /// Whether a profile's Claude Code shares conversations with `~/.claude`.
    public var isShared: (String) -> Bool
    /// Switch a profile shared ↔ separate; returns an error message or nil.
    public var setShared: (String, Bool) -> String?
    /// Copy a pasteable "run claude as this profile" command (nil hides the item).
    public var copyCommand: ((String) -> Void)?

    public init(projects: [CodexProjectItem], open: @escaping (String, String?) -> Void,
                chooseFolder: @escaping (String) -> Void,
                projectsFor: ((String) -> [CodexProjectItem])? = nil,
                isShared: @escaping (String) -> Bool = { _ in true },
                setShared: @escaping (String, Bool) -> String? = { _, _ in nil },
                copyCommand: ((String) -> Void)? = nil) {
        self.projects = projects
        self.open = open
        self.chooseFolder = chooseFolder
        self.projectsFor = projectsFor
        self.isShared = isShared
        self.setShared = setShared
        self.copyCommand = copyCommand
    }

    @MainActor public func showMenu(_ slug: String) {
        var items: [PopupMenuItem] = [.header(L10n.text("Claude Code in Terminal"))]
        // Near the top, so it's reachable even with a long project list.
        if let copyCommand {
            items += [.action(L10n.text("Copy Terminal Command")) { copyCommand(slug) }, .separator]
        }
        items.append(.action(L10n.text("Home Folder")) { open(slug, nil) })
        items += (projectsFor?(slug) ?? projects).map { p in .action(p.name) { open(slug, p.id) } }
        items += [.separator, .action(L10n.text("Choose Folder…")) { chooseFolder(slug) }]
        PopupMenu.show(items)
    }
}

/// Running Claude Code CLI sessions by profile slug (CPU / memory of their trees).
private struct ClaudeCLIKey: EnvironmentKey {
    static let defaultValue: [String: CLISession] = [:]
}

public extension EnvironmentValues {
    var claudeCLI: [String: CLISession] {
        get { self[ClaudeCLIKey.self] }
        set { self[ClaudeCLIKey.self] = newValue }
    }
}

/// One line for an account's terminal sessions: "● Claude Code ×2   CPU 3.1% · 210 MB".
public struct CLIUsageLine: View {
    let title: String
    let usage: CLIUsage

    public init(_ title: String, usage: CLIUsage) {
        self.title = title
        self.usage = usage
    }

    public var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Theme.mint).frame(width: 6, height: 6)
            Icon(.terminal, size: 12)
            Text(usage.sessions > 1 ? "\(title) ×\(usage.sessions)" : title)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text("CPU \(formatCPU(usage.cpu))")
            Text("·").foregroundStyle(Theme.text3)
            Text(formatMemoryMB(usage.memMB))
        }
        .font(.system(size: 11))
        .monospacedDigit()
        .foregroundStyle(Theme.text2)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.mint.opacity(0.09)))
        .help(L10n.text("Command-line sessions running in a terminal with this account"))
        .accessibilityIdentifier("cli-running")
    }

    /// "Claude Code running · 3.1% · 210 MB" for one-line rows.
    public static func summary(_ title: String, _ u: CLIUsage) -> String {
        let name = u.sessions > 1 ? "\(title) ×\(u.sessions)" : title
        return L10n.format("%@ running", name) + " · \(formatCPU(u.cpu)) · \(formatMemoryMB(u.memMB))"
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
