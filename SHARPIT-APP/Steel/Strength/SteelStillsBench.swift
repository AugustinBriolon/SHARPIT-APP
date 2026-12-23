#if DEBUG
import ImageIO
import Metal
import RealityKit
import SwiftUI
import UniformTypeIdentifiers

/// Takes the picture of every movement, in steel, at its hardest point, light and dark, on nothing at
/// all, into the app's Documents: `scripts/steel-stills.sh` runs it and brings them back.
/// `-SharpitSteelDemo stills`, or one of them with `-SharpitMotion <key>`.
struct SteelStillsBench: View {
    @State private var said = "…"

    var body: some View {
        Text(verbatim: said).task {
            do {
                said = "done \(try await SteelStills.takeAll { said = $0 })"
            } catch {
                said = "failed: \(error)"
            }
            try? said.write(to: SteelStills.folder.appending(path: "report.txt"), atomically: true, encoding: .utf8)
        }
    }
}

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

@MainActor
private enum SteelStills {
    static let folder = URL.documentsDirectory.appending(path: "stills")
    private static let side = 264
    /// Drawn larger, then brought down: the edges stay clean at a list's size.
    private static let scale = 3

    static func takeAll(progress: (String) -> Void) async throws -> Int {
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let asked = UserDefaults.standard.string(forKey: "SharpitMotion")
        let motions = ExerciseMotionLibrary.file.motions.filter { asked == nil || $0.key == asked }.sorted { $0.key < $1.key }
        var count = 0
        for (key, motion) in motions {
            for isDark in [false, true] {
                let image = try await take(motion, key: key, isDark: isDark)
                try write(image, as: SteelStillCache.name(key, isDark: isDark))
                count += 1
            }
            progress("\(count) \(key)")
        }
        return count
    }

    private static func take(_ motion: ExerciseMotion, key: String, isDark: Bool) async throws -> CGImage {
        let renderer = try RealityRenderer()
        let scene = SteelFigureScene(
            motion, heat: .movement(SteelMuscles.work(ofMotion: key)), dark: isDark, hold: motion.still ?? 0.5, wide: 1, from: [0.8, 0.45, 1.6]
        )
        renderer.entities.append(contentsOf: [scene.table, scene.camera] + scene.lights)
        renderer.activeCamera = scene.camera
        renderer.cameraSettings.colorBackground = .color(CGColor(red: 0, green: 0, blue: 0, alpha: 0))
        renderer.cameraSettings.antialiasing = .multisample4X
        let size = side * scale
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: size, height: size, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let device = MTLCreateSystemDefaultDevice(), let texture = device.makeTexture(descriptor: descriptor) else { throw CocoaError(.featureUnsupported) }
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        // The first frames still load the light the steel reflects.
        for _ in 0..<4 {
            await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in
                do {
                    try renderer.updateAndRender(deltaTime: 1 / 60, cameraOutput: output, onComplete: { _ in next.resume() })
                } catch {
                    next.resume()
                }
            }
        }
        return try reduced(texture, size: size)
    }

    private static func reduced(_ texture: any MTLTexture, size: Int) throws -> CGImage {
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        texture.getBytes(&bytes, bytesPerRow: size * 4, from: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0)
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let large = CGContext(data: &bytes, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: space, bitmapInfo: info)?.makeImage(),
              let small = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info)
        else { throw CocoaError(.coderInvalidValue) }
        small.interpolationQuality = .high
        small.draw(large, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let image = small.makeImage() else { throw CocoaError(.coderInvalidValue) }
        return image
    }

    private static func write(_ image: CGImage, as name: String) throws {
        let url = folder.appending(path: "\(name).png")
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(file, image, nil)
        guard CGImageDestinationFinalize(file) else { throw CocoaError(.fileWriteUnknown) }
    }
}
#endif
