import SwiftUI
import AppKit

/// One drawable piece of a Reicon glyph, in the 24×24 source box.
public enum RIconElement: Sendable {
    case stroke(String, width: CGFloat)
    case fill(String, evenOdd: Bool)
}

/// A parsed glyph: paths already built, so drawing never re-parses.
struct ParsedGlyph {
    struct Piece {
        let path: Path
        let strokeWidth: CGFloat?   // nil = fill
        let evenOdd: Bool
    }
    let pieces: [Piece]

    /// Parsed once per process; the glyph table is immutable after this.
    static let all: [RIcon: ParsedGlyph] = {
        var out: [RIcon: ParsedGlyph] = [:]
        for icon in RIcon.allCases {
            out[icon] = ParsedGlyph(pieces: icon.glyph.map { el in
                switch el {
                case .stroke(let d, let w): return Piece(path: SVGPath.parse(d), strokeWidth: w, evenOdd: false)
                case .fill(let d, let eo): return Piece(path: SVGPath.parse(d), strokeWidth: nil, evenOdd: eo)
                }
            })
        }
        return out
    }()
}

/// A Reicon glyph, drawn in the current foreground style (so `.foregroundStyle`
/// tints it like any SF Symbol). Vector, crisp at every size, and renders under
/// `ImageRenderer` (it's a plain `Canvas`), so snapshot goldens capture it.
///
/// `weight` scales the stroke: 1 = Reicon's 1.5/24 design weight. Small sizes get a
/// floor so a 12pt glyph doesn't fade to a hairline.
public struct Icon: View {
    let icon: RIcon
    let size: CGFloat
    let weight: CGFloat

    public init(_ icon: RIcon, size: CGFloat = 14, weight: CGFloat = 1) {
        self.icon = icon
        self.size = size
        self.weight = weight
    }

