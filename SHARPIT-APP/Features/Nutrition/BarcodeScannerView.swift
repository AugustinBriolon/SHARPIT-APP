import AVFoundation
import SwiftUI
import Vision
import VisionKit

/// The camera reading a food's barcode, through VisionKit's live scanner. Images never leave
/// the iPhone: only the digits read go to the server, which asks Open Food Facts.
struct BarcodeScannerView: UIViewControllerRepresentable {
    /// The frame the page draws, in the scanner's bounds: the only region read.
    let aim: CGRect
    let onCode: (String) -> Void

    /// The iPhone can scan at all: a camera and the Neural Engine. The scan button is offered
    /// on this alone, so an athlete who refused the camera is told why instead of losing it.
    static var isSupported: Bool { DataScannerViewController.isSupported }

    /// The lamp, for a label in a dim cupboard. The scanner holds the camera, so the lamp is
    /// switched on the same device; false when the iPhone has none or it cannot be reached.
    @discardableResult
    static func setTorch(_ isOn: Bool) -> Bool {
        guard let camera = AVCaptureDevice.default(for: .video), camera.hasTorch,
              (try? camera.lockForConfiguration()) != nil
        else { return false }
        camera.torchMode = isOn ? .on : .off
        camera.unlockForConfiguration()
        return true
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .upce, .code128])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    /// Started here rather than when made: the scanner only runs once its view is on screen.
    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onCode = onCode
        if scanner.regionOfInterest != aim { scanner.regionOfInterest = aim }
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        setTorch(false)
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String) -> Void
        /// One code per sighting: the scanner reports the same label many times a second.
        private var lastCode: String?

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            report(addedItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            lastCode = nil
            report([item])
        }

        private func report(_ items: [RecognizedItem]) {
            for item in items {
                guard case .barcode(let barcode) = item,
                      let code = FoodBarcode.normalized(barcode.payloadStringValue),
                      code != lastCode
                else { continue }
                lastCode = code
                onCode(code)
                return
            }
        }
    }
}
