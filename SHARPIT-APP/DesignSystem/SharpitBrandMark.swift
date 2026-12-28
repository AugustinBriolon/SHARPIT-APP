import SwiftUI

extension SharpitColor {
    /// The app icon's green (`SharpIt.icon`): light at the top, deeper at the foot. The web's
    /// `brand-icon.ts` carries the same two stops.
    static let brandMarkGradient = LinearGradient(
        colors: [
            Color(red: 149 / 255, green: 255 / 255, blue: 178 / 255),
            Color(red: 55 / 255, green: 244 / 255, blue: 134 / 255),
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}
