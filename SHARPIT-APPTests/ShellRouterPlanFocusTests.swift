import Foundation
import Testing
@testable import Sharpit

@MainActor
struct ShellRouterPlanFocusTests {
    @Test func foldDayIdRoundTripsToItsLocalMidnight() {
        let date = TrainingDayId.date("2026-10-20")

        #expect(date.map { TrainingDayId.today(now: $0) } == "2026-10-20")
    }
}
