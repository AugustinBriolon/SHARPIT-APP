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

    @Test("Geist ships in the app under the name the design asks for")
    func geistIsRegistered() {
        #expect(UIFont(name: SteelType.family, size: 17)?.familyName == "Geist")
    }

    @Test("The knot's trace grows from nothing to its full length, past the loop's seam")
    func theKnotTraceGrows() {
        let square = CGRect(x: 0, y: 0, width: 100, height: 100)
        #expect(KnotTrace(run: 0).path(in: square).isEmpty)
        let half = KnotTrace(run: 0.5).path(in: square).boundingRect
        let whole = KnotTrace(run: 1).path(in: square).boundingRect
        #expect(whole.width > half.width)
        #expect(square.contains(whole))
    }

    /// A lit engraving is read like an icon: 3:1 against the steel it lies on (WCAG 1.4.11).
    @Test("Every tint is readable on its steel", arguments: SteelInk.allCases)
    func everyTintIsReadable(ink: SteelInk) {
        #expect(contrast(ink.light, 0xDCE0E4) >= 3)
        #expect(contrast(ink.dark, 0x1C2025) >= 3)
    }

    private func contrast(_ first: UInt32, _ second: UInt32) -> Double {
        let (high, low) = (max(luminance(first), luminance(second)), min(luminance(first), luminance(second)))
        return (high + 0.05) / (low + 0.05)
    }

    private func luminance(_ hex: UInt32) -> Double {
        let channels = [hex >> 16 & 255, hex >> 8 & 255, hex & 255].map { channel -> Double in
            let value = Double(channel) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }
}
