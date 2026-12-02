import SwiftUI
import ProfilesCore

/// The Settings modal — the two opt-in automation knobs (three pickers), wired to
/// `getconfig`/`setconfig`. Pure view: takes the loaded `ProfileConfig` and an
/// `onChange(key, value)` sink; the scene performs `store.setConfig`.
///
/// Each picker maps an option to the engine's integer value; the picker's selection
/// reflects the current config (the nearest option, so an out-of-band value still
/// shows). Two rules carry amber ⚠ footgun notes (the spec's caution).
///
/// **Snapshot caveat:** native `Form`/`Picker` paint empty under `ImageRenderer`,
/// so in `snapshotMode` the rows render as a hand-built static stand-in (the chosen
/// option shown as a pill). The live app keeps the real `Form`/`Picker`.
public struct SettingsSheet: View {
    let config: ProfileConfig
    let onChange: (String, Int) -> Void
    let onClose: () -> Void
    /// Sign-in link routing (the `claude://` router). nil hides the section, which
    /// keeps the settings golden unchanged.
    let routing: Bool?
    let onRoutingChange: (Bool) -> Void
    /// Shared memory library (MCP) on/off. nil hides the section.
    let sharedMemory: Bool?
    let onSharedMemoryChange: (Bool) -> Void
    let onOpenMemoryFolder: () -> Void

    @Bindable private var languageSettings = LanguageSettings.shared
    @Environment(\.snapshotMode) private var snapshotMode

    public init(config: ProfileConfig,
                routing: Bool? = nil,
                onRoutingChange: @escaping (Bool) -> Void = { _ in },
                sharedMemory: Bool? = nil,
                onSharedMemoryChange: @escaping (Bool) -> Void = { _ in },
                onOpenMemoryFolder: @escaping () -> Void = {},
                onChange: @escaping (String, Int) -> Void,
                onClose: @escaping () -> Void) {
        self.sharedMemory = sharedMemory
        self.onSharedMemoryChange = onSharedMemoryChange
        self.onOpenMemoryFolder = onOpenMemoryFolder
        self.config = config
        self.routing = routing
        self.onRoutingChange = onRoutingChange
        self.onChange = onChange
        self.onClose = onClose
    }

    // MARK: Option model

    /// One picker option: a label + the engine integer it persists.
    struct Option: Hashable { let label: String; let value: Int }

    /// One automation rule: its key, title, options, and an optional amber footgun note.
    struct Rule {
        let key: ProfileConfig.Key
        let title: String
        let options: [Option]
        let warning: String?
    }

    private static let cleanRule = Rule(
        key: .autoCleanThresholdMB,
        title: "Auto-clean stopped profiles",
        options: [
            Option(label: "Off", value: 0),
            Option(label: "Over 500 MB", value: 500),
            Option(label: "Over 1 GB", value: 1024),
            Option(label: "Over 2 GB", value: 2048),
            Option(label: "Over 5 GB", value: 5120),
        ],
        warning: nil)

    private static let closeRule = Rule(
        key: .autoCloseIdleMin,
        title: "Auto-close idle terminals",
        options: [
            Option(label: "Off", value: 0),
            Option(label: "After 30 min", value: 30),
            Option(label: "After 1 hour", value: 60),
            Option(label: "After 2 hours", value: 120),
            Option(label: "After 4 hours", value: 240),
        ],
        warning: "Long silent tasks can look idle — a quiet build or a paused prompt may be closed.")

    private static let restartRule = Rule(
        key: .autoRestartLeakAt,
        title: "Auto-restart on handle leak",
        options: [
            Option(label: "Off", value: 0),
            Option(label: "At 150 handles", value: 150),
            Option(label: "At 250 handles", value: 250),
            Option(label: "At 350 handles", value: 350),
        ],
        warning: "Restarting closes that profile’s windows and terminals. The default instance is never auto-restarted.")

    private var rules: [Rule] { [Self.cleanRule, Self.closeRule, Self.restartRule] }

    @AppStorage(AppearanceChoice.defaultsKey) private var appearanceRaw = AppearanceChoice.system.rawValue
    @AppStorage(Theme.Palette.defaultsKey) private var paletteRaw = Theme.Palette.ember.rawValue

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            SheetHeader(L10n.text("Settings"), icon: .settings, tint: Color(nsColor: .systemGray))

            // The groups scroll inside a bounded area so the sheet always fits the
            // window (title and Done stay put). Snapshots render them unscrolled.
            if snapshotMode {
                groups
            } else {
                ScrollView { groups.padding(.bottom, 2) }
                    .scrollIndicators(.automatic)
                    .frame(height: 430)
            }

