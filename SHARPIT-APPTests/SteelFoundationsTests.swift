import SwiftUI
import Testing
import UIKit
@testable import Sharpit

@Suite("Steel foundations")
struct SteelFoundationsTests {
    private let ages = SteelRuleScale(range: 16...90)

    @Test("The rule reads the mark under the needle")
    func theRuleReadsTheMarkUnderTheNeedle() {
        #expect(ages.value(at: 0) == 16)
        #expect(ages.value(at: 9 * ages.step) == 25)
        #expect(ages.value(at: 9 * ages.step + 7) == 25)
        #expect(ages.value(at: 9 * ages.step + 8) == 26)
    }

    @Test("Pulled past an end, the rule stays on it")
    func theRuleStaysInItsRange() {
        #expect(ages.value(at: -400) == 16)
        #expect(ages.value(at: 100_000) == 90)
        #expect(ages.clamped(12) == 16)
    }

    @Test("An effort goes through the five zones, from blue to red")
    func anEffortGoesThroughTheZones() {
        #expect(SteelColor.heat(0) == SteelColor.heat(0.3))
        #expect(SteelColor.heat(1) == Color(steel: 0xE5484D))
        #expect(SteelColor.line(0.2, isDark: true) == Color(steel: 0x4DB2F5))
    }
}
