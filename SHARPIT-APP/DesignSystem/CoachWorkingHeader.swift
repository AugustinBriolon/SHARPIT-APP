import SwiftUI

/// A full-width action in the brand's three weights (ADR-085): ink for the screen's one main
/// action, lime for a positive live action (Pause, Valider), neutral chip for a secondary one.
/// 52 pt tall, 16 pt continuous corner, an optional circled glyph after the title.
struct SharpitPrimaryButton: View {
    enum Style {
        case primary
        case accent
        case secondary
    }

    let title: String
    var style: Style = .primary
    var trailingSymbol: String? = nil
    var isBusy = false
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: SharpitSpacing.xs) {
                if isBusy { ProgressView().tint(foreground) }
                Text(title)
                    .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .headline))
                if let trailingSymbol {
                    Image(systemName: trailingSymbol)
                        .font(.system(size: 20, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                }
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: SharpitSpacing.controlHeight)
            .background(background, in: Capsule())
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .animation(SharpitMotion.fade, value: isEnabled)
    }

    private var foreground: Color {
        guard isEnabled else { return SharpitColor.slate }
        switch style {
        case .primary: return SharpitColor.primaryForeground
        case .accent: return SharpitColor.primaryForeground
        case .secondary: return SharpitColor.foreground
        }
    }

    private var background: Color {
        guard isEnabled else { return SharpitColor.tile }
        switch style {
        case .primary: return SharpitColor.primary
        case .accent: return SharpitColor.primary
        case .secondary: return SharpitColor.tile
        }
    }
}

/// « + Ajouter une série »: a dashed outline that reads as a place for something new.
struct SharpitDashedAddButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .labelStyle(.titleAndIcon)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .body))
                .foregroundStyle(SharpitColor.slate)
                .frame(maxWidth: .infinity, minHeight: SharpitSpacing.rowHeight)
                .overlay(
                    RoundedRectangle(cornerRadius: SharpitRadius.row, style: .continuous)
                        .strokeBorder(SharpitColor.slate.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                )
                .contentShape(RoundedRectangle(cornerRadius: SharpitRadius.row, style: .continuous))
        }
        .buttonStyle(.sharpitPressable)
    }
}

/// A page's action at its foot with nothing around it: the button alone, across the width.
/// One action never takes a container (the athlete's call, 2026-11-29, extending Nutrition's of
/// 2026-11-17): only two or more share a glass bar (`SharpitActionDock`).
struct SharpitBareActions<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: SharpitSpacing.xs) { content }
            .padding(.horizontal, SharpitSpacing.md)
            .padding(.bottom, SharpitSpacing.xs)
    }
}

/// Two actions or more, docked at a sheet's foot in one glass bar floating over the scrolled
/// content. A single action goes in `SharpitBareActions` instead.
/// It counts what it is given: a content that comes down to one view (a phase showing a single
/// button) stands bare, as `SharpitBareActions` would.
struct SharpitActionDock<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Group(subviews: content) { subviews in
            if subviews.count > 1 {
                VStack(spacing: SharpitSpacing.xs) { subviews }
                    .padding(8)
                    .sharpitGlassControl(in: RoundedRectangle(cornerRadius: 34, style: .continuous), fallback: SharpitColor.tile)
                    .padding(.horizontal, SharpitSpacing.md)
                    .padding(.bottom, SharpitSpacing.xs)
            } else {
                SharpitBareActions { subviews }
            }
        }
    }
}

extension View {
    /// A placeholder row breathing while the coach works, each a beat after the one above.
    /// Still under Reduce Motion.
    func sharpitPlaceholderPulse(index: Int) -> some View {
        modifier(PlaceholderPulse(index: index))
    }
}

private struct PlaceholderPulse: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .phaseAnimator(reduceMotion || SharpitPower.shared.isLow ? [1.0] : [1.0, 0.45]) { row, opacity in
                row.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 0.9).delay(Double(index) * 0.15)
            }
            .accessibilityHidden(true)
    }
}
