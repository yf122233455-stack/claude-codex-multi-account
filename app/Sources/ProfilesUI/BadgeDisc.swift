import SwiftUI
import AppKit
import ProfilesCore

/// The per-profile identity avatar: a rounded square in the profile's badge color
/// with the profile's initial in near-black. The default instance shows a `lock`
/// instead of an initial (its restricted-contract tell).
public struct BadgeDisc: View {
    let name: String
    let colorHex: String
    let slug: String
    let size: CGFloat
    let isDefault: Bool

    public init(name: String, colorHex: String, slug: String = "", size: CGFloat = 34, isDefault: Bool = false) {
        self.name = name
        self.colorHex = colorHex
        self.slug = slug
        self.size = size
        self.isDefault = isDefault
    }

    public init(stat: ProfileStat, size: CGFloat = 34) {
        self.init(name: stat.name, colorHex: stat.color, slug: stat.slug, size: size, isDefault: stat.isDefault)
    }

    /// First letter of the name with a leading "Claude " stripped, uppercased.
    static func initial(for name: String) -> String {
        var n = name
        if n.hasPrefix("Claude ") { n.removeFirst("Claude ".count) }
        let c = n.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "C"
        return c.isEmpty ? "C" : c
    }

    private var fill: Color { Theme.badgeColor(forHex: colorHex, slug: slug) }

    /// White glyph on darker badges, near-black on light ones (mint / amber).
    private var glyphColor: Color {
        guard let c = NSColor(fill).usingColorSpace(.sRGB) else { return .white }
        let lum = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
        return lum > 0.6 ? Color.black.opacity(0.72) : .white
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.disc * (size / 34), style: .continuous)
        shape
            .fill(fill.gradient)
            .shadow(color: Theme.shadow, radius: 1, y: 0.5)
            .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
            .frame(width: size, height: size)
            .overlay {
                if isDefault {
                    Icon(.lock, size: size * 0.5, weight: 1.25)
                        .foregroundStyle(glyphColor)
                } else {
                    Text(Self.initial(for: name))
                        .font(.system(size: size * 0.46, weight: .semibold, design: .rounded))
                        .foregroundStyle(glyphColor)
                }
            }
            .accessibilityHidden(true)
    }
}
