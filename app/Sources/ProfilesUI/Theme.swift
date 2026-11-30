import SwiftUI
import AppKit

/// Centralized design tokens — native macOS. Every surface/text token is an
/// appearance-adaptive color (light + dark, resolved from the view's color
/// scheme), so the app follows System Settings › Appearance like a first-party
/// app. Depth comes from the surface ladder + soft shadows in light mode and
/// lifted fills + hairlines in dark mode. Status colors are the system ones.
public enum Theme {
    // MARK: Surfaces (window → card → inset well → control)
    public static let canvas   = Color(light: 0xF5F5F7, dark: 0x1E1E20)
    public static let surface1 = Color(light: 0xFFFFFF, dark: 0x2A2A2D)
    public static let surface2 = Color(light: 0xF4F4F6, dark: 0x323236)
    public static let surface3 = Color(light: 0xE9E9EC, dark: 0x3C3C41)

    // MARK: Hairlines
    public static let hairline    = Color(light: .black, lightAlpha: 0.08, dark: .white, darkAlpha: 0.07)
    public static let hairlineLit = Color(light: .black, lightAlpha: 0.13, dark: .white, darkAlpha: 0.13)
    /// Card shadow — present in light mode only (dark mode lifts by fill instead).
    public static let shadow      = Color(light: .black, lightAlpha: 0.07, dark: .black, darkAlpha: 0.0)

    // MARK: Text ramp (system label colors)
    public static let text  = Color(nsColor: .labelColor)
    public static let text2 = Color(nsColor: .secondaryLabelColor)
    public static let text3 = Color(nsColor: .tertiaryLabelColor)
    public static let text4 = Color(nsColor: .quaternaryLabelColor)

    // MARK: Semantic
    /// Live / running. (Name kept from the original palette; it's system green now.)
    public static let mint  = Color(nsColor: .systemGreen)
    /// Brand accent — Claude's clay. Primary buttons, selection ring, critical.
    public static let coral = Color(light: 0xC96442, dark: 0xD97757)
    public static let accent = coral
    /// Warning (leaks).
    public static let amber = Color(nsColor: .systemOrange)

    // MARK: Metric identity (separate from severity)
    public static let cpuLine = Color(light: 0xD9703F, dark: 0xE8875A)
    public static let memLine = Color(light: 0x2F8FD8, dark: 0x5AA9E6)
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