    public var body: some View {
        Canvas { ctx, canvasSize in
            Self.draw(icon, in: &ctx, size: canvasSize, weight: weight)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    static func draw(_ icon: RIcon, in ctx: inout GraphicsContext, size: CGSize, weight: CGFloat) {
        guard let glyph = ParsedGlyph.all[icon] else { return }
        let s = min(size.width, size.height) / 24
        let dx = (size.width - 24 * s) / 2, dy = (size.height - 24 * s) / 2
        let t = CGAffineTransform(translationX: dx, y: dy).scaledBy(x: s, y: s)
        for piece in glyph.pieces {
            let p = piece.path.applying(t)
            if let w = piece.strokeWidth {
                let lw = max(w * s * weight, 1.0)
                ctx.stroke(p, with: .foreground,
                           style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
            } else {
                ctx.fill(p, with: .foreground, style: FillStyle(eoFill: piece.evenOdd))
            }
        }
    }
}

public extension RIcon {
    /// A template `NSImage` of the glyph (for AppKit-only surfaces like the menu-bar
    /// extra). Template = macOS tints it for the menu bar / selection itself.
    @MainActor func templateImage(size: CGFloat = 16, weight: CGFloat = 1.1) -> NSImage {
        let key = "\(rawValue)-\(size)-\(weight)"
        if let cached = TemplateCache.images[key] { return cached }
        let image = renderTemplate(size: size, weight: weight)
        TemplateCache.images[key] = image
        return image
    }

    @MainActor private func renderTemplate(size: CGFloat, weight: CGFloat) -> NSImage {
        let renderer = ImageRenderer(content: Icon(self, size: size, weight: weight).foregroundStyle(.black))
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(size: NSSize(width: size, height: size))
        image.size = NSSize(width: size, height: size)
        image.isTemplate = true
        return image
    }
}

/// Toolbar / menu-bar template images, rendered once per (icon, size, weight).
@MainActor private enum TemplateCache {
    static var images: [String: NSImage] = [:]
}

/// A `Label` whose icon is a Reicon glyph — the drop-in for `Label(_, systemImage:)`.
public struct IconLabel: View {
    let title: String
    let icon: RIcon
    let size: CGFloat

    public init(_ title: String, icon: RIcon, size: CGFloat = 15) {
        self.title = title
        self.icon = icon
        self.size = size
    }

    public var body: some View {
        Label { Text(title) } icon: { Icon(icon, size: size) }
    }
}

/// Minimal SVG path-data parser for Reicon's outline subset: M L H V C S Q T Z,
/// absolute and relative. (`scripts/vendor-reicon.py` rejects anything else at
/// vendoring time, so arcs never reach here.)
enum SVGPath {
    static func parse(_ d: String) -> Path {
        var path = Path()
        var tokens = Tokenizer(d)
        var cmd: Character = "M"
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastCtrl: CGPoint? = nil      // for S
        var lastQuad: CGPoint? = nil      // for T

        while let next = tokens.peekCommand() ?? (tokens.hasNumber ? cmd : nil) {
            if tokens.peekCommand() != nil { tokens.consumeCommand() }
            cmd = next
            let rel = cmd.isLowercase
            func pt() -> CGPoint {
                let x = tokens.number(), y = tokens.number()
                return rel ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y)
            }
            switch cmd.uppercased().first! {
            case "M":
                cur = pt(); start = cur
                path.move(to: cur)
                cmd = rel ? "l" : "L"       // implicit lineto after the first pair
                lastCtrl = nil; lastQuad = nil
            case "L":
                cur = pt(); path.addLine(to: cur)
                lastCtrl = nil; lastQuad = nil
            case "H":
                let x = tokens.number()
                cur = CGPoint(x: rel ? cur.x + x : x, y: cur.y); path.addLine(to: cur)
                lastCtrl = nil; lastQuad = nil
            case "V":
                let y = tokens.number()
                cur = CGPoint(x: cur.x, y: rel ? cur.y + y : y); path.addLine(to: cur)
                lastCtrl = nil; lastQuad = nil
            case "C":
                let c1 = pt(), c2 = pt(), p = pt()
                path.addCurve(to: p, control1: c1, control2: c2)
                cur = p; lastCtrl = c2; lastQuad = nil
            case "S":
                let c1 = lastCtrl.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let c2 = pt(), p = pt()
                path.addCurve(to: p, control1: c1, control2: c2)
                cur = p; lastCtrl = c2; lastQuad = nil
            case "Q":
                let c = pt(), p = pt()
                path.addQuadCurve(to: p, control: c)
                cur = p; lastQuad = c; lastCtrl = nil
            case "T":
                let c = lastQuad.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let p = pt()
                path.addQuadCurve(to: p, control: c)
                cur = p; lastQuad = c; lastCtrl = nil
            case "Z":
                path.closeSubpath()
                cur = start; lastCtrl = nil; lastQuad = nil
                if !tokens.hasNumber && tokens.peekCommand() == nil { return path }
            default:
                return path
            }
        }
        return path
    }

    struct Tokenizer {
        private let chars: [Character]
        private var i = 0
        init(_ s: String) { chars = Array(s) }

        private mutating func skipSeparators() {
            while i < chars.count, chars[i] == " " || chars[i] == "," || chars[i].isNewline || chars[i] == "\t" { i += 1 }
        }
        mutating func peekCommand() -> Character? {
            skipSeparators()
            guard i < chars.count, chars[i].isLetter, chars[i] != "e", chars[i] != "E" else { return nil }
            return chars[i]
        }
        mutating func consumeCommand() { i += 1 }
        var hasNumber: Bool {
            mutating get {
                skipSeparators()
                guard i < chars.count else { return false }
                let c = chars[i]
                return c.isNumber || c == "-" || c == "." || c == "+"
            }
        }
        mutating func number() -> CGFloat {
            skipSeparators()
            var s = ""
            var seenDot = false, seenExp = false
            while i < chars.count {
                let c = chars[i]
                if c.isNumber { s.append(c) }
                else if (c == "-" || c == "+") && (s.isEmpty || s.last == "e" || s.last == "E") { s.append(c) }
                else if c == "." && !seenDot && !seenExp { seenDot = true; s.append(c) }
                else if (c == "e" || c == "E") && !seenExp && !s.isEmpty { seenExp = true; s.append(c) }
                else { break }
                i += 1
            }
            return CGFloat(Double(s) ?? 0)
        }
    }
}
