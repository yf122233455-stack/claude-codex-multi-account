import SwiftUI
import ProfilesCore

/// Per-card render input: the stat, its rolling CPU/Mem series, and precomputed
/// AlertState. Deterministic — no time/env reads, so it snapshots stably.
public struct CardModel: Identifiable {
    public let stat: ProfileStat
    public let cpu: [Double]
    public let mem: [Double]
    public let state: AlertState
    public var id: String { stat.effSlug }

    public init(stat: ProfileStat, cpu: [Double], mem: [Double], state: AlertState) {
        self.stat = stat
        self.cpu = cpu
        self.mem = mem
        self.state = state
    }
}

/// The dashboard overview — one page for both products: the overview title, the
/// shared instrument tiles, then the Claude and Codex sections, each with the same
/// product header and the same card anatomy. Pure and deterministic: the live
/// `DashboardView` builds the models; the snapshot harness passes fixtures.
///
/// Responsive: cards and KPI tiles are adaptive grids, and on very wide windows
/// the content is capped and centered so cards don't stretch into thin bands.
public struct DashboardContent: View {
    let profiles: [ProfileStat]
    let cards: [CardModel]
    let selection: String?
    let scrolls: Bool
    let onDetails: (String) -> Void
    let onRemote: (String) -> Void
    let onShowWindow: (String) -> Void
    let onOpen: (String) -> Void
    /// Lifecycle overflow (Restart / Quit / Force Quit) for a card, keyed by slug.
    let onCardAction: (CardAction, String) -> Void
    let onNewProfile: () -> Void
    /// The Codex account section under the Claude cards (nil hides it).
    let codex: CodexSectionModel?
    let codexActions: CodexSectionActions
    /// Which sidebar page to render.
    let page: DashboardPage
    let totalMemoryMB: Double

    /// `scrolls: false` is for snapshots — `ImageRenderer` does not lay out a
    /// `ScrollView`'s content (it renders empty).
    public init(profiles: [ProfileStat], cards: [CardModel], selection: String? = nil,
                scrolls: Bool = true, onDetails: @escaping (String) -> Void = { _ in },
                onRemote: @escaping (String) -> Void = { _ in },
                onShowWindow: @escaping (String) -> Void = { _ in },
                onOpen: @escaping (String) -> Void = { _ in },
                onCardAction: @escaping (CardAction, String) -> Void = { _, _ in },
                onNewProfile: @escaping () -> Void = {},
                codex: CodexSectionModel? = nil,
                codexActions: CodexSectionActions = CodexSectionActions(),
                page: DashboardPage = .claude,
                totalMemoryMB: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1_048_576) {
        self.page = page
        self.totalMemoryMB = totalMemoryMB
        self.profiles = profiles
        self.cards = cards
        self.selection = selection
        self.scrolls = scrolls
        self.onDetails = onDetails
        self.onRemote = onRemote
        self.onShowWindow = onShowWindow
        self.onOpen = onOpen
        self.onCardAction = onCardAction
        self.onNewProfile = onNewProfile
        self.codex = codex
        self.codexActions = codexActions
    }

