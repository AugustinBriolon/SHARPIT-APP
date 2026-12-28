import SwiftUI
import TipKit

/// The few gestures SharpIt has that nothing on screen shows, each said once, in place, and
/// dismissable (`docs/adr/0040`, the athlete's call, 2026-11-25). A visible button never gets a tip:
/// the layout explains it.
enum SharpitTips {
    /// At most one tip a day across the app, and each shown once.
    static func configure() {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        #if DEBUG
        // `-SharpitShowAllTips YES`: every tip at once, to look at them in the simulator.
        if UserDefaults.standard.bool(forKey: "SharpitShowAllTips") { Tips.showAllTipsForTesting() }
        #endif
        try? Tips.configure([.displayFrequency(.daily)])
    }
}

/// The exercise picker: a finger slid on the alphabet runs through the catalog.
struct ExerciseIndexTip: Tip {
    var title: Text { Text("Glisse sur l'alphabet") }
    var message: Text? { Text("Fais courir ton doigt sur les lettres pour parcourir le catalogue.") }
    var image: Image? { Image(systemName: "textformat.abc") }
    var options: [any TipOption] { [Tips.MaxDisplayCount(1)] }
}

extension View {
    /// A tip in Clinique's dress: the tile behind it, ink text, the glyph small and slate so it reads
    /// as a quiet mark beside the words rather than an illustration.
    func sharpitTipStyle() -> some View {
        tipBackground(SharpitColor.tile)
            .tint(SharpitColor.foreground)
            .tipImageStyle(SharpitColor.slate)
            .tipImageSize(CGSize(width: 22, height: 22))
    }
}
