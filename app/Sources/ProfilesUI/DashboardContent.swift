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
                codexActions: CodexSectionActions = CodexSectionActions()) {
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

    private var claudeSummary: String {
        L10n.format("%lld accounts · %lld running", profiles.count, profiles.filter(\.running).count)
    }

    /// Running instances get the full card; idle ones collapse into compact rows.
    private var runningCards: [CardModel] { cards.filter { $0.stat.running } }
    private var idleProfiles: [ProfileStat] { cards.filter { !$0.stat.running }.map(\.stat) }
    private var leakingNames: [String] {
        cards.filter { $0.state == .leaking && !$0.stat.isDefault }.map { $0.stat.displayName }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xxl) {
            KPIStripView(profiles: profiles, codex: codex?.stats ?? [], leaking: leakingNames)
            VStack(alignment: .leading, spacing: Theme.Space.md) {
                ProductHeader(.claude, summary: claudeSummary) {
                    Button(action: onNewProfile) { IconTitle(L10n.text("New Profile"), .add) }
                        .buttonStyle(PillButtonStyle(.neutral, compact: true))
                        .accessibilityIdentifier("claude-new-profile")
                }
                if !runningCards.isEmpty {
                LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Space.lg) {
                    ForEach(runningCards) { m in
                        ProfileCardView(stat: m.stat, cpu: m.cpu, mem: m.mem,
                                        state: m.state, selected: selection == m.id,
                                        onDetails: onDetails, onRemote: onRemote,
                                        onShowWindow: onShowWindow, onOpen: onOpen,
                                        onCardAction: { action in onCardAction(action, m.id) },
                                        fillsHeight: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                }
                }
                if !idleProfiles.isEmpty {
                    CompactList(idleProfiles) { stat in
                        ClaudeCompactRow(stat: stat, onOpen: onOpen, onRemote: onRemote, onDetails: onDetails)
                    }
                }
            }
            if let codex {
                CodexSection(model: codex, actions: codexActions, columns: columns)
            }
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.xxl)
        .frame(maxWidth: Self.maxContentWidth, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: scrolls ? nil : .infinity, alignment: .top)
    }

    public var body: some View {
        Group {
            if scrolls {
                ScrollView { page }
            } else {
                page
            }
        }
        .background(Theme.canvas)
    }
}
