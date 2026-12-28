import SwiftUI

/// Liquid Glass, reserved for Apple chrome.
///
/// ADR-041 draws the line here: the tab bar, the navigation bar, toolbar controls and the
/// controls floating over scrolled content (the coach's composer) are glass, while content
/// surfaces use `sharpitSurface(_:)`. Glass behind a plate
/// made the brand colors translucent and put a third surface language on screen.
extension View {
    /// A toolbar-level control — the only place content-adjacent glass is allowed.
    func sharpitGlassCapsule() -> some View {
        modifier(SharpitGlassShapeModifier(shape: Capsule(), fallback: SharpitColor.tile))
    }

    /// A circular toolbar-level control in liquid glass.
    func sharpitGlassCircle() -> some View {
        modifier(SharpitGlassShapeModifier(shape: Circle(), fallback: SharpitColor.tile))
    }
}

extension View {
    /// A control floating over content the athlete scrolls under — the coach's composer, as
    /// Messages draws its own. Interactive glass answers the finger; a tint marks the one
    /// action that is live. Falls back to the flat fill it replaces before iOS 26.
    func sharpitGlassControl<S: Shape>(in shape: S, tint: Color? = nil, fallback: Color) -> some View {
        modifier(SharpitGlassControlModifier(shape: shape, tint: tint, fallback: fallback))
    }
}

struct ScrollUnderGlass: ViewModifier {
    /// No fade under the bar: for a page whose bar is only floating buttons.
    var hidesTopEdge = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectHidden(hidesTopEdge, for: .top)
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        } else {
            content
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        }
    }
}

/// Toolbar glass that drops blur when Reduce Transparency is on.
private struct SharpitGlassShapeModifier<S: Shape>: ViewModifier {
    let shape: S
    let fallback: Color
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(fallback, in: shape)
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
        }
    }
}

private struct SharpitGlassControlModifier<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color?
    let fallback: Color
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(tint ?? fallback, in: shape)
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            content.background(tint ?? fallback, in: shape)
        }
    }
}
