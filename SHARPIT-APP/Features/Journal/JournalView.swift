import SwiftData
import SwiftUI

extension JournalCatalogue {
    /// A measured line's own emoji — steps, sleep, stress — by the id the server sends; a plain
    /// chart when the id is one the app does not know.
    static func emoji(forAuto id: String) -> String {
        all.first { $0.id == id }?.emoji ?? "📈"
    }
}
