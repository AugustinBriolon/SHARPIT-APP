import SwiftData
import SwiftUI

/// How the availability page words a day and turns « 07:30 » into a picker's date and back.
nonisolated enum AvailabilityReadout {
    /// 0 is « no gap kept ».
    static let gapChoices = [0, 2, 3, 4, 6]

    static func gapDetail(_ hours: Int?) -> String {
        guard let hours, hours > 0 else { return String(localized: "Deux séances peuvent s'enchaîner, un brick par exemple.") }
        return String(localized: "Au moins \(hours) h entre la fin de la première et le début de la seconde.")
    }
}
