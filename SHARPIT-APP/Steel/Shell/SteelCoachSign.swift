import SwiftUI
import UIKit

/// The coach's button in the bar: the app's mark in its own green, where the other tabs are ink, and a turn
/// on itself when it is touched.
struct SteelCoachSign: View {
    let spin: SteelCoachSpin
    /// Drawn in the picture, well within the button, and said in the name, which the round button never shows; none at zero.
    var count = 0
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Label { Text(count > 0 ? "Coach, \(count) \(String(localized: "à lire"))" : "Coach") } icon: { Image(uiImage: count > 0 ? Self.counted(count, on: mark) : mark) }
    }

    private var mark: UIImage { SteelCoachSpin.frames(isDark: colorScheme == .dark)[spin.frame] }

    /// The mark stays at the centre of the picture, so that it does not move when the count comes or goes.
    private static func counted(_ count: Int, on mark: UIImage) -> UIImage {
        let side: CGFloat = 36, disc = CGRect(x: side - 15, y: 0, width: 15, height: 15)
        let words = NSAttributedString(string: count > 9 ? "9+" : "\(count)", attributes: [
            .font: UIFont.systemFont(ofSize: count > 9 ? 8.5 : 10.5, weight: .semibold), .foregroundColor: UIColor.white,
        ])
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            mark.draw(at: CGPoint(x: (side - mark.size.width) / 2, y: (side - mark.size.height) / 2))
            context.cgContext.setBlendMode(.clear)
            context.cgContext.fillEllipse(in: disc.insetBy(dx: -1.5, dy: -1.5))
            context.cgContext.setBlendMode(.normal)
            UIColor.systemRed.setFill()
            context.cgContext.fillEllipse(in: disc)
            let size = words.size()
            words.draw(at: CGPoint(x: disc.midX - size.width / 2, y: disc.midY - size.height / 2))
        }
        .withRenderingMode(.alwaysOriginal)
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