            HStack {
                Spacer(minLength: 0)
                Button { onClose() } label: { Text(L10n.text("Done")) }
                    .buttonStyle(PillButtonStyle(.prominentCoral))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("settings-done")
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 480)
        .background(AmbientBackground())
    }

    private var groups: some View {
        VStack(alignment: .leading, spacing: Theme.Space.lg) {
            FormGroup(L10n.text("General")) {
                row(L10n.text("Display Language")) { languageControl }
                FormDivider()
                row(L10n.text("Appearance")) { appearanceControl }
                FormDivider()
                row(L10n.text("Theme")) { paletteControl }
            }

            FormGroup(L10n.text("Automation"),
                      footer: L10n.text("Automation rules are off by default. They only clear regenerable caches or control an instance. Your data and sign-ins are kept.")) {
                ForEach(Array(rules.enumerated()), id: \.offset) { i, rule in
                    if i > 0 { FormDivider() }
                    ruleRow(rule)
                }
            }

            if let sharedMemory {
                memorySection(sharedMemory)
            }
            if let routing {
                routingSection(routing)
            }
        }
    }

    private func row<C: View>(_ title: String, @ViewBuilder control: () -> C) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Theme.text)
            Spacer(minLength: Theme.Space.md)
            control()
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 9)
    }

    @ViewBuilder private var languageControl: some View {
        if snapshotMode {
            PopupStandIn(languageSettings.language.optionTitle)
        } else {
            Picker(L10n.text("Display Language"), selection: $languageSettings.language) {
                ForEach(DisplayLanguage.allCases, id: \.self) { language in
                    Text(language.optionTitle).tag(language)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .accessibilityIdentifier("settings-display-language")
        }
    }

    @ViewBuilder private var appearanceControl: some View {
        let current = AppearanceChoice(rawValue: appearanceRaw) ?? .system
        if snapshotMode {
            PopupStandIn(current.title)
        } else {
            Picker(L10n.text("Appearance"), selection: $appearanceRaw) {
                ForEach(AppearanceChoice.allCases) { choice in
                    Text(choice.title).tag(choice.rawValue)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .accessibilityIdentifier("settings-appearance")
        }
    }

    @ViewBuilder private var paletteControl: some View {
        let current = Theme.Palette(rawValue: paletteRaw) ?? .ember
        if snapshotMode {
            PopupStandIn(current.title)
        } else {
            Picker(L10n.text("Theme"), selection: $paletteRaw) {
                ForEach(Theme.Palette.allCases) { p in
                    Text(p.title).tag(p.rawValue)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .accessibilityIdentifier("settings-theme")
        }
    }

    // MARK: Shared memory

    private func memorySection(_ on: Bool) -> some View {
        FormGroup(L10n.text("Shared memory"),
                  footer: L10n.text("Every Claude profile gets the same local notes tool. Ask Claude in one account to \"remember\" something, and read it in another. Notes are plain files on this Mac; nothing is uploaded. Restart open Claude profiles to apply. The default Claude is never changed.")) {
            HStack {
                Text(L10n.text("Share memory between Claude accounts"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: Theme.Space.md)
                if snapshotMode {
                    Capsule()
                        .fill(on ? Theme.accent : Theme.surface3)
                        .frame(width: 32, height: 18)
                        .overlay(alignment: on ? .trailing : .leading) {
                            Circle().fill(.white).frame(width: 14, height: 14).padding(2)
                        }
                } else {
                    Toggle("", isOn: Binding(get: { on }, set: { onSharedMemoryChange($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .accessibilityIdentifier("settings-shared-memory")
                }
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.vertical, 9)
            FormDivider()
            HStack {
                Text(L10n.text("Memory folder"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: Theme.Space.md)
                Button(L10n.text("Open"), action: onOpenMemoryFolder)
                    .buttonStyle(PillButtonStyle(.neutral, compact: true))
                    .accessibilityIdentifier("settings-open-memory-folder")
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.vertical, 9)
        }
    }

    // MARK: Sign-in link routing

    private func routingSection(_ on: Bool) -> some View {
        FormGroup(L10n.text("Sign-in"),
                  footer: L10n.text("Makes Claude & Codex Multi-Account the handler for claude:// links and forwards each login to the account you chose, so you never have to close the others. Turn it off to hand the links back to Claude. Links are passed straight through and never stored.")) {
            HStack {
                Text(L10n.text("Send sign-in links to the right Claude"))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: Theme.Space.md)
                if snapshotMode {
                    Capsule()
                        .fill(on ? Theme.accent : Theme.surface3)
                        .frame(width: 32, height: 18)
                        .overlay(alignment: on ? .trailing : .leading) {
                            Circle().fill(.white).frame(width: 14, height: 14).padding(2)
                        }
                } else {
                    Toggle("", isOn: Binding(get: { on }, set: { onRoutingChange($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .accessibilityIdentifier("settings-signin-routing")
                }
            }
            .padding(.horizontal, Theme.Space.md)
            .padding(.vertical, 9)
        }
    }

    // MARK: Rules

    private func ruleRow(_ rule: Rule) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text(L10n.text(rule.title))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: Theme.Space.md)
                if snapshotMode {
                    PopupStandIn(L10n.text(selected(rule).label))
                } else {
                    Picker(L10n.text(rule.title), selection: Binding(
                        get: { selected(rule).value },
                        set: { onChange(rule.key.rawValue, $0) }
                    )) {
                        ForEach(rule.options, id: \.value) { opt in
                            Text(L10n.text(opt.label)).tag(opt.value)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                    .accessibilityIdentifier("settings-\(rule.key.rawValue)")
                }
            }
            if let warning = rule.warning {
                warningNote(warning)
            }
        }
        .padding(.horizontal, Theme.Space.md)
        .padding(.vertical, 9)
    }

    /// The selected option for a rule — exact value match, else "Off" (index 0) so an
    /// out-of-band persisted value never leaves the picker blank.
    private func selected(_ rule: Rule) -> Option {
        let v = config.value(for: rule.key)
        return rule.options.first { $0.value == v } ?? rule.options[0]
    }

    private func warningNote(_ text: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.xs) {
            Icon(.warning, size: 12)
                .foregroundStyle(Theme.amber)
            Text(L10n.text(text))
                .font(.system(size: 11))
                .foregroundStyle(Theme.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
