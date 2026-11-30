import SwiftUI

/// An explicitly-drawn, macOS-native-looking button style. AppKit's own
/// `.bordered`/`.borderedProminent` chrome does NOT render under `ImageRenderer`
/// (it paints empty boxes headless), so the app draws its buttons itself: token
/// exact, snapshot-stable, light/dark adaptive, with hover + press states live.
///
/// - `.prominentCoral` — filled accent (the one primary action in a sheet).
/// - `.mint` — accent-tinted (a card's main action: Show Window / Open).
/// - `.neutral` — a push button (secondary actions).
/// - `.destructive` — red-tinted (Delete / Force Quit confirmations).
public struct PillButtonStyle: ButtonStyle {
    public enum Kind { case mint, neutral, prominentCoral, destructive }
    let kind: Kind
    let compact: Bool

    public init(_ kind: Kind, compact: Bool = false) {
        self.kind = kind
        self.compact = compact
    }

    public func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(configuration: configuration, kind: kind, compact: compact)
    }
}

private struct PillButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let kind: PillButtonStyle.Kind
    let compact: Bool

    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    private static let red = Color(nsColor: .systemRed)

    private var pressed: Bool { configuration.isPressed }

    private var fill: Color {
        switch kind {
        case .prominentCoral:
            return Theme.accent.opacity(pressed ? 0.8 : (hovering ? 0.92 : 1.0))
        case .mint:
            return Theme.accent.opacity(pressed ? 0.24 : (hovering ? 0.17 : 0.12))
        case .destructive:
            return Self.red.opacity(pressed ? 0.24 : (hovering ? 0.17 : 0.12))
        case .neutral:
            return pressed ? Theme.surface3 : (hovering ? Theme.surface2 : Theme.surface1)
        }
    }

    private var stroke: Color {
        switch kind {
        case .neutral: return Theme.hairlineLit
        default: return .clear
        }
    }

    private var labelColor: Color {
        switch kind {
        case .prominentCoral: return .white
        case .mint: return Theme.accent
        case .destructive: return Self.red
        case .neutral: return Theme.text
        }
    }

    var body: some View {
        configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .medium))
            .foregroundStyle(labelColor)
            .lineLimit(1)
            .padding(.horizontal, compact ? 10 : 13)
            .frame(height: compact ? 24 : 28)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
                    .fill(fill)
                    .shadow(color: kind == .neutral ? Theme.shadow : .clear, radius: 0.5, y: 0.5)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 0.5)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
            .onHover { hovering = $0 }
            .animation(Motion.power2Out(0.2), value: hovering)
            .animation(Motion.backOut(0.25), value: configuration.isPressed)
            .pointerCursor()
    }
}

/// A borderless icon button (overflow menus, row actions): a glyph that gains a
/// soft rounded backdrop on hover, like toolbar items.
public struct IconButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration)
    }
}

private struct IconButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var hovering = false

    var body: some View {
        configuration.label
            .foregroundStyle(hovering ? Theme.text : Theme.text2)
            .padding(4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(configuration.isPressed ? Theme.surface3 : (hovering ? Theme.surface2 : .clear))
            )
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .pointerCursor()
    }
}

/// A text link-style button ("Details ›"): secondary text, accent on hover.
public struct LinkButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        LinkButtonBody(configuration: configuration)
    }
}

private struct LinkButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(hovering ? Theme.accent : Theme.text2)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .pointerCursor()
    }
}

/// Round icon-only action button: the primary action sits on a soft accent disc,
/// the rest on a soft gray disc; both deepen on hover / press.
public struct CircleIconButtonStyle: ButtonStyle {
    public enum Kind: Sendable { case primary, neutral, destructive }
    let kind: Kind
    let diameter: CGFloat

    public init(_ kind: Kind = .neutral, diameter: CGFloat = 30) {
        self.kind = kind
        self.diameter = diameter
    }

    public func makeBody(configuration: Configuration) -> some View {
        CircleIconBody(configuration: configuration, kind: kind, diameter: diameter)
    }
}

private struct CircleIconBody: View {
    let configuration: ButtonStyle.Configuration
    let kind: CircleIconButtonStyle.Kind
    let diameter: CGFloat

    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    private var base: Color {
        switch kind {
        case .primary: return Theme.accent
        case .destructive: return Color(nsColor: .systemRed)
        case .neutral: return Theme.text
        }
    }

    private var fillOpacity: Double {
        let rest: Double
        switch kind {
        case .primary: rest = 0.92
        case .neutral: rest = 0.06
        case .destructive: rest = 0.13
        }
        if kind == .primary { return configuration.isPressed ? 0.7 : (hovering ? 0.82 : rest) }
        if configuration.isPressed { return rest + 0.12 }
        return hovering ? rest + 0.06 : rest
    }

    private var iconColor: Color {
        switch kind {
        case .primary: return .white
        case .neutral: return Theme.text2
        case .destructive: return base
        }
    }

    var body: some View {
        configuration.label
            .foregroundStyle(iconColor)
            .frame(width: diameter, height: diameter)
            .background(
                Circle()
                    .fill(kind == .primary
                          ? AnyShapeStyle(LinearGradient(colors: [base.opacity(fillOpacity), base.opacity(fillOpacity * 0.82)],
                                                         startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(base.opacity(fillOpacity)))
                    .shadow(color: kind == .primary ? base.opacity(0.35) : .clear, radius: 5, y: 2)
            )
            .contentShape(Circle())
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.9 : (hovering && isEnabled ? 1.08 : 1))
            .onHover { hovering = $0 }
            .animation(Motion.backOut(0.35), value: hovering)
            .animation(Motion.backOut(0.25), value: configuration.isPressed)
            .pointerCursor()
    }
}

/// An action as a round icon button. The title is the hover tooltip and the
/// accessibility label; `badge` adds a small live dot (e.g. Remote session up).
public struct ActionCircle: View {
    let icon: RIcon
    let title: String
    let kind: CircleIconButtonStyle.Kind
    let badge: Bool
    let action: () -> Void

    public init(_ icon: RIcon, _ title: String, kind: CircleIconButtonStyle.Kind = .neutral,
                badge: Bool = false, action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.kind = kind
        self.badge = badge
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Icon(icon, size: 15, weight: 1.05, style: .outline)
        }
        .buttonStyle(CircleIconButtonStyle(kind))
        .overlay(alignment: .topTrailing) {
            if badge {
                Circle()
                    .fill(Theme.mint)
                    .frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(Theme.surface1, lineWidth: 1.5))
                    .offset(x: 1, y: -1)
            }
        }
        .help(title)
        .accessibilityLabel(title)
    }
}
