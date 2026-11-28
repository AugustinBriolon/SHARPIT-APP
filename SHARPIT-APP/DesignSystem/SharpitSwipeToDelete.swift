import SwiftUI
import UIKit

/// A row that slides left to reveal a destructive action at its trailing edge, for rows a `List`
/// cannot hold (a card's own lines). The action is the bin alone, no tile and no red
/// slab (the athlete's call, 2026-11-28); it only reveals itself: the caller asks before it removes
/// anything. Dragging back, or tapping the row, closes it.
struct SharpitSwipeToDelete<Content: View>: View {
    let actionTitle: String
    let onDelete: () -> Void
    @ViewBuilder var content: Content

    @State private var offset: CGFloat = 0
    @State private var isOpen = false

    private let revealWidth: CGFloat = 56

    var body: some View {
        ZStack(alignment: .trailing) {
            deleteButton
            content
                .frame(maxWidth: .infinity)
                .background(SharpitColor.card)
                .contentShape(.rect)
                .onTapGesture { if isOpen { close() } }
                // UIKit's pan, not a SwiftUI drag: it only begins on a horizontal move, so the page
                // still scrolls, and once it begins it cancels the touch under the finger — the row
                // follows the finger, and a SwiftUI drag let the tick it started on fire as a tap.
                .gesture(SharpitHorizontalPan(onChange: track, onEnd: settle))
                // Last, so the row's hit area moves with it and leaves the revealed action tappable.
                .offset(x: offset)
        }
        .clipped()
        .accessibilityAction(named: actionTitle) { onDelete() }
    }

    private var deleteButton: some View {
        Button {
            close()
            onDelete()
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(SharpitColor.destructive)
                .frame(width: revealWidth)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(isOpen || offset < 0 ? 1 : 0)
        .accessibilityHidden(true)
    }

    private func track(_ translation: CGFloat) {
        let resting = isOpen ? -revealWidth : 0
        offset = min(0, max(resting + translation, -revealWidth * 1.4))
    }

    /// Opens past half the action's width, counting where the finger's speed would carry the row.
    private func settle(_ translation: CGFloat, _ velocity: CGFloat) {
        let resting = isOpen ? -revealWidth : 0
        let landing = resting + translation + velocity * 0.2
        if landing < -revealWidth / 2 { open() } else { close() }
    }

    private func open() {
        SharpitMotion.run(SharpitMotion.selection) {
            isOpen = true
            offset = -revealWidth
        }
    }

    private func close() {
        SharpitMotion.run(SharpitMotion.selection) {
            isOpen = false
            offset = 0
        }
    }
}

/// A pan that begins only when the finger moves more sideways than up or down.
private struct SharpitHorizontalPan: UIGestureRecognizerRepresentable {
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat, CGFloat) -> Void

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translation = recognizer.translation(in: recognizer.view).x
        switch recognizer.state {
        case .changed:
            onChange(translation)
        case .ended, .cancelled, .failed:
            onEnd(translation, recognizer.velocity(in: recognizer.view).x)
        default:
            break
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }
}
