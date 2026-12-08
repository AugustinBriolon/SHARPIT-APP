import SwiftUI
import UIKit

/// The keyboard a field asks for, and whether Apple Intelligence's Writing Tools may rewrite it.
/// A rewrite of a figure, an e-mail or a code can only break it — a proofread « 300 g » that comes
/// back « 300 grammes » no longer parses — so those fields refuse them (Apple Intelligence audit,
/// 2026-12-08). Prose keeps them: a note to the coach, a feeling, a description.
nonisolated enum SharpitKeyboard {
    static func allowsWritingTools(_ keyboard: UIKeyboardType) -> Bool {
        switch keyboard {
        case .default, .asciiCapable, .twitter, .webSearch: true
        default: false
        }
    }
}

extension View {
    /// `keyboardType` plus the Writing Tools rule of `SharpitKeyboard`: every field sets its
    /// keyboard through here, so no figure field forgets it.
    func sharpitKeyboard(_ keyboard: UIKeyboardType) -> some View {
        keyboardType(keyboard)
            .writingToolsBehavior(SharpitKeyboard.allowsWritingTools(keyboard) ? .automatic : .disabled)
    }

    /// A prose field whose words carry quantities the server parses (« 2 œufs, 300 g de riz »):
    /// Writing Tools stay off, as on a figure.
    func sharpitQuantityProse() -> some View {
        writingToolsBehavior(.disabled)
    }
}
