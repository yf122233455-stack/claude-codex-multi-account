import SwiftUI
import ProfilesCore

/// The pages the sidebar switches between.
public enum DashboardPage: String, CaseIterable, Identifiable, Sendable {
    case overview, claude, codex
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overview: return L10n.text("Overview")
        case .claude: return "Claude"
        case .codex: return "Codex"
        }
    }

    public var icon: RIcon {
        switch self {
        case .overview: return .grid
        case .claude: return .logo
        case .codex: return .terminal
        }
    }
}

/// The quiet left sidebar: app name, a MENU group (Overview / Claude / Codex,
/// each with its running count and an alert dot when something needs a look),
/// and the maintenance items (Cleanup / Settings) pinned to the bottom.
/// Pure — the scene owns the selection and performs the actions.
public struct SidebarView: View {
    @Binding var page: DashboardPage
    let claudeRunning: Int
    let codexRunning: Int
    /// A Claude profile is leaking handles → a red dot on the Claude item.
    let claudeAlert: Bool
    let onCleanup: () -> Void
    let onSettings: () -> Void
    /// The already-selected item was clicked again (e.g. to leave a detail page).
    let onReselect: () -> Void

    /// The active-item highlight is one shared shape that slides between items.
    @Namespace private var highlight

    public init(page: Binding<DashboardPage>, claudeRunning: Int, codexRunning: Int,
                claudeAlert: Bool = false, onCleanup: @escaping () -> Void = {},
                onSettings: @escaping () -> Void = {}, onReselect: @escaping () -> Void = {}) {
        self._page = page
        self.claudeRunning = claudeRunning
        self.codexRunning = codexRunning
        self.claudeAlert = claudeAlert
        self.onCleanup = onCleanup
        self.onSettings = onSettings
        self.onReselect = onReselect
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Profiles")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [Theme.accent, Theme.secondary],
                                                startPoint: .leading, endPoint: .trailing))
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 22)

            Text(L10n.text("Menu")).eyebrow()
                .padding(.horizontal, 18)
                .padding(.bottom, 8)

            VStack(spacing: 2) {
                item(.overview, trailing: nil, alert: false)
                item(.claude, trailing: claudeRunning, alert: claudeAlert)
                item(.codex, trailing: codexRunning, alert: false)
            }
            .padding(.horizontal, 8)

            Spacer(minLength: 16)

            Rectangle().fill(Theme.hairline).frame(height: 1)
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
            VStack(spacing: 2) {
                plainItem(.broom, L10n.text("Cleanup"), id: "sidebar-cleanup", action: onCleanup)
                plainItem(.settings, L10n.text("Settings"), id: "sidebar-settings", action: onSettings)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(
            ZStack {
                Theme.sidebar
                RadialGradient(colors: [Theme.glowA.opacity(0.14), .clear],
                               center: UnitPoint(x: 0.1, y: 0.0), startRadius: 0, endRadius: 320)
            }
            .ignoresSafeArea()
        )
        .accessibilityIdentifier("sidebar")
    }

    private func item(_ p: DashboardPage, trailing: Int?, alert: Bool) -> some View {
        let selected = page == p
        return Button {
            if selected { onReselect() } else {
                withAnimation(Motion.expoOut(0.55)) { page = p }
            }
        } label: {
            HStack(spacing: 10) {
                Icon(p.icon, size: 16, style: .outline)
                    .foregroundStyle(selected ? Theme.accent : Theme.text2)
                Text(p.title)
                    .font(.system(size: 13, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? Theme.text : Theme.text2)
                Spacer(minLength: 4)
                if alert {
                    Circle().fill(Theme.alert).frame(width: 6, height: 6)
                }
                if let trailing, trailing > 0 {
                    Text("\(trailing)")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text3)
                }
                if selected {
                    Icon(.chevronRight, size: 10, weight: 1.2, style: .outline)
                        .foregroundStyle(Theme.text3)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [Theme.accent.opacity(0.18), Theme.accent.opacity(0.06)],
                                             startPoint: .leading, endPoint: .trailing))
                        .matchedGeometryEffect(id: "sidebar-highlight", in: highlight)
                }
            }
            .overlay(alignment: .leading) {
                if selected {
                    Capsule().fill(Theme.accent).frame(width: 3, height: 16).offset(x: -8)
                        .shadow(color: Theme.accent.opacity(0.7), radius: 4)
                        .matchedGeometryEffect(id: "sidebar-bar", in: highlight)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .accessibilityIdentifier("sidebar-\(p.rawValue)")
    }

    private func plainItem(_ icon: RIcon, _ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Icon(icon, size: 16, style: .outline)
                Text(title).font(.system(size: 13))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.text2)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerCursor()
        .accessibilityIdentifier(id)
    }
}

/// A page title block: large light title, a one-line summary, trailing actions.
public struct PageHeader<Trailing: View>: View {
    let title: String
    let summary: String?
    let trailing: Trailing

    public init(_ title: String, summary: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.summary = summary
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Theme.text)
                if let summary {
                    Text(summary)
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text3)
                }
            }
            Spacer(minLength: Theme.Space.md)
            HStack(spacing: Theme.Space.sm) { trailing }
        }
    }
}
