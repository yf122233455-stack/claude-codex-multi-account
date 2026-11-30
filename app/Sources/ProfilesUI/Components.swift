import SwiftUI
import AppKit
import ProfilesCore

/// A section title in the native grouped style: a small Reicon glyph, a
/// sentence-case semibold title, an optional muted count / trailing detail.
public struct SectionHeader: View {
    let icon: RIcon
    let title: String
    let detail: String?

    public init(_ title: String, icon: RIcon, detail: String? = nil) {
        self.title = title
        self.icon = icon
        self.detail = detail
    }

    public var body: some View {
        HStack(spacing: 6) {
            Icon(icon, size: 14)
                .foregroundStyle(Theme.text2)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.text)
            if let detail {
                Text(detail)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text3)
            }
        }
    }
}

public extension View {
    /// The standard grouped surface: card fill, hairline, soft light-mode shadow.
    func groupedSurface(radius: CGFloat = Theme.Radius.card) -> some View {
        self
            .background(GlassPanel(radius: radius))
    }
}

/// A modal sheet's title block: an accent icon tile, the title, an optional
/// one-line subtitle — the macOS "settings pane" header look.
public struct SheetHeader: View {
    let icon: RIcon
    let title: String
    let subtitle: String?
    let tint: Color
    /// When set, the header shows that product's real app icon instead of the glyph tile.
    let product: Product?

    public init(_ title: String, icon: RIcon, subtitle: String? = nil, tint: Color = Theme.accent,
                product: Product? = nil) {
        self.title = title
        self.icon = icon
        self.subtitle = subtitle
        self.tint = tint
        self.product = product
    }

    public var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            if let product {
                ProductIcon(product, size: 36)
            } else {
                Icon(icon, size: 34)
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// A grouped list section (System Settings style): optional caption above, a white
/// rounded group of rows separated by inset hairlines.
public struct FormGroup<Content: View>: View {
    let title: String?
    let footer: String?
    let content: Content

    public init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.text2)
                    .padding(.leading, 4)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .groupedSurface(radius: 10)
            if let footer {
                Text(footer)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// A hairline between rows inside a `FormGroup`.
public struct FormDivider: View {
    public init() {}
    public var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, Theme.Space.md)
    }
}

/// A closed popup-button look for snapshot stand-ins (native `Picker` paints empty
/// under `ImageRenderer`).
public struct PopupStandIn: View {
    let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        HStack(spacing: 5) {
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
            Icon(.chevronUpDown, size: 10, weight: 1.3)
                .foregroundStyle(Theme.text2)
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Theme.surface1)
                .shadow(color: Theme.shadow, radius: 0.5, y: 0.5)
        )
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.hairlineLit, lineWidth: 0.5))
    }
}

// MARK: - Shared card pieces (Claude + Codex cards render from these)

public extension View {
    /// The instance-card chrome: padding, card surface + soft shadow, and a stroke
    /// that is the accent when selected, a severity color when given, else hairline.
    func cardChrome(selected: Bool = false, severity: Color? = nil, fillsHeight: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let stroke: (Color, CGFloat) = selected ? (Theme.text.opacity(0.35), 1.5)
            : (severity.map { ($0.opacity(0.55), 1) } ?? (Theme.hairline, 1))
        return self
            .padding(Theme.Space.lg)
            .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
            .background(GlassPanel(radius: 14))
            .overlay {
                if selected || severity != nil { shape.strokeBorder(stroke.0, lineWidth: stroke.1) }
            }
    }
}

/// A small tinted capsule tag next to a card title ("System", "Default").
public struct TagChip: View {
    let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Theme.text2)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(Theme.surface3))
    }
}

/// A card's live metric: icon + label, big rounded value, sparkline, on an inset well.
public struct MetricWell: View {
    let icon: RIcon
    let label: String
    let value: String
    let series: [Double]
    let tint: Color

    public init(icon: RIcon, label: String, value: String, series: [Double], tint: Color) {
        self.icon = icon; self.label = label; self.value = value; self.series = series; self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Icon(icon, size: 12)
                Text(label)
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.text2)
            Text(value)
                .font(.figure(22))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Sparkline(values: series, tint: tint)
                .padding(.top, 2)
        }
        .padding(Theme.Space.sm + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.surface2))
    }
}

/// A short stack of icon · label · value rows on an inset well (stopped cards).
public struct FactList: View {
    public struct Fact: Identifiable {
        public let icon: RIcon
        public let label: String
        public let value: String
        public var id: String { label }
        public init(_ icon: RIcon, _ label: String, _ value: String) {
            self.icon = icon; self.label = label; self.value = value
        }
    }
    let facts: [Fact]
    public init(_ facts: [Fact]) { self.facts = facts }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(facts.enumerated()), id: \.offset) { i, f in
                if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 30) }
                HStack(spacing: 6) {
                    Icon(f.icon, size: 13)
                    Text(f.label)
                    Spacer(minLength: 0)
                    Text(f.value)
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.text2)
                .padding(.horizontal, Theme.Space.sm + 2)
                .padding(.vertical, 7)
            }
        }
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.surface2))
    }
}

