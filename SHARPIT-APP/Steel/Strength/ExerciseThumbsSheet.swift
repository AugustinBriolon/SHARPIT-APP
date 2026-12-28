#if DEBUG
import SwiftUI

/// Fifteen motions' stills a page, in name order, each a 120 pt cell from (21, 100): what
/// `scripts/exercise-thumbs.sh` captures and cuts (`-SharpitScreenDemo exercise-thumbs -SharpitThumbPage n`).
struct ExerciseThumbsSheet: View {
    static var isRequested: Bool { UserDefaults.standard.string(forKey: "SharpitScreenDemo") == "exercise-thumbs" }

    var body: some View {
        let names = ExerciseMotionLibrary.file.motions.keys.sorted()
        let page = Array(names.dropFirst(UserDefaults.standard.integer(forKey: "SharpitThumbPage") * 15).prefix(15))
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<5, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(page.dropFirst(row * 3).prefix(3), id: \.self) { name in
                        if let motion = ExerciseMotionLibrary.file.motions[name] {
                            ExerciseMannequinView(motion: motion, frozenPhase: motion.still ?? 0.5, isInteractive: false)
                                .frame(width: 120, height: 120)
                        }
                    }
                }
            }
        }
        .padding(.leading, 21)
        .padding(.top, 100)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Dark pass (`scripts/exercise-thumbs.sh … dark`): the simulator is dark, the cells sit on black.
        .background(UserDefaults.standard.bool(forKey: "SharpitThumbDark") ? Color.black : Color.white)
        .ignoresSafeArea()
    }
}
#endif
