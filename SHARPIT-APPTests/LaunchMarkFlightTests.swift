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

    @Test func travelsInAStraightLine() {
        let total = LaunchMarkFlight.pose(at: 1, from: start, to: landing).offset
        for progress in [0.25, 0.5, 0.75] as [CGFloat] {
            let offset = LaunchMarkFlight.pose(at: progress, from: start, to: landing).offset
            #expect(offset == CGSize(width: total.width * progress, height: total.height * progress))
        }
    }
}
