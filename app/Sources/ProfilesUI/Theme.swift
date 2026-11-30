import SwiftUI
import AppKit

/// Centralized design tokens — native macOS. Every surface/text token is an
/// appearance-adaptive color (light + dark, resolved from the view's color
/// scheme), so the app follows System Settings › Appearance like a first-party
/// app. Depth comes from the surface ladder + soft shadows in light mode and
/// lifted fills + hairlines in dark mode. Status colors are the system ones.
public enum Theme {
    // MARK: Surfaces (window → card → inset well → control)
    /// The color palette (Settings › Theme). Every palette-dependent token below
    /// reads this on access, so switching re-themes the next render.
    public enum Palette: String, CaseIterable, Identifiable, Sendable {
        /// Warm: charcoal-brown base, clay + amber light, Codex in indigo.
        case ember
        /// Cool: deep navy base, violet + cyan light.
        case aurora
        public static let defaultsKey = "ClaudeProfilesPalette"
        public var id: String { rawValue }
        public var title: String { self == .ember ? L10n.text("Warm") : L10n.text("Cool") }
    }
    nonisolated(unsafe) public static var palette: Palette = .ember

    private static func pick(_ ember: (UInt32, UInt32), _ aurora: (UInt32, UInt32)) -> Color {
        let v = palette == .ember ? ember : aurora
        return Color(light: v.0, dark: v.1)
    }

    // MARK: Surfaces — tinted neutrals (never flat gray)
    public static var canvas:   Color { pick((0xF7F3EF, 0x13110F), (0xF2F3FA, 0x0B0D18)) }
    public static var sidebar:  Color { pick((0xEFE8E1, 0x1A1714), (0xE8EAF6, 0x111426)) }
    public static var surface1: Color { pick((0xFFFFFF, 0x221E1A), (0xFFFFFF, 0x171B2F)) }
    public static var surface2: Color { pick((0xF7F2ED, 0x2B2621), (0xF1F3FB, 0x1F243B)) }
    public static var surface3: Color { pick((0xEDE5DD, 0x37312B), (0xE3E7F5, 0x2A3150)) }

    // MARK: Light — the ambient glows behind the content
    public static var glowA: Color { pick((0xF0A27A, 0xD97757), (0x9C8CFF, 0x7C6CF5)) }
    public static var glowB: Color { pick((0xF4C46B, 0xC98A2E), (0x6FD3F5, 0x2BB3E0)) }

    // MARK: Hairlines
    public static let hairline    = Color(light: .black, lightAlpha: 0.07, dark: .white, darkAlpha: 0.08)
    public static let hairlineLit = Color(light: .black, lightAlpha: 0.12, dark: .white, darkAlpha: 0.14)
    /// Card shadow — a whisper in light mode, none in dark (hairlines carry depth).
    public static let shadow      = Color(light: .black, lightAlpha: 0.04, dark: .black, darkAlpha: 0.0)

    // MARK: Text ramp (system label colors)
    public static let text  = Color(nsColor: .labelColor)
    public static let text2 = Color(nsColor: .secondaryLabelColor)
    public static let text3 = Color(nsColor: .tertiaryLabelColor)
    public static let text4 = Color(nsColor: .quaternaryLabelColor)

    // MARK: Semantic
    /// Live / running. (Name kept from the original palette; it's system green now.)
    public static let mint  = Color(nsColor: .systemGreen)
    /// Accent — primary actions, active item, selection. Clay (warm) / violet (cool).
    public static var coral: Color { pick((0xC96442, 0xE0865F), (0x6A5AE8, 0x9A8CFF)) }
    public static var accent: Color { coral }
    /// Secondary hue — Codex's identity color, the second chart series.
    public static var secondary: Color { pick((0x5B63D6, 0x8C92F5), (0x1A9FD0, 0x5BD0F2)) }
    /// Warning (leaks).
    public static let amber = Color(nsColor: .systemOrange)

    /// Alerts (leaks, notices) — a small red mark, never a block of color.
    public static let alert = Color(nsColor: .systemRed)

    // MARK: Metric lines — CPU in the accent, memory in the secondary hue.
    public static var cpuLine: Color { accent }
    public static var memLine: Color { secondary }
    public static let leakHot = Color(nsColor: .systemOrange)

