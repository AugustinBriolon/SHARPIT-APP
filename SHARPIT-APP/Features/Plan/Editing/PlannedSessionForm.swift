import SwiftUI

/// How the plan's forms word a figure.
enum PlannedSessionFormat {
    /// « 45 min », « 1 h 30 », « 2 h ».
    static func duration(_ minutes: Int) -> String {
        SharpitFigureFormat.duration(minutes: Double(minutes))
    }
}