/// The card footer: a hairline, then the action row.
public struct CardFooter<Content: View>: View {
    let content: Content
    public init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    public var body: some View {
        VStack(spacing: Theme.Space.md) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            HStack(spacing: Theme.Space.sm) { content }
        }
    }
}

/// "Details ›" link button.
public struct DetailsLink: View {
    let action: () -> Void
    public init(action: @escaping () -> Void) { self.action = action }
    public var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(L10n.text("Details"))
                Icon(.chevronRight, size: 10, weight: 1.2, style: .outline)
            }
        }
        .buttonStyle(LinkButtonStyle())
    }
}

/// An icon + title for button labels.
public struct IconTitle: View {
    let title: String
    let icon: RIcon
    let trailingChevron: Bool
    public init(_ title: String, _ icon: RIcon, chevron: Bool = false) {
        self.title = title; self.icon = icon; self.trailingChevron = chevron
    }
    /// Control icons use the Outline style in the label's own color — a filled
    /// glass glyph at button size reads as a solid blob.
    public var body: some View {
        HStack(spacing: 5) {
            Icon(icon, size: 14, style: .outline)
            Text(title)
            if trailingChevron {
                Icon(.chevronDown, size: 9, weight: 1.2, style: .outline)
                    .opacity(0.75)
            }
        }
    }
}

// MARK: - Product section header

/// Which product a section / card belongs to.
public enum Product: Sendable {
    case claude, codex
    public var title: String { self == .claude ? "Claude" : "Codex" }
    public var tint: Color { self == .claude ? Theme.accent : Theme.secondary }
    public var icon: RIcon { self == .claude ? .logo : .terminal }
}

/// The header above a product's card grid: a product tile, the name, a count
/// summary, and trailing actions. Claude and Codex use the identical header.
public struct ProductHeader<Trailing: View>: View {
    let product: Product
    let summary: String
    let trailing: Trailing

    public init(_ product: Product, summary: String, @ViewBuilder trailing: () -> Trailing) {
        self.product = product
        self.summary = summary
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: Theme.Space.sm) {
            ProductIcon(product, size: 26)
            Text(product.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text(summary)
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(Theme.text2)
                .lineLimit(1)
            Spacer(minLength: Theme.Space.sm)
            trailing
        }
    }
}

// MARK: - Popup menus that look like our buttons

/// One entry of a `PopupMenu`.
public struct PopupMenuItem {
    public enum Kind { case action(() -> Void), separator, header }
    public let title: String
    public let kind: Kind
    public let destructive: Bool
    public static func action(_ title: String, destructive: Bool = false, _ run: @escaping () -> Void) -> PopupMenuItem {
        PopupMenuItem(title: title, kind: .action(run), destructive: destructive)
    }
    public static var separator: PopupMenuItem { PopupMenuItem(title: "", kind: .separator, destructive: false) }
    public static func header(_ title: String) -> PopupMenuItem { PopupMenuItem(title: title, kind: .header, destructive: false) }
}

/// Pops a native `NSMenu` at the pointer. Lets any of our drawn buttons open a menu
/// (SwiftUI's `Menu` re-skins its label to AppKit chrome and drops custom views).
@MainActor public enum PopupMenu {
    private final class Target: NSObject {
        let run: () -> Void
        init(_ run: @escaping () -> Void) { self.run = run }
        @objc func fire() { run() }
    }

    public static func show(_ items: [PopupMenuItem]) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for item in items {
            switch item.kind {
            case .separator:
                menu.addItem(.separator())
            case .header:
                if #available(macOS 14, *) {
                    menu.addItem(.sectionHeader(title: item.title))
                } else {
                    let h = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
                    h.isEnabled = false
                    menu.addItem(h)
                }
            case .action(let run):
                let target = Target(run)
                let mi = NSMenuItem(title: item.title, action: #selector(Target.fire), keyEquivalent: "")
                mi.target = target
                mi.representedObject = target   // keeps the target alive with the item
                if item.destructive {
                    mi.attributedTitle = NSAttributedString(string: item.title,
                                                            attributes: [.foregroundColor: NSColor.systemRed])
                }
                menu.addItem(mi)
            }
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}

// MARK: - Responsive row

/// Lays children out in one equal-width row when the offered width fits
/// `minItemWidth` each, else stacks them full-width. Pure `Layout`, so it also
/// works under `ImageRenderer`.
public struct AdaptiveRow: Layout {
    let minItemWidth: CGFloat
    let spacing: CGFloat

    public init(minItemWidth: CGFloat, spacing: CGFloat = Theme.Space.md) {
        self.minItemWidth = minItemWidth
        self.spacing = spacing
    }

