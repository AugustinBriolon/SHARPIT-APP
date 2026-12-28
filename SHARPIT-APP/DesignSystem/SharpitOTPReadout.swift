import SwiftUI

/// What the field accepts and when it is full — kept apart from the view to be tested.
nonisolated enum SharpitOTPReadout {
    static let defaultLength = 6

    /// Digits only, the first `length` of them: a pasted « 123 456 » or « Code : 123456 » still fits.
    static func sanitized(_ text: String, length: Int = defaultLength) -> String {
        String(text.filter(\.isASCIIDigit).prefix(length))
    }

    static func isComplete(_ text: String, length: Int = defaultLength) -> Bool {
        text.count == length && text.allSatisfy(\.isASCIIDigit)
    }
}

nonisolated private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
