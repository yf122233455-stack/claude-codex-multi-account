import Foundation
import XCTest
import ProfilesCore

final class VisibilityClockTests: XCTestCase {
    private func seconds(_ work: () async -> Void) async -> TimeInterval {
        let t = Date(); await work(); return Date().timeIntervalSince(t)
    }

    func testForegroundUsesShortInterval() async throws {
        let clock = VisibilityClock(foreground: 0.05, background: 5)
        let t = await seconds { await clock.sleepTick() }
        XCTAssertTrue(t >= 0.04 && t < 2)
    }

    func testBackgroundUsesLongInterval() async throws {
        let clock = VisibilityClock(foreground: 0.01, background: 0.4)
        clock.setVisible(false)
        let t = await seconds { await clock.sleepTick() }
        XCTAssertTrue(t >= 0.35)
    }

    func testBecomingVisibleEndsTheWait() async throws {
        let clock = VisibilityClock(foreground: 0.05, background: 5)
        clock.setVisible(false)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { clock.setVisible(true) }
        let t = await seconds { await clock.sleepTick() }
        XCTAssertTrue(t < 2)
    }

    /// Repeated "still visible" reports must not cut the normal interval short.
    func testStayingVisibleDoesNotWakeEarly() async throws {
        let clock = VisibilityClock(foreground: 0.4, background: 5)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) { clock.setVisible(true) }
        let t = await seconds { await clock.sleepTick() }
        XCTAssertTrue(t >= 0.35)
    }

    func testCancelEndsTheWait() async throws {
        let clock = VisibilityClock(foreground: 5, background: 5)
        let task = Task { await clock.sleepTick() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) { task.cancel() }
        let t = await seconds { await task.value }
        XCTAssertTrue(t < 2)
    }

    static let allTests: [(String, (VisibilityClockTests) -> () async throws -> Void)] = [
        ("testForegroundUsesShortInterval", testForegroundUsesShortInterval),
        ("testBackgroundUsesLongInterval", testBackgroundUsesLongInterval),
        ("testBecomingVisibleEndsTheWait", testBecomingVisibleEndsTheWait),
        ("testStayingVisibleDoesNotWakeEarly", testStayingVisibleDoesNotWakeEarly),
        ("testCancelEndsTheWait", testCancelEndsTheWait),
    ]
}
