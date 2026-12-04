import SwiftUI

/// One line, from the top: SHARPIT's only interruption for a background event — a sync
/// starting, failing, or a health send going through.
///
/// A single slot, not a stack (`docs/adr/0008`): two things happening at once is rare enough
/// that showing the latest is enough, and a queue of toasts reads as noise on a screen built
/// around one causal column. A toast never carries information the athlete must act on —
/// that stays a screen or a footer — it only says something is in progress or just failed.
/// What earns one is listed in `docs/adr/0050`.
@MainActor
@Observable
final class SharpitToastCenter {
    struct Toast: Identifiable, Equatable {
        let id: UUID
        var message: String
        var symbol: String
        var tone: SharpitToastTone
    }

    private(set) var current: Toast?
    private var dismissTask: Task<Void, Never>?

    /// Shows a toast and returns a token. A caller keeps the token and passes it back to
    /// `dismiss(_:)`, so it only ever clears the toast it put up — never one a later event
    /// already replaced it with.
    @discardableResult
    func show(
        _ message: String,
        symbol: String,
        tone: SharpitToastTone = .syncing,
        autoDismissAfter: TimeInterval? = 2.5
    ) -> UUID {
        dismissTask?.cancel()
        let id = UUID()
        current = Toast(id: id, message: Self.brief(message), symbol: symbol, tone: tone)
        if let autoDismissAfter {
            dismissTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(autoDismissAfter))
                guard !Task.isCancelled else { return }
                self?.dismiss(id)
            }
        }
        return id
    }

    /// A toast is one line (`docs/adr/0050`): the fact a message opens on, without the advice
    /// that follows it or its full stop — « Pas de connexion internet », not the whole sentence a
    /// page gives. The page keeps the long form.
    nonisolated static func brief(_ message: String) -> String {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = trimmed.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? trimmed
        let sentence = first.range(of: ". ").map { String(first[..<$0.lowerBound]) } ?? first
        return sentence.hasSuffix(".") && !sentence.hasSuffix("..") ? String(sentence.dropLast()) : sentence
    }

    /// Clears the toast only when `token` is still the one showing.
    func dismiss(_ token: UUID) {
        guard current?.id == token else { return }
        dismissCurrent()
    }

    /// Clears whatever is showing, regardless of who put it up — a tap on the toast itself.
    func dismissCurrent() {
        dismissTask?.cancel()
        current = nil
    }
}

enum SharpitToastTone: Equatable {
    case syncing
    case success
    case error
    case info

    var symbolColor: Color {
        switch self {
        case .syncing, .success, .info: SharpitColor.primary
        case .error: SharpitColor.signalRisk
        }
    }
}

/// The toast's pill, as the system's own (« Mode silencieux », « Copié »): a glyph and one line on
/// Liquid Glass, which floats over the content and answers the finger (`docs/adr/0050`). Under
/// Reduce Transparency, and before iOS 26, the opaque card. One line, never cut: a message is
/// written short (`SharpitToastCenter.brief`), and only a long name shrinks it a little.
struct SharpitToastView: View {
    let toast: SharpitToastCenter.Toast