    // MARK: Spacing scale (4 · 8 · 12 · 16 · 20 · 24 · 32)
    public enum Space {
        public static let xs: CGFloat = 4
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 12
        public static let lg: CGFloat = 16
        public static let xl: CGFloat = 20
        public static let xxl: CGFloat = 24
        public static let xxxl: CGFloat = 32
    }

    // MARK: Corner radii (pill 6 / button 7 / disc 9 / card 12 / modal 14)
    public enum Radius {
        public static let pill: CGFloat = 6
        public static let button: CGFloat = 7
        public static let disc: CGFloat = 9
        public static let card: CGFloat = 12
        public static let modal: CGFloat = 14
    }

    // MARK: Badge palette (matches engine.sh `badge_palette` order exactly)
    public static let badgePalette: [Color] = [
        Color(rgb: 59, 125, 216),   // 0 blue
        Color(rgb: 93, 202, 165),   // 1 mint
        Color(rgb: 224, 165, 94),   // 2 amber
        Color(rgb: 124, 92, 196),   // 3 purple
        Color(rgb: 210, 95, 140),   // 4 pink
        Color(rgb: 76, 169, 178),   // 5 teal
    ]

    public static func badgeColor(for index: Int) -> Color {
        let i = ((index % badgePalette.count) + badgePalette.count) % badgePalette.count
        return badgePalette[i]
    }

    /// Parse the engine's `color` field, which `profile_json` emits as `#RRGGBB`
    /// (e.g. the Dock-badge color, or `#6E6A62` for the default instance). If the
    /// string isn't a parseable hex, fall back to a deterministic slug-hash into
    /// the 6-color palette (matching the engine's `cksum % 6` intent loosely —
    /// the real hash differs but determinism per-slug is what matters in the UI).
    public static func badgeColor(forHex hex: String, slug: String = "") -> Color {
        if let c = Color(hexString: hex) { return c }
        return badgeColor(for: stableHash(slug) % badgePalette.count)
    }

    /// A platform-stable string hash (Swift's `String.hashValue` is salted per-run).
    static func stableHash(_ s: String) -> Int {
        var h = 5381
        for b in s.utf8 { h = ((h << 5) &+ h) &+ Int(b) }
        return abs(h)
    }
}

public extension Color {
    /// An appearance-adaptive color from two 0xRRGGBB literals.
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { ap in
            NSColor(Color(hex: ap.isDark ? dark : light))
        })
    }

    /// An appearance-adaptive color from two base colors + alphas.
    init(light: NSColor, lightAlpha: CGFloat, dark: NSColor, darkAlpha: CGFloat) {
        self.init(nsColor: NSColor(name: nil) { ap in
            ap.isDark ? dark.withAlphaComponent(darkAlpha) : light.withAlphaComponent(lightAlpha)
        })
    }

    /// Build a Color from a 0xRRGGBB integer literal.
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    init(rgb r: Int, _ g: Int, _ b: Int) {
        self.init(.sRGB, red: Double(r) / 255.0, green: Double(g) / 255.0, blue: Double(b) / 255.0, opacity: 1)
    }

    /// Parse a `#RRGGBB` (or `RRGGBB`) hex string; nil if malformed.
    init?(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(hex: v)
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
}

/// The user's Appearance choice (Settings): follow the system, or force one.
public enum AppearanceChoice: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    public static let defaultsKey = "ClaudeProfilesAppearance"
    public var id: String { rawValue }
    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
    public var title: String {
        switch self {
        case .system: return L10n.text("Follow System")
        case .light: return L10n.text("Light")
        case .dark: return L10n.text("Dark")
        }
    }
}

// MARK: - Quiet type

public extension Text {
    /// Small-caps section label ("MENU", "MEMORY", "RUNNING NOW").
    func eyebrow() -> some View {
        self.font(.system(size: 10.5, weight: .medium))
            .tracking(0.9)
            .textCase(.uppercase)
            .foregroundStyle(Theme.text3)
    }
}

public extension Font {
    /// Large light figures (hero numbers).
    static func figure(_ size: CGFloat) -> Font { .system(size: size, weight: .light) }
}