    /// Widest the page content grows before centering.
    public static let maxContentWidth: CGFloat = 1360

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: Theme.Space.lg)]

    @Environment(\.claudeCLI) private var claudeCLI
    @Environment(\.claudeUsage) private var claudeUsage

    /// Profiles with a running Claude Code CLI, in dashboard order.
    private var claudeCLIProfiles: [ProfileStat] {
        profiles.filter { claudeCLI[$0.effSlug] != nil }
    }

    private var claudeSummary: String {
        L10n.format("%lld accounts · %lld running", profiles.count, profiles.filter(\.running).count)
    }

    /// Running instances get the full card; idle ones collapse into compact rows.
    private var runningCards: [CardModel] { cards.filter { $0.stat.running } }
    private var idleProfiles: [ProfileStat] { cards.filter { !$0.stat.running }.map(\.stat) }
    private var leakingNames: [String] {
        cards.filter { $0.state == .leaking && !$0.stat.isDefault }.map { $0.stat.displayName }
    }

    private var codexSummary: String {
        guard let codex else { return "" }
        return L10n.format("%lld accounts · %lld running", codex.stats.count, codex.runningCount)
    }

    @ViewBuilder private var pageBody: some View {
        switch page {
        case .overview:
            OverviewPage(profiles: profiles, codex: codex?.stats ?? [], leaking: leakingNames,
                         totalMemoryMB: totalMemoryMB,
                         onShowWindow: onShowWindow, onCodexOpen: codexActions.open,
                         onDetails: onDetails, onCodexDetails: codexActions.details)
        case .claude:
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                PageHeader("Claude", summary: claudeSummary) {
                    ActionCircle(.add, L10n.text("New Profile"), action: onNewProfile)
                        .accessibilityIdentifier("claude-new-profile")
                }
                .entrance(0, distance: 8)
                if !leakingNames.isEmpty {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.alert).frame(width: 6, height: 6)
                        Text(L10n.format("Handle leak: %@", leakingNames.joined(separator: ", ")))
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.text2)
                    }
                    .accessibilityIdentifier("fleet-leak-alert")
                }
                if !runningCards.isEmpty || !claudeCLIProfiles.isEmpty {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.lg) {
                        ForEach(Array(runningCards.enumerated()), id: \.element.id) { i, m in
                            ProfileCardView(stat: m.stat, cpu: m.cpu, mem: m.mem,
                                            state: m.state, selected: selection == m.id,
                                            onDetails: onDetails, onRemote: onRemote,
                                            onShowWindow: onShowWindow, onOpen: onOpen,
                                            onCardAction: { action in onCardAction(action, m.id) },
                                            fillsHeight: true)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                                .entrance(1 + i)
                        }
                        // Claude Code in terminals: cards of their own, beside the desktop ones.
                        ForEach(claudeCLIProfiles) { p in
                            if let session = claudeCLI[p.effSlug] {
                                CLICardView(name: p.displayName, tool: "Claude Code", session: session,
                                            quota: claudeUsage[p.effSlug]) {
                                    ClaudeCodeButton(slug: p.effSlug)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                                .entrance(1 + runningCards.count)
                            }
                        }
                    }
                }
                if profiles.allSatisfy(\.isDefault) {
                    NoProfilesHint(onNewProfile: onNewProfile)
                        .entrance(1 + runningCards.count)
                }
                if !idleProfiles.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.sm) {
                        Text(L10n.text("Not running")).eyebrow()
                        CompactList(idleProfiles) { stat in
                            ClaudeCompactRow(stat: stat, onOpen: onOpen, onRemote: onRemote, onDetails: onDetails)
                        }
                        .entrance(1 + runningCards.count)
                    }
                }
            }
        case .codex:
            VStack(alignment: .leading, spacing: Theme.Space.xl) {
                PageHeader("Codex", summary: codexSummary) {
                    if let codex {
                        ActionCircle(.folder, codex.anySharedRunning ? L10n.text("Open Project Folder")
                                                              : L10n.text("Open one Codex account before opening a project folder.")) {
                            codexActions.showProjectMenu(codex.projects)
                        }
                        .disabled(codex.switching || !codex.anySharedRunning)
                        .accessibilityIdentifier("codex-open-project-folder")
                    }
                    ActionCircle(.add, L10n.text("New Codex account")) { codexActions.add() }
                        .accessibilityIdentifier("codex-add-account")
                }
                .entrance(0, distance: 8)
                if let codex {
                    CodexSection(model: codex, actions: codexActions, columns: columns, showsHeader: false)
                }
            }
        }
    }

    private var pageView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Page switch: the new page fades + rises in while the old one fades out
            // in the SAME place (a ZStack — in a VStack the incoming page would sit
            // below the outgoing one and then jump up when it's removed).
            ZStack(alignment: .topLeading) {
                pageBody
                    .id(page)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)),
                                            removal: .opacity))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 28)
        .frame(maxWidth: Self.maxContentWidth, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: scrolls ? nil : .infinity, alignment: .top)
    }

    public var body: some View {
        Group {
            if scrolls {
                ScrollView { pageView }
            } else {
                pageView
            }
        }
        .background(AmbientBackground())
    }
}

/// The Claude page's onboarding hint while only the default Claude exists: a
/// quiet card under the default instance instead of a full-page empty state.
struct NoProfilesHint: View {
    let onNewProfile: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.md) {
            Icon(.logo, size: 22, style: .outline)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("No profiles yet"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text)
                Text(L10n.text("No profiles yet — create one to run a second Claude account."))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text2)
            }
            Spacer(minLength: Theme.Space.md)
            Button(action: onNewProfile) {
                IconLabel(L10n.text("New Profile"), icon: .add, size: 13)
            }
            .buttonStyle(PillButtonStyle(.prominentCoral))
            .accessibilityIdentifier("empty-new-profile")
        }
        .cardChrome()
        .accessibilityIdentifier("empty-state")
    }
}
