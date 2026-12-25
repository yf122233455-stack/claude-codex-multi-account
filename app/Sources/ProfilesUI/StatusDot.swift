import SwiftUI

/// The running/stopped indicator. Running = mint with a soft glow. Stopped =
/// hollow gray ring. Deliberately static: a repeating pulse here made SwiftUI redraw
/// the window every frame, ~37% of a core for as long as it was open.
public struct StatusDot: View {
    let running: Bool
    let size: CGFloat

    public init(running: Bool, size: CGFloat = 8) {
        self.running = running
        self.size = size
    }

    public var body: some View {
        Group {
            if running {
                Circle()
                    .fill(Theme.mint)
                    .background(Circle().fill(Theme.mint.opacity(0.25)).padding(-2))
                    .shadow(color: Theme.mint.opacity(0.6), radius: 3)
            } else {
                Circle()
                    .strokeBorder(Theme.text3, lineWidth: 1.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
