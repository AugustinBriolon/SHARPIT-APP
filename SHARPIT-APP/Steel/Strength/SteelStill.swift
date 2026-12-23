import SwiftUI
import UIKit

/// A movement's picture in a list: the figure in steel at its hardest point, laid on the page without a
/// tile. Taken ahead (`scripts/steel-stills.sh`): a live scene per line would make the list stutter.
struct SteelStill: View {
    let name: String
    var catalogId: String?
    var size: CGFloat = 76
    @State private var image: UIImage?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let key = ExerciseMotionLibrary.key(catalogId: catalogId, name: name)
        Group {
            if let shown = image ?? key.flatMap({ SteelStillCache.shared.ready($0, isDark: isDark) }) {
                Image(uiImage: shown).resizable().scaledToFit()
            } else if key != nil {
                Color.clear
            } else {
                // An exercise of the athlete's own, which no movement draws.
                SteelEngraving(mark: .symbol("dumbbell.fill"), size: size * 0.42)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task(id: "\(key ?? "")-\(isDark)") {
            image = if let key { await SteelStillCache.shared.image(key, isDark: isDark) } else { nil }
        }
    }
}

/// The pictures, decoded once each, off the main thread.
nonisolated final class SteelStillCache: @unchecked Sendable {
    static let shared = SteelStillCache()
    private let cache = NSCache<NSString, UIImage>()
    /// One at a time, off Swift's own threads: a grid asking for a dozen at once took them all, each
    /// waiting for a decoder that had none left to run on.
    private let decoding = DispatchQueue(label: "app.sharpit.steel-stills", qos: .userInitiated)

    static func name(_ key: String, isDark: Bool) -> String { "steel-still-\(key)" + (isDark ? "-dark" : "") }

    func ready(_ key: String, isDark: Bool) -> UIImage? { cache.object(forKey: Self.name(key, isDark: isDark) as NSString) }

    func image(_ key: String, isDark: Bool) async -> UIImage? {
        if let ready = ready(key, isDark: isDark) { return ready }
        let name = Self.name(key, isDark: isDark)
        let image = await withCheckedContinuation { (next: CheckedContinuation<UIImage?, Never>) in
            decoding.async {
                let url = Bundle.main.url(forResource: name, withExtension: "heic")
                let image = url.flatMap { UIImage(contentsOfFile: $0.path) }
                next.resume(returning: image?.preparingForDisplay() ?? image)
            }
        }
        if let image { cache.setObject(image, forKey: name as NSString) }
        return image
    }
}
