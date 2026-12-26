import SwiftUI
import UIKit

/// An exercise's picture in a list: the app's own mannequin, still at the exercise's hardest point;
/// the strength glyph for an exercise of the athlete's own that no motion draws. Nothing is fetched:
/// no third-party picture is shown any more (the dataset's GIFs are gone, `docs/adr/0037`).
/// The mannequin's picture is rendered ahead (`scripts/exercise-thumbs.sh`) and bundled: a live 3D
/// scene per line made the picker's scroll stutter (the athlete's remark, 2026-11-28).
struct ExerciseThumbView: View {
    var catalogId: String? = nil
    let name: String
    var size: CGFloat = 44

    @State private var image: UIImage?
    @Environment(\.colorScheme) private var colorScheme

    private var key: String? { ExerciseMotionLibrary.key(catalogId: catalogId, name: name) }

    var body: some View {
        // Already decoded: drawn on the first frame. Else the tile holds the place while the
        // picture is decoded off the main thread, so a scrolled list never waits on a decode.
        let isDark = colorScheme == .dark
        let shown = image ?? key.flatMap { ExerciseThumbCache.shared.ready($0, dark: isDark) }
        Group {
            if let shown {
                Image(uiImage: shown)
                    .resizable()
                    .scaledToFill()
            } else if key != nil {
                SharpitColor.tile
            } else {
                // The hero's glyph, scaled to the picture: the same mark in a list as on the page.
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: size * 0.44, weight: .light))
                    .foregroundStyle(SharpitColor.slate)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(SharpitColor.tile)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: SharpitRadius.small, style: .continuous))
        .accessibilityHidden(true)
        .task(id: "\(key ?? "")-\(isDark)") {
            guard let key else { return }
            image = nil
            image = await ExerciseThumbCache.shared.image(key, dark: isDark)
        }
    }
}

/// The exercise pictures, decoded once each, off the main thread, and kept ready to draw
/// (`UIImage.byPreparingForDisplay`): the bundled HEIC is small on disk but not free to decode.
nonisolated final class ExerciseThumbCache: @unchecked Sendable {
    static let shared = ExerciseThumbCache()
    private let cache = NSCache<NSString, UIImage>()
    /// One at a time, away from Swift's own threads: the HEIC decoder blocks its caller, and a page of
    /// rows decoding together held every one of them, so no picture ever came (2026-12-26).
    private static let decoding = DispatchQueue(label: "app.sharpit.exercise-thumbs", qos: .userInitiated)

    /// The picture on its light tile, or its twin on the dark one.
    func ready(_ key: String, dark: Bool = false) -> UIImage? {
        cache.object(forKey: ExerciseMotionLibrary.thumbName(key, dark: dark) as NSString)
    }

    func image(_ key: String, dark: Bool = false) async -> UIImage? {
        if let ready = ready(key, dark: dark) { return ready }
        let name = ExerciseMotionLibrary.thumbName(key, dark: dark)
        return await withCheckedContinuation { continuation in
            Self.decoding.async { [self] in
                // Asked twice while it waited its turn: the first one left it here.
                let prepared = ready(key, dark: dark) ?? Self.decoded(name)
                if let prepared { cache.setObject(prepared, forKey: name as NSString) }
                continuation.resume(returning: prepared)
            }
        }
    }

    private static func decoded(_ name: String) -> UIImage? {
        let url = Bundle.main.url(forResource: name, withExtension: "heic")
            ?? Bundle.allBundles.lazy.compactMap { $0.url(forResource: name, withExtension: "heic") }.first
        guard let url, let image = UIImage(contentsOfFile: url.path) else { return nil }
        return image.preparingForDisplay() ?? image
    }
}
