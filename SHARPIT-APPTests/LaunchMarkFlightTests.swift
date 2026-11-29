import CoreGraphics
import Testing
@testable import Sharpit

@Suite struct LaunchMarkFlightTests {
    private let start = CGRect(x: 170, y: 400, width: 60, height: 60)
    private let landing = CGRect(x: 24, y: 60, width: 30, height: 30)

    @Test func startsWhereTheSplashDrewIt() {
        let pose = LaunchMarkFlight.pose(at: 0, from: start, to: landing)
        #expect(pose == .init(scale: 1, offset: .zero))
    }

    @Test func endsOnTheLandingAtItsSize() {
        let pose = LaunchMarkFlight.pose(at: 1, from: start, to: landing)
        #expect(pose == .init(scale: 0.5, offset: CGSize(width: -161, height: -355)))
    }

    @Test func risesAheadOfItsDriftSideways() {
        let half = LaunchMarkFlight.pose(at: 0.5, from: start, to: landing)
        #expect(half.offset == CGSize(width: -161 * 0.5, height: -355 * 0.75))
    }
}
