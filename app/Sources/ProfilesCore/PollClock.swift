import Foundation

/// The poll interval, injectable so tests run instantly and deterministically.
public protocol PollClock: Sendable { func sleepTick() async }

/// Polls every 2s while a window can be seen, every 30s while none can (each tick
/// runs the engine's `ps` / `lsof`, ~15% of a core at 2s). `setVisible(true)` ends
/// a long background wait at once, so a window never comes back showing old numbers.
public final class VisibilityClock: PollClock, @unchecked Sendable {
    private let foreground: TimeInterval
    private let background: TimeInterval
    private let lock = NSLock()
    private var visible = true                                      // guarded by `lock`
    private var waiting: [UUID: CheckedContinuation<Void, Never>] = [:]   // guarded by `lock`

    public init(foreground: TimeInterval = 2, background: TimeInterval = 30) {
        self.foreground = foreground
        self.background = background
    }

    public func setVisible(_ now: Bool) {
        let wake = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            defer { visible = now }
            guard now, !visible else { return [] }
            defer { waiting.removeAll() }
            return Array(waiting.values)
        }
        wake.forEach { $0.resume() }
    }

    public func sleepTick() async {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { cont in
                // Read the state and register in one step: a window that appears in
                // between can't be missed.
                let delay = lock.withLock { () -> TimeInterval? in
                    guard !Task.isCancelled else { return nil }
                    waiting[id] = cont
                    return visible ? foreground : background
                }
                guard let delay else { cont.resume(); return }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay) { [weak self] in
                    self?.finish(id)
                }
            }
        } onCancel: { finish(id) }
    }

    private func finish(_ id: UUID) {
        lock.withLock { waiting.removeValue(forKey: id) }?.resume()
    }

    deinit { waiting.values.forEach { $0.resume() } }
}

public struct ImmediateClock: PollClock {
    public init() {}
    public func sleepTick() async {}
}
