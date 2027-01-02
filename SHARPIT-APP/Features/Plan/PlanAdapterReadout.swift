import SwiftUI

/// How the adapter words its counts.
nonisolated enum PlanAdapterReadout {
    /// « Appliquer le changement », « Appliquer les 2 changements ».
    static func apply(_ count: Int) -> String {
        count == 1 ? String(localized: "Appliquer le changement") : String(localized: "Appliquer les \(count) changements")
    }
}

