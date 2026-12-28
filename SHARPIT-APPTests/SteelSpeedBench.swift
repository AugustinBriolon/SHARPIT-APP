import SwiftUI
import Testing
@testable import Sharpit

/// How long each steel page holds the main thread as it opens, on made-up data. Slow and only a measure, it runs when asked:
/// `TEST_RUNNER_STEEL_BENCH=1 xcodebuild test-without-building … -only-testing:SHARPIT-APPTests/SteelSpeedBench`.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["STEEL_BENCH"] != nil))
struct SteelSpeedBench {
    static let pages: [SteelDemo] = [
        .day, .week, .season, .body, .coach, .session, .lift, .ran, .rode, .lifted, .slept, .recovered, .strained, .fresh, .sore, .weight, .aged, .blood,
        .fuel, .meal, .told, .journal, .effects, .phase, .race, .all, .records, .review, .exercise, .progress, .muscles, .talked, .cards, .trips, .kept, .me, .free,
    ]

    @Test func eachPageOpens() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        var lines: [String] = []
        for page in Self.pages {
            let clock = ContinuousClock()
            let window = UIWindow(windowScene: scene)
            let watch = StallWatch()
            let first = clock.measure {
                window.rootViewController = UIHostingController(rootView: SteelDemoHost(state: page))
                window.isHidden = false
                window.layoutIfNeeded()
                CATransaction.flush()
            }
            watch.start()
            try await Task.sleep(for: .milliseconds(1_100))
            let (longest, total) = watch.stop()
            lines.append(String(format: "BENCH %@ first=%.0f longest=%.0f busy=%.0f", page.rawValue, first / .milliseconds(1), longest * 1_000, total * 1_000))
            window.isHidden = true
            window.rootViewController = nil
        }
        print(lines.joined(separator: "\n"))
    }
}

/// Times each turn of the main run loop, from its waking to its next sleep.
@MainActor
private final class StallWatch {
    private var observer: CFRunLoopObserver?
    private var woke = CFAbsoluteTimeGetCurrent()
    private var longest = 0.0, total = 0.0

    func start() {
        woke = CFAbsoluteTimeGetCurrent()
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue, true, 10_000_000) { [weak self] _, activity in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = CFAbsoluteTimeGetCurrent()
                if activity == .afterWaiting { self.woke = now } else {
                    self.longest = max(self.longest, now - self.woke)
                    self.total += now - self.woke
                }
            }
        }
        self.observer = observer
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    func stop() -> (longest: Double, total: Double) {
        if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
        return (longest, total)
    }
}
