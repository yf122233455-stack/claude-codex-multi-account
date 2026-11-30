import SwiftUI

/// One Codex account tile: the stock installation or a named login.
public struct CodexTile: Identifiable, Sendable, Equatable {
    /// `CodexTile.stockID` for the stock installation, else the account's UUID string.
    public let id: String
    public let name: String
    /// Whether this account's ChatGPT/Codex desktop is the one running now.
    public let active: Bool

    public static let stockID = "stock"
    public var isStock: Bool { id == Self.stockID }

    public init(id: String, name: String, active: Bool) {
        self.id = id
        self.name = name
        self.active = active
    }
}

/// A remembered Codex project folder (path is the id).
public struct CodexProjectItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public init(path: String, name: String) {
        self.id = path
        self.name = name
    }
}

/// Everything the Codex section renders. Pure data, so the section snapshots.
public struct CodexSectionModel: Sendable, Equatable {
    public var tiles: [CodexTile]
    public var projects: [CodexProjectItem]
    public var switching: Bool
    public var error: String?

    public init(tiles: [CodexTile], projects: [CodexProjectItem] = [], switching: Bool = false, error: String? = nil) {
        self.tiles = tiles
        self.projects = projects
        self.switching = switching
        self.error = error
    }

    public var anyActive: Bool { tiles.contains { $0.active } }
}

/// The section's intents. The scene performs them (the view never touches Codex).
public struct CodexSectionActions {
    public var open: (String) -> Void
    public var add: (String) -> Bool
    public var openProject: (String) -> Void
    public var chooseFolder: () -> Void
    public var dismissError: () -> Void

    public init(open: @escaping (String) -> Void = { _ in },
                add: @escaping (String) -> Bool = { _ in true },
                openProject: @escaping (String) -> Void = { _ in },
                chooseFolder: @escaping () -> Void = {},
                dismissError: @escaping () -> Void = {}) {
        self.open = open
        self.add = add
        self.openProject = openProject
        self.chooseFolder = chooseFolder
        self.dismissError = dismissError
    }
}

/// The Codex (ChatGPT desktop) account switcher, as a first-class section of the
/// main window: one tile per account with a one-click Open / Switch, an inline
/// Add Account tile, and the project-folder opener in the section header.
public struct CodexSection: View {
    let model: CodexSectionModel
    let actions: CodexSectionActions
    /// Snapshot-only: text shown in the add field (native TextField paints empty headless).
    let snapshotNewName: String?

    @Environment(\.snapshotMode) private var snapshotMode
    @State private var newName = ""

    public static let tint = Color(nsColor: .systemIndigo)

    public init(model: CodexSectionModel, actions: CodexSectionActions = CodexSectionActions(),
                snapshotNewName: String? = nil) {
        self.model = model
        self.actions = actions
        self.snapshotNewName = snapshotNewName
    }

