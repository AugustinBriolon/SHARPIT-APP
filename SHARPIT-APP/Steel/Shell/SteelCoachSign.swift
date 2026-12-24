import SwiftUI
import UIKit

/// The coach's button in the bar: the app's mark in its own green, where the other tabs are ink, and a turn
/// on itself when it is touched.
struct SteelCoachSign: View {
    let spin: SteelCoachSpin
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Label { Text("Coach") } icon: { Image(uiImage: SteelCoachSpin.frames(isDark: colorScheme == .dark)[spin.frame]) }
    }
}

/// The bar takes a picture for a tab and plays no effect on it: the turn is a run of pictures.
@Observable
final class SteelCoachSpin {
    private(set) var frame = 0
    @ObservationIgnored private var turning: Task<Void, Never>?

    /// Pictures in a whole turn; the shade turns with the dots, or six alike would seem still.
    private static let count = 60
    private static let length = 0.9

    func turn() {
        guard !SharpitMotion.reduceMotion else { return }
        turning?.cancel()
        turning = Task { [weak self] in
            let start = CACurrentMediaTime()
            while !Task.isCancelled {
                let share = min(1, (CACurrentMediaTime() - start) / Self.length)
                // Thrown, then caught: quick at first, slow to settle.
                self?.frame = Int((1 - pow(1 - share, 3)) * Double(Self.count)) % Self.count
                if share >= 1 { return }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    static func frames(isDark: Bool) -> [UIImage] { isDark ? dark : light }

    /// The brand's green, deeper on a white bar where it would fade.
    private static let light = drawn([UIColor(red: 0.27, green: 0.86, blue: 0.48, alpha: 1), UIColor(red: 0.05, green: 0.70, blue: 0.36, alpha: 1)])
    private static let dark = drawn([UIColor(red: 0.58, green: 1, blue: 0.70, alpha: 1), UIColor(red: 0.22, green: 0.96, blue: 0.53, alpha: 1)])

    private static func drawn(_ colors: [UIColor]) -> [UIImage] {
        let side: CGFloat = 28, box = CGRect(x: 0, y: 0, width: side, height: side)
        guard let mark = UIImage(systemName: SteelKnot.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 21, weight: .semibold)),
              let shades = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: [0, 1]) else { return Array(repeating: UIImage(), count: count) }
        return (0..<count).map { index in
            UIGraphicsImageRenderer(size: box.size).image { context in
                let canvas = context.cgContext
                canvas.translateBy(x: side / 2, y: side / 2)
                canvas.rotate(by: 2 * .pi * CGFloat(index) / CGFloat(count))
                canvas.translateBy(x: -side / 2, y: -side / 2)
                let place = CGRect(x: (side - mark.size.width) / 2, y: (side - mark.size.height) / 2, width: mark.size.width, height: mark.size.height)
                mark.withTintColor(.black).draw(in: place)
                canvas.setBlendMode(.sourceIn)
                canvas.drawLinearGradient(shades, start: .zero, end: CGPoint(x: 0, y: side), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            .withRenderingMode(.alwaysOriginal)
        }
    }
}
