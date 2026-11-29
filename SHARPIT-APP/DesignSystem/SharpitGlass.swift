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

extension View {
    /// A screen's docked action, floating over the content scrolled under it: glass on
    /// iOS 26 and later — prominent and tinted for the forward action — bordered before.
    @ViewBuilder
    func sharpitGlassButton(prominent: Bool) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else if prominent {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }
}

extension View {
    /// A labelled control in a row of glass chips — Résumé's mode, Journal and weather under
    /// the date. Glass because the row floats over the scrolled fold.
    /// Drawn at 34 pt so the row stays light under the date; the tap still gets Apple's 44.
    func sharpitGlassChip() -> some View {
        self
            .font(SharpitTypography.meta.weight(.semibold))
            .padding(.horizontal, SharpitSpacing.sm)
            .frame(minHeight: 34)
            .sharpitGlassControl(in: Capsule(), fallback: SharpitColor.tile)
            .padding(.vertical, (SharpitSpacing.minimumTouchTarget - 34) / 2)
            .contentShape(Rectangle())
    }
}

extension View {
    /// The track of a row of choices (`SharpitSegmentedChoice`, `SharpitSegmentedControl`): Liquid
    /// Glass under the ink of the chosen one (the athlete's call, 2026-11-29 — home-made controls
    /// take the system's material, as its own segmented control does). Flat under Reduce Transparency.
    func sharpitGlassTrack<S: Shape>(in shape: S) -> some View {
        modifier(SharpitGlassShapeModifier(shape: shape, fallback: SharpitColor.tile))
    }
}

/// Groups glass controls so they share one sampling region and blend as they move —
/// a button sliding in beside the field melts out of it rather than popping.
struct SharpitGlassGroup<Content: View>: View {
    var spacing: CGFloat = SharpitSpacing.xs
    @ViewBuilder let content: Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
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

struct LiquidNavChrome: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        // iOS 26 keeps the system's Liquid Glass bar: a forced material there covers the large
        // title (Résumé's date read blurred at rest). Before it, a visible fill — regular, since
        // ultraThin let coach prose bleed through toolbar icons on scroll.
        if #available(iOS 26.0, *) {
            content
        } else {
            content
                .toolbarBackground(.regularMaterial, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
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

/// A screen's name written in the bar's own row, left of its buttons, as the mock-ups set it:
/// plain text, never a glass pill.
struct SharpitBarTitle: ToolbarContent {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) { label }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { label }
        }
    }

    private var label: some View {
        Text(title)
            .font(SharpitTypography.system(size: 32, weight: .semibold, relativeTo: .largeTitle))
            .tracking(-0.8)
            .foregroundStyle(SharpitColor.foreground)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }
}

/// Splits two trailing bar buttons into separate glass circles; nothing before iOS 26.
struct SharpitBarGap: ToolbarContent {
    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
    }
}

/// A status shown in the bar, not a button: on iOS 26 it sits on the page without the glass
/// capsule a bar item is given, which read as a button holding a tag.
struct SharpitBarBadge<Content: View>: ToolbarContent {
    @ViewBuilder let content: () -> Content

    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarTrailing, content: content)
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarTrailing, content: content)
        }
    }
}
