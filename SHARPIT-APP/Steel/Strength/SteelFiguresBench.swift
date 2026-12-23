#if DEBUG
import SwiftUI

/// Live figures side by side: `-SharpitSteelDemo figures -SharpitMotion a,b,c`.
struct SteelFiguresBench: View {
    private let keys = (UserDefaults.standard.string(forKey: "SharpitMotion") ?? "goblet-squat,ninety-ninety,pull-up,plank,bench-press,standing").split(separator: ",").map(String.init)

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
            ForEach(keys, id: \.self) { SteelExerciseFigure(key: $0).frame(height: 210) }
        }
        .frame(maxHeight: .infinity)
        .steelPage()
    }
}
#endif
