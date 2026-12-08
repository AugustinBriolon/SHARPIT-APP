import SwiftUI

/// A question sheet opens at the height of what it asks (`docs/adr/0053`), not at full height
/// over a page of white: each part of it reports its height (`sharpitSheetPart()`), the sheet adds
/// them up with the bottom safe area (`sharpitFittedDetents()`), and follows when a part grows —
/// details unfolded, an error line. A sheet taller than the screen stops at the large detent.
extension View {
    /// Counts this view's height in the height its sheet opens to.
    func sharpitSheetPart() -> some View {
        background {
            GeometryReader { geo in
                Color.clear.preference(key: SheetFitHeightKey.self, value: geo.size.height)
            }
        }
    }

    /// Opens the sheet at the summed height of its parts, and lets it be pulled to large.
    func sharpitFittedDetents() -> some View {
        modifier(SharpitFittedDetents())
    }
}

private struct SheetFitHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}

private struct SharpitFittedDetents: ViewModifier {
    @State private var parts: CGFloat = 0
    @State private var bottomInset: CGFloat = 0
    @State private var detent: PresentationDetent = .medium

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
            .onPreferenceChange(SheetFitHeightKey.self) { height in
                parts = height
                SharpitMotion.run(SharpitMotion.reveal) { detent = fitted }
            }
            .presentationDetents(parts > 0 ? [fitted, .large] : [.medium], selection: $detent)
    }

    private var fitted: PresentationDetent {
        .height(SharpitFittedSheetReadout.height(parts: parts, bottomInset: bottomInset))
    }
}

nonisolated enum SharpitFittedSheetReadout {
    /// The parts plus the home indicator's band, rounded up so a sub-point change does not move it.
    static func height(parts: CGFloat, bottomInset: CGFloat) -> CGFloat {
        (parts + bottomInset).rounded(.up)
    }
}

/// The save of a sheet that writes on every answer, said as the app's toast inside the sheet — the
/// root's toast sits under a presented sheet. « Enregistré » when it lands, the cause when it fails
/// for good; nothing while it is on its way.
struct SharpitSaveToast: ViewModifier {
    let status: SubjectiveSaveStatus
    @State private var center = SharpitToastCenter()

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) { SharpitToastHost(center: center) }
            .onChange(of: status) { _, status in
                switch status {
                case .saved:
                    center.show(String(localized: "Enregistré"), symbol: "checkmark.circle.fill", tone: .success, autoDismissAfter: 1.6)
                case .failed(let message):
                    center.show(message, symbol: "exclamationmark.triangle.fill", tone: .error, autoDismissAfter: 3.5)
                case .idle, .saving:
                    break
                }
            }
    }
}

extension View {
    func sharpitSaveToast(_ status: SubjectiveSaveStatus) -> some View {
        modifier(SharpitSaveToast(status: status))
    }
}
