import SwiftUI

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
            .background(
                // Shadow on the backing shape only — a `.shadow` on the composite
                // would also shadow every child (text, inner wells).
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.surface1)
                    .shadow(color: Theme.shadow, radius: 3, y: 1)
            )
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

/// A modal sheet's title block: an accent icon tile, the title, an optional
/// one-line subtitle — the macOS "settings pane" header look.
public struct SheetHeader: View {
    let icon: RIcon
    let title: String
    let subtitle: String?
    let tint: Color

    public init(_ title: String, icon: RIcon, subtitle: String? = nil, tint: Color = Theme.accent) {
        self.title = title
        self.icon = icon
        self.subtitle = subtitle
        self.tint = tint
    }

    public var body: some View {
        HStack(alignment: .center, spacing: Theme.Space.md) {
            Icon(icon, size: 20)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.gradient))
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
