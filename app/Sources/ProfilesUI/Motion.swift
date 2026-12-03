import SwiftUI

/// GSAP-style motion, native. GSAP itself is a JavaScript library and can't run in
/// a SwiftUI app (and CLAUDE.md forbids runtime dependencies), so this file
/// reproduces its vocabulary: the named eases as cubic-bézier timing curves,
/// `from()`-style entrances with `stagger`, and fills. (No count-up on live
/// readings: memory / CPU refresh every 2s, and rolling digits made steady
/// values look like they were changing.)
///
/// GSAP ease → cubic-bézier (power1 = quad, power2 = cubic, power3 = quart,
/// power4 = quint; values from the standard Penner approximations).
public enum Motion {
    public static func power1Out(_ d: Double = 0.4) -> Animation { .timingCurve(0.5, 1, 0.89, 1, duration: d) }
    public static func power2Out(_ d: Double = 0.5) -> Animation { .timingCurve(0.33, 1, 0.68, 1, duration: d) }
    public static func power3Out(_ d: Double = 0.7) -> Animation { .timingCurve(0.25, 1, 0.5, 1, duration: d) }
    public static func power4Out(_ d: Double = 0.8) -> Animation { .timingCurve(0.22, 1, 0.36, 1, duration: d) }
    public static func expoOut(_ d: Double = 0.8) -> Animation { .timingCurve(0.16, 1, 0.3, 1, duration: d) }
    public static func power2InOut(_ d: Double = 0.5) -> Animation { .timingCurve(0.65, 0, 0.35, 1, duration: d) }
    public static func sineInOut(_ d: Double = 1.6) -> Animation { .timingCurve(0.37, 0, 0.63, 1, duration: d) }
    /// `back.out(1.7)` — overshoots a touch, then settles.
    public static func backOut(_ d: Double = 0.45) -> Animation { .timingCurve(0.34, 1.56, 0.64, 1, duration: d) }

    /// The default stagger between siblings (GSAP `stagger: 0.06`).
    public static let stagger: Double = 0.035
}

// MARK: - from() entrance with stagger

/// `gsap.from(el, { y: 16, opacity: 0, duration: 0.8, ease: "expo.out", delay })`.
/// Runs once when the view appears. Frozen in snapshotMode (renders the end
/// state); with Reduce Motion it only fades.
struct EntranceModifier: ViewModifier {
    let index: Int
    let distance: CGFloat
    let baseDelay: Double

    @Environment(\.snapshotMode) private var snapshotMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let visible = snapshotMode || shown
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : distance)
            .scaleEffect(visible || reduceMotion ? 1 : 0.985, anchor: .top)
            .onAppear {
                guard !snapshotMode, !shown else { return }
                // Short cascade: at most ~0.3 s of stagger, 0.5 s per element, so a
                // page settles quickly even when it has many rows.
                let delay = baseDelay + Double(min(index, 8)) * Motion.stagger
                withAnimation(Motion.expoOut(0.5).delay(delay)) { shown = true }
            }
    }
}

public extension View {
    /// Staggered `from({ y, opacity })` entrance. `index` orders siblings.
    func entrance(_ index: Int = 0, distance: CGFloat = 16, delay: Double = 0) -> some View {
        modifier(EntranceModifier(index: index, distance: distance, baseDelay: delay))
    }
}

// MARK: - Fill tween

/// A 0→1 progress that tweens on appear (`gsap.from(bar, { scaleX: 0 })`).
/// Used to grow bars and segments into place.
public struct FillProgress<Content: View>: View {
    let delay: Double
    let content: (CGFloat) -> Content

    @Environment(\.snapshotMode) private var snapshotMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    public init(delay: Double = 0.15, @ViewBuilder content: @escaping (CGFloat) -> Content) {
        self.delay = delay
        self.content = content
    }

    public var body: some View {
        content(snapshotMode || reduceMotion ? 1 : progress)
            .onAppear {
                guard !snapshotMode, progress == 0 else { return }
                withAnimation(Motion.power3Out(1.0).delay(delay)) { progress = 1 }
            }
    }
}