    var body: some View {
        HStack(spacing: SharpitSpacing.xs) {
            Group {
                if toast.tone == .syncing {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: toast.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(toast.tone.symbolColor)
                }
            }
            .frame(width: 20, height: 20)

            Text(toast.message)
                .font(SharpitTypography.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .frame(minHeight: 44)
        .sharpitGlassControl(in: Capsule(), fallback: SharpitColor.card)
        .padding(.horizontal, SharpitSpacing.md)
        .accessibilityElement(children: .combine)
    }
}

/// Hosts the one toast the app shows, pinned under the status bar. `RootView` mounts this
/// above the `TabView`, and again on the Paramètres sheet (sheets cover the tab overlay).
///
/// Swipe up follows the finger and dismisses past ~40 % height or on a fast flick
/// (`SharpitBannerDismiss`); downward drag rubber-bands. Reduce Motion: fade only.
struct SharpitToastHost: View {
    let center: SharpitToastCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOffset: CGFloat = 0
    @State private var bannerHeight: CGFloat = 48

    var body: some View {
        VStack(spacing: 0) {
            if let toast = center.current {
                SharpitToastView(toast: toast)
                    .padding(.top, SharpitSpacing.xs)
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(key: BannerHeightKey.self, value: geo.size.height)
                        }
                    )
                    .onPreferenceChange(BannerHeightKey.self) { bannerHeight = max($0, 1) }
                    .offset(y: reduceMotion ? 0 : dragOffset)
                    .opacity(reduceMotion && dragOffset < 0 ? max(0, 1 + dragOffset / max(bannerHeight, 1)) : 1)
                    .gesture(dismissDrag)
                    // In and out by the same path, from under the status bar; leaving is quicker than
                    // arriving, since the athlete is no longer reading it.
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .opacity
                                    .combined(with: .offset(y: -12))
                                    .combined(with: .scale(scale: 0.96, anchor: .top)),
                                removal: .opacity
                                    .combined(with: .offset(y: -12))
                                    .animation(.easeOut(duration: 0.18))
                            )
                    )
                    .onTapGesture { center.dismissCurrent() }
                    .onChange(of: toast.id) { _, _ in dragOffset = 0 }
            }
            Spacer(minLength: 0)
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.94), value: center.current)
        .allowsHitTesting(center.current != nil)
    }

    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                if reduceMotion {
                    // Track upward intent only; dismiss is a fade on end.
                    dragOffset = min(0, value.translation.height)
                    return
                }
                dragOffset = SharpitBannerDismiss.offset(
                    translationY: value.translation.height,
                    height: bannerHeight
                )
            }
            .onEnded { value in
                let shouldClose = SharpitBannerDismiss.shouldDismiss(
                    height: bannerHeight,
                    translationY: value.translation.height,
                    velocityY: value.velocity.height
                )
                if shouldClose {
                    if reduceMotion {
                        withAnimation(SharpitMotion.fade) {
                            center.dismissCurrent()
                            dragOffset = 0
                        }
                    } else {
                        withAnimation(SharpitMotion.reveal) {
                            dragOffset = -bannerHeight * 1.2
                        }
                        center.dismissCurrent()
                        dragOffset = 0
                    }
                } else {
                    withAnimation(SharpitMotion.reveal) {
                        dragOffset = 0
                    }
                }
            }
    }
}

private struct BannerHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 48
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

extension View {
    /// Bridges a `ProviderSyncStore` to the app's one toast slot: visible while a pull is
    /// under way or just failed, silent the rest of the time — a settled sync is not news:
    /// the page it refreshed already says it (`docs/adr/0050`).
    func sharpitSyncToast(_ sync: ProviderSyncStore?) -> some View {
        modifier(SharpitSyncToastModifier(sync: sync))
    }
}

private struct SharpitSyncToastModifier: ViewModifier {
    let sync: ProviderSyncStore?

    @Environment(SharpitToastCenter.self) private var toastCenter
    @State private var token: UUID?

    func body(content: Content) -> some View {
        content.onChange(of: sync?.state) { _, state in
            switch state {
            case .syncing:
                token = toastCenter.show(
                    String(localized: "Synchronisation…"),
                    symbol: "arrow.triangle.2.circlepath",
                    tone: .syncing,
                    autoDismissAfter: nil
                )
            case .failed:
                token = toastCenter.show(
                    String(localized: "Synchronisation impossible"),
                    symbol: "exclamationmark.triangle.fill",
                    tone: .error,
                    autoDismissAfter: 3.5
                )
            case .idle, nil:
                // A failure stays its own time: only the pull's spinner is taken down.
                if let token, toastCenter.current?.tone == .syncing { toastCenter.dismiss(token) }
                token = nil
            }
        }
    }
}
