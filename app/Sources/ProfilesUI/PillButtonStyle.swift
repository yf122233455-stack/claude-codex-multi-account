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
            .font(.system(size: compact ? 11 : 12, weight: .medium))
            .foregroundStyle(labelColor)
            .lineLimit(1)
            .padding(.horizontal, compact ? 8 : 11)
            .padding(.vertical, compact ? 3 : 5)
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
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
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
