#if DEBUG
import SwiftUI

/// Live figures side by side: `-SharpitSteelDemo figures -SharpitMotion a,b,c`. One alone fills the screen
/// (`body`: the muscles in colour), still, on `-SharpitGround white|black`: the two together give its cut-out
/// for the App Store's pictures.
struct SteelFiguresBench: View {
    private let keys = (UserDefaults.standard.string(forKey: "SharpitMotion") ?? "goblet-squat,ninety-ninety,pull-up,plank,bench-press,standing").split(separator: ",").map(String.init)

    private let ground = UserDefaults.standard.string(forKey: "SharpitGround")

    var body: some View {
        if let ground { alone.frame(maxWidth: .infinity, maxHeight: .infinity).background(ground == "black" ? .black : .white).ignoresSafeArea().statusBarHidden() } else { grid }
    }

    @ViewBuilder
    private var alone: some View {
        if keys[0] == "body" {
            SteelBodyFigure(muscles: [.pectorals: 0.36, .delts: 0.36, .abs: 0.36, .quads: 0.62, .calves: 0.9])
        } else {
            SteelExerciseFigure(key: keys[0], hold: 0.5)
        }
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
            ForEach(keys, id: \.self) { SteelExerciseFigure(key: $0).frame(height: 210) }
        }
        .frame(maxHeight: .infinity)
        .steelPage()
    }
}
#endif
