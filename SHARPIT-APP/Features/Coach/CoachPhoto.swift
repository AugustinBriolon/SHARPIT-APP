import PhotosUI
import SwiftUI
import UIKit

/// A photo joined to a coach question (a meal, a sore spot, a watch's screen).
///
/// Made small before it leaves — 1 024 pt on its long edge, JPEG — sent as an AI SDK file part
/// with the turn it belongs to, and never stored: the server keeps a `data-photo` marker in its
/// place (SHARPIT-WEBAPP ADR-215), which the bubble reads as « Photo ».
nonisolated enum CoachPhoto {
    static let markerType = "data-photo"
    static let longEdge: CGFloat = 1_024
    /// A meal to estimate is read as well smaller: a lighter upload for the same reading.
    static let mealLongEdge: CGFloat = 768
    /// The server refuses a data URL past 600 000 characters; base64 writes 4 for 3 bytes.
    static let maximumBytes = 420_000

    static var markerPart: [String: Any] { ["type": markerType, "data": [String: Any]()] }

    static func filePart(_ jpeg: Data) -> [String: Any] {
        ["type": "file", "mediaType": "image/jpeg", "url": dataURL(jpeg)]
    }

    /// The JPEG as the servers read it, in a coach turn or a meal to estimate.
    static func dataURL(_ jpeg: Data) -> String { "data:image/jpeg;base64,\(jpeg.base64EncodedString())" }

    /// What a photo sent without a word asks.
    static var questionWhenAlone: String { String(localized: "Que vois-tu sur cette photo ?") }

    /// The size a picture of `size` is sent at: its long edge brought down to `longEdge`, never up.
    static func sentSize(for size: CGSize, longEdge: CGFloat = longEdge) -> CGSize {
        let long = max(size.width, size.height)
        guard long > longEdge, long > 0 else { return size }
        let scale = longEdge / long
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    /// The picture as it is sent: resized, its metadata (place, device) gone with the redraw,
    /// compressed further until it fits. Nil for a picture that cannot be drawn.
    static func prepared(_ image: UIImage, longEdge: CGFloat = longEdge) -> Data? {
        let size = sentSize(for: image.size, longEdge: longEdge)
        guard size.width >= 1, size.height >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        for quality in [0.6, 0.45, 0.3, 0.2] {
            if let data = drawn.jpegData(compressionQuality: quality), data.count <= maximumBytes { return data }
        }
        return nil
    }
}

/// The photo waiting in the composer, or shown in a question's bubble.
struct CoachPhotoThumbnail: View {
    let jpeg: Data
    var side: CGFloat = 64
    var onRemove: (() -> Void)?

    var body: some View {
        if let image = UIImage(data: jpeg) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: side * 0.22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: side * 0.22, style: .continuous).strokeBorder(SharpitColor.outline, lineWidth: 1)
                }
                .overlay(alignment: .topTrailing) {
                    if let onRemove {
                        Button(action: onRemove) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(SharpitColor.primaryForeground)
                                .frame(width: 22, height: 22)
                                .background(SharpitColor.primary, in: Circle())
                                // 44 pt under the thumb around a 22 pt mark.
                                .frame(width: 44, height: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.sharpitPressable)
                        .offset(x: 14, y: -14)
                        .accessibilityLabel("Retirer la photo")
                    }
                }
                .accessibilityLabel("Photo jointe")
        }
    }
}

/// « Photo » where a stored question carried one: its bytes were never kept.
struct CoachPhotoMark: View {
    var body: some View {
        Label("Photo", systemImage: "photo")
            .font(SharpitTypography.meta)
            .foregroundStyle(SharpitColor.slate)
            .padding(.horizontal, SharpitSpacing.sm)
            .padding(.vertical, SharpitSpacing.xxs)
            .background(SharpitColor.tile, in: Capsule())
    }
}

/// The system camera, for one picture.
struct CoachCamera: UIViewControllerRepresentable {
    let onImage: (UIImage?) -> Void

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_: UIImagePickerController, context _: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onImage: (UIImage?) -> Void

        init(onImage: @escaping (UIImage?) -> Void) { self.onImage = onImage }

        func imagePickerController(
            _: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            onImage(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_: UIImagePickerController) { onImage(nil) }
    }
}
