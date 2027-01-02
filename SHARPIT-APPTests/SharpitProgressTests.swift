import Testing
@testable import Sharpit

@Test func aProgressFractionIsHeldToTheBar() {
    #expect(SharpitProgressMath.clamped(-0.2) == 0)
    #expect(SharpitProgressMath.clamped(0.4) == 0.4)
    #expect(SharpitProgressMath.clamped(1.7) == 1)
    #expect(SharpitProgressMath.clamped(.nan) == 0)
}
