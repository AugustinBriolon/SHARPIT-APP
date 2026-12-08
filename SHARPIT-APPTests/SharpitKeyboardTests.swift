import Testing
import UIKit
@testable import Sharpit

@Test func writingToolsNeverRewriteAFigureAnEmailOrACode() {
    for keyboard: UIKeyboardType in [.numberPad, .decimalPad, .numbersAndPunctuation, .emailAddress, .phonePad, .URL] {
        #expect(!SharpitKeyboard.allowsWritingTools(keyboard), "\(keyboard.rawValue)")
    }
    #expect(SharpitKeyboard.allowsWritingTools(.default))
}