    private func horizontal(_ width: CGFloat?, _ n: Int) -> Bool {
        guard let width, n > 0 else { return true }
        return width >= minItemWidth * CGFloat(n) + spacing * CGFloat(n - 1)
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let n = subviews.count
        guard n > 0 else { return .zero }
        let width = proposal.width ?? (minItemWidth * CGFloat(n) + spacing * CGFloat(n - 1))
        if horizontal(proposal.width, n) {
            let w = (width - spacing * CGFloat(n - 1)) / CGFloat(n)
            let h = subviews.map { $0.sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.max() ?? 0
            return CGSize(width: width, height: h)
        }
        let hs = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: hs.reduce(0, +) + spacing * CGFloat(n - 1))
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let n = subviews.count
        guard n > 0 else { return }
        if horizontal(bounds.width, n) {
            let w = (bounds.width - spacing * CGFloat(n - 1)) / CGFloat(n)
            for (i, s) in subviews.enumerated() {
                s.place(at: CGPoint(x: bounds.minX + CGFloat(i) * (w + spacing), y: bounds.minY),
                        proposal: ProposedViewSize(width: w, height: bounds.height))
            }
        } else {
            var y = bounds.minY
            for s in subviews {
                let h = s.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
                s.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: h))
                y += h + spacing
            }
        }
    }
}

// MARK: - Real product icons (read from the installed apps at runtime)

public extension Product {
    /// Bundle id of the desktop app whose icon represents the product.
    var bundleID: String { self == .claude ? "com.anthropic.claudefordesktop" : "com.openai.codex" }
}

/// Resolves a product's real app icon from the installed app, once per process.
/// Never bundled or committed — the artwork is Anthropic's / OpenAI's trademark
/// (same rule as the badged Dock icons: generated locally, never in the repo).
@MainActor public enum ProductIconCache {
    private static var cache: [String: NSImage?] = [:]

    public static func image(for product: Product) -> NSImage? {
        if let hit = cache[product.bundleID] { return hit }
        let image = NSWorkspace.shared.urlForApplication(withBundleIdentifier: product.bundleID)
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
        cache[product.bundleID] = image
        return image
    }
}

/// The product's real app icon (Claude / ChatGPT-Codex) when the app is installed;
/// otherwise — and always under the snapshot harness, so committed goldens never
/// contain trademarked artwork — a neutral tinted tile with the product glyph.
public struct ProductIcon: View {
    let product: Product
    let size: CGFloat

    @Environment(\.snapshotMode) private var snapshotMode

    public init(_ product: Product, size: CGFloat = 26) {
        self.product = product
        self.size = size
    }

    public var body: some View {
        Group {
            if !snapshotMode, let image = ProductIconCache.image(for: product) {
                // macOS app icons carry their own squircle + margin; scale up a touch
                // so the visible tile matches the fallback's size.
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size * 1.22, height: size * 1.22)
                    .frame(width: size, height: size)
            } else {
                Icon(product.icon, size: size * 0.9)
                    .foregroundStyle(product.tint)
                    .frame(width: size, height: size)
            }
        }
        .accessibilityLabel(product.title)
    }
}

/// A Codex account's avatar: the stock installation IS the Codex app, so it shows
/// the real app icon; named logins get their palette-colored initial badge.
public struct CodexAvatar: View {
    let stat: CodexStat
    let size: CGFloat
    public init(_ stat: CodexStat, size: CGFloat = 34) {
        self.stat = stat
        self.size = size
    }
    public var body: some View {
        if stat.isStock {
            ProductIcon(.codex, size: size)
        } else {
            BadgeDisc(codex: stat, size: size)
        }
    }
}

// MARK: - Atmosphere + glass

/// The content backdrop: the palette canvas lit by two soft glows (top-right and
/// bottom-left), like a spotlight falling across the page.
public struct AmbientBackground: View {
    @Environment(\.colorScheme) private var scheme
    public init() {}
    public var body: some View {
        let dark = scheme == .dark
        ZStack {
            Theme.canvas
            RadialGradient(colors: [Theme.glowA.opacity(dark ? 0.30 : 0.22), .clear],
                           center: UnitPoint(x: 0.92, y: -0.05), startRadius: 0, endRadius: 640)
            RadialGradient(colors: [Theme.glowB.opacity(dark ? 0.16 : 0.16), .clear],
                           center: UnitPoint(x: 0.02, y: 1.05), startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
    }
}

/// A glass panel: translucent card fill, a lit top edge fading to a hairline,
/// and a soft drop shadow in light mode. Lets the ambient glow show through.
public struct GlassPanel: View {
    let radius: CGFloat
    let tint: Color?
    @Environment(\.colorScheme) private var scheme

    public init(radius: CGFloat = 14, tint: Color? = nil) {
        self.radius = radius
        self.tint = tint
    }

    public var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(Theme.surface1.opacity(dark ? 0.66 : 0.80))
                .shadow(color: .black.opacity(dark ? 0.0 : 0.06), radius: 12, y: 4)
            if let tint {
                shape.fill(LinearGradient(colors: [tint.opacity(dark ? 0.22 : 0.16), tint.opacity(0.0)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            shape.strokeBorder(
                LinearGradient(colors: [Color.white.opacity(dark ? 0.16 : 0.95), Theme.hairline],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: 1)
        }
    }
}