    private let columns = [GridItem(.adaptive(minimum: 300, maximum: 420), spacing: Theme.Space.md)]

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.md) {
            header
            if let error = model.error {
                errorBanner(error)
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.md) {
                ForEach(model.tiles) { tile($0) }
                addTile
            }
        }
        .accessibilityIdentifier("codex-section")
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Theme.Space.sm) {
            Icon(.user, size: 15)
                .foregroundStyle(Self.tint)
            Text("Codex")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text(L10n.text("ChatGPT desktop accounts"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
            if model.switching {
                if snapshotMode {
                    Text(L10n.text("Switching Codex account…"))
                        .font(.system(size: 11)).foregroundStyle(Theme.text2)
                } else {
                    ProgressView().controlSize(.small)
                    Text(L10n.text("Switching Codex account…"))
                        .font(.system(size: 11)).foregroundStyle(Theme.text2)
                }
            }
            Spacer(minLength: Theme.Space.sm)
            projectMenu
        }
    }

    private var projectLabel: some View {
        HStack(spacing: 5) {
            Icon(.terminal, size: 13)
            Text(L10n.text("Open Project Folder"))
            Icon(.chevronDown, size: 9, weight: 1.3)
        }
    }

    @ViewBuilder private var projectMenu: some View {
        if snapshotMode {
            Button {} label: { projectLabel }
                .buttonStyle(PillButtonStyle(.neutral, compact: true))
        } else {
            Menu {
                ForEach(model.projects) { project in
                    Button(project.name) { actions.openProject(project.id) }
                }
                if !model.projects.isEmpty { Divider() }
                Button(L10n.text("Choose Another Folder…")) { actions.chooseFolder() }
            } label: {
                Label { Text(L10n.text("Open Project Folder")) } icon: {
                    Image(nsImage: RIcon.terminal.templateImage(size: 14))
                }
                .labelStyle(.titleAndIcon)
            }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .controlSize(.small)
            .fixedSize()
            .disabled(model.switching || !model.anyActive)
            .help(model.anyActive ? L10n.text("Open Project Folder")
                                  : L10n.text("Open one Codex account before opening a project folder."))
            .accessibilityIdentifier("codex-open-project-folder")
        }
    }

    // MARK: Tiles

    private func tile(_ t: CodexTile) -> some View {
        HStack(spacing: Theme.Space.md) {
            avatar(t)
            VStack(alignment: .leading, spacing: 3) {
                Text(t.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    StatusDot(running: t.active, size: 6)
                    Text(t.active ? L10n.text("Open now") : (t.isStock ? L10n.text("Default login") : L10n.text("Separate login")))
                        .font(.system(size: 11))
                        .foregroundStyle(t.active ? Theme.mint : Theme.text2)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Theme.Space.sm)
            Button {
                actions.open(t.id)
            } label: {
                HStack(spacing: 4) {
                    Icon(t.active ? .window : (model.anyActive ? .restart : .play), size: 12)
                    Text(t.active ? L10n.text("Show") : (model.anyActive ? L10n.text("Switch") : L10n.text("Open")))
                }
            }
            .buttonStyle(PillButtonStyle(t.active ? .neutral : .mint, compact: true))
            .disabled(model.switching)
            .help(model.anyActive && !t.active
                  ? L10n.text("Switching reopens the desktop app. Your local chats and project folders stay available.")
                  : "")
            .accessibilityIdentifier("codex-open-\(t.id)")
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .groupedSurface()
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(t.active ? Self.tint.opacity(0.55) : .clear, lineWidth: 1.5)
        )
    }

    private func avatar(_ t: CodexTile) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Group {
            if t.isStock {
                Icon(.desktop, size: 18)
                    .foregroundStyle(Theme.text2)
                    .frame(width: 36, height: 36)
                    .background(shape.fill(Theme.surface2))
                    .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 1))
            } else {
                Text(t.name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "C")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(shape.fill(Self.tint.gradient))
            }
        }
    }

    // MARK: Add tile

    private var trimmedName: String {
        (snapshotNewName ?? newName).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func submit() {
        guard !trimmedName.isEmpty else { return }
        if actions.add(trimmedName) { newName = "" }
    }

    private var addTile: some View {
        HStack(spacing: Theme.Space.sm) {
            Icon(.add, size: 16)
                .foregroundStyle(Theme.text2)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Theme.hairlineLit, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                )
            Group {
                if snapshotMode {
                    Text(snapshotNewName ?? L10n.text("Account name"))
                        .foregroundStyle(snapshotNewName == nil ? Theme.text3 : Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField(L10n.text("Account name"), text: $newName)
                        .textFieldStyle(.plain)
                        .onSubmit(submit)
                        .accessibilityIdentifier("codex-account-name")
                }
            }
            .font(.system(size: 13))
            Button(L10n.text("Add Account"), action: submit)
                .buttonStyle(PillButtonStyle(.neutral, compact: true))
                .disabled(trimmedName.isEmpty || model.switching)
                .accessibilityIdentifier("codex-add-account")
        }
        .padding(Theme.Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.surface1.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .strokeBorder(Theme.hairlineLit, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }

    // MARK: Error

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.sm) {
            Icon(.warning, size: 14)
                .foregroundStyle(Theme.amber)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { actions.dismissError() } label: { Icon(.close, size: 14) }
                .buttonStyle(IconButtonStyle())
                .accessibilityIdentifier("codex-error-dismiss")
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, Theme.Space.sm)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.amber.opacity(0.1)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.amber.opacity(0.35), lineWidth: 1))
    }
}
