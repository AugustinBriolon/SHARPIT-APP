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
    /// The work under way the toast speaks of, and since when.
    private var work: (token: UUID, since: ContinuousClock.Instant)?
    /// A ring that closed as soon as it opened would read as a flash.
    static let shortestWork: Duration = .milliseconds(700)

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

    /// Something starts that will end well or badly: its ring turns until `settle` closes it.
    @discardableResult
    func begin(_ message: String) -> UUID {
        let token = show(message, symbol: "", tone: .syncing, autoDismissAfter: nil)
        work = (token, .now)
        return token
    }

    /// The same toast says how it ended (`docs/adr/0095`): the ring closes on a check or a warning. Swept
    /// away meanwhile, or taken by something newer, a success stays unsaid; a failure is always said.
    func settle(_ token: UUID?, _ message: String, tone: SharpitToastTone) {
        let isShowing = token != nil && current?.id == token
        guard isShowing || tone == .error else { return }
        let end = { [weak self] in
            guard let self else { return }
            work = nil
            show(message, symbol: tone == .error ? "exclamationmark" : "checkmark", tone: tone, autoDismissAfter: tone == .error ? 3.5 : 1.8)
        }
        guard isShowing, let work, work.token == token else { return end() }
        let left = Self.shortestWork - (.now - work.since)
        guard left > .zero else { return end() }
        Task { [weak self] in
            try? await Task.sleep(for: left)
            guard self?.current?.id == token || tone == .error else { return }
            end()
        }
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

nonisolated enum SharpitToastTone: Equatable {
    case syncing
    case success
    case error
    case info

    @MainActor var symbolColor: Color {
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
///
/// One pill for the whole of a story (`docs/adr/0095`): the ring closes on its outcome, the words
/// change in place and the glass takes their width.
struct SharpitToastView: View {
    let toast: SharpitToastCenter.Toast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: SharpitSpacing.xs) {
            SharpitToastGlyph(tone: toast.tone, symbol: toast.symbol)
                .frame(width: 20, height: 20)

            Text(toast.message)
                .font(SharpitTypography.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .id(toast.message)
                .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace))
        }
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .frame(minHeight: 44)
        .clipShape(Capsule())
        .sharpitGlassControl(in: Capsule(), fallback: SharpitColor.card)
        .padding(.horizontal, SharpitSpacing.md)
        .accessibilityElement(children: .combine)
        // The pill stays: VoiceOver is told that what it says has changed.
        .onChange(of: toast.message, initial: true) { _, message in
            AccessibilityNotification.Announcement(message).post()
        }
    }
}

/// An open ring that turns while something is under way, closes when it ends, and draws how: a check,
/// or a warning. A toast that only tells something keeps its own symbol.
private struct SharpitToastGlyph: View {
    let tone: SharpitToastTone
    let symbol: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDrawn = false

    private var isWorking: Bool { tone == .syncing }
    private var isRing: Bool { tone != .info }

    var body: some View {
        ZStack {
            if isRing {
                TimelineView(.animation(paused: !isWorking || reduceMotion)) { time in
                    Circle()
                        .trim(from: 0, to: isWorking ? 0.72 : 1)
                        .stroke(tone.symbolColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9 * 360))
                }
                .padding(1)
                SharpitToastMark(isWarning: tone == .error)
                    .trim(from: 0, to: isDrawn ? 1 : 0)
                    .stroke(tone.symbolColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    .opacity(isDrawn ? 1 : 0)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tone.symbolColor)
                    .transition(.opacity)
            }
        }
        // A failure shakes its head, once.
        .keyframeAnimator(initialValue: CGFloat.zero, trigger: tone == .error) { content, x in
            content.offset(x: tone == .error && !reduceMotion ? x : 0)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(0, duration: 0.22)
                SpringKeyframe(-3, duration: 0.08)
                SpringKeyframe(3, duration: 0.1)
                SpringKeyframe(0, duration: 0.18)
            }
        }
        .onChange(of: tone, initial: true) { _, tone in
            isDrawn = false
            guard tone == .success || tone == .error else { return }
            // The ring first, then what it closes on.
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.26).delay(0.18)) { isDrawn = true }
        }
        .accessibilityHidden(true)
    }
}

/// A check or an exclamation mark in one stroke each, so that it can be drawn.
nonisolated private struct SharpitToastMark: Shape {
    let isWarning: Bool

    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
        return Path { path in
            if isWarning {
                path.move(to: at(0.5, 0.28))
                path.addLine(to: at(0.5, 0.54))
                path.move(to: at(0.5, 0.71))
                path.addLine(to: at(0.5, 0.715))
            } else {
                path.move(to: at(0.31, 0.52))
                path.addLine(to: at(0.45, 0.65))
                path.addLine(to: at(0.69, 0.37))
            }
        }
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
    /// Bridges a `ProviderSyncStore` to the app's one toast: it turns while a pull is under way, then
    /// says in the same place that it landed, or did not (`docs/adr/0095`).
    func sharpitSyncToast(_ sync: ProviderSyncStore?) -> some View {
        modifier(SharpitSyncToastModifier(sync: sync))
    }
}

private struct SharpitSyncToastModifier: ViewModifier {
    let sync: ProviderSyncStore?

    @Environment(SharpitToastCenter.self) private var toastCenter
    @State private var token: UUID?
    @State private var landed = 0

    func body(content: Content) -> some View {
        content.onChange(of: sync?.state) { _, state in
            switch state {
            case .syncing:
                landed = sync?.landed ?? 0
                token = toastCenter.begin(String(localized: "Synchronisation…"))
            case .failed:
                toastCenter.settle(token, String(localized: "Synchronisation impossible"), tone: .error)
                token = nil
            case .idle, nil:
                if let sync, sync.landed > landed {
                    toastCenter.settle(token, String(localized: "Synchronisé"), tone: .success)
                } else if let token {
                    // Left on the way: nothing ended.
                    toastCenter.dismiss(token)
                }
                token = nil
            }
        }
    }
}
