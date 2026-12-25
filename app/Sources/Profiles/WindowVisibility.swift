import AppKit
import ProfilesCore

/// Tells the poll clock whether any of our windows can actually be seen: not closed,
/// minimized, hidden, on another Space, or fully covered by other apps.
@MainActor
final class WindowVisibility {
    static let shared = WindowVisibility()
    let clock = VisibilityClock()
    private var observers: [NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty else { return }
        let names: [Notification.Name] = [
            NSWindow.didChangeOcclusionStateNotification, NSWindow.willCloseNotification,
            NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
            NSWindow.didBecomeMainNotification,
            NSApplication.didHideNotification, NSApplication.didUnhideNotification,
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                // Next turn of the run loop: `willClose` fires while still on screen.
                Task { @MainActor in WindowVisibility.shared.update() }
            }
        }
    }

    private func update() {
        // `canBecomeMain` leaves out the menu-bar item's own always-visible window.
        clock.setVisible(NSApp.windows.contains {
            $0.canBecomeMain && $0.isVisible && $0.occlusionState.contains(.visible)
        })
    }
}
