import Observation
import SwiftUI

/// The guided strength session running in the app, one at a time (`docs/adr/0030`). It lives
/// above the tabs, not in the screen that started it, so « Réduire » only slides it away: the
/// sets, the rest and the clock keep going while the athlete looks elsewhere, and the bar
/// above the tabs brings it back.
@Observable
@MainActor
final class GuidedWorkoutDock {
    struct Active: Identifiable {
        let id = UUID()
        let session: GuidedStrengthSession
        let finish: GuidedStrengthFinishContext
    }

    private(set) var active: Active?
    private(set) var isMinimized = false
    private let kept: GuidedSessionKeep

    init(kept: GuidedSessionKeep = .shared) {
        self.kept = kept
    }

    /// Starts a session, or brings back the one already running: two at once would split the sets.
    func start(_ session: GuidedStrengthSession, finish: GuidedStrengthFinishContext) {
        if active == nil {
            active = Active(session: session, finish: finish)
            kept.save(session)
        }
        isMinimized = false
    }

    /// The running session as it is now, written down so an app killed mid-session loses no set.
    func keep(_ session: GuidedStrengthSession) {
        guard active != nil else { return }
        kept.save(session)
    }

    /// At launch: the session the app was killed in comes back in the bar above the tabs.
    func restore(finish: GuidedStrengthFinishContext, now: Date = .now) {
        guard active == nil, let session = kept.load(now: now) else { return }
        active = Active(session: session, finish: finish)
        isMinimized = true
    }

    func minimize() {
        guard active != nil else { return }
        isMinimized = true
    }

    func expand() { isMinimized = false }

    /// Saved or quit: the session is gone.
    func end() {
        active = nil
        isMinimized = false
        kept.clear()
    }
}

/// The running session on disk (`docs/adr/0030`'s open point): Application Support, protected
/// until first unlock and out of device backups, as the onboarding draft is.
nonisolated struct GuidedSessionKeep: Sendable {
    let fileURL: URL
    /// A session started longer ago than this was abandoned, not interrupted.
    static let maximumAge: TimeInterval = 12 * 3600

    static let shared = GuidedSessionKeep(
        fileURL: (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appending(path: "GuidedSession.json")
    )

    @MainActor
    func load(now: Date = .now) -> GuidedStrengthSession? {
        guard let data = try? Data(contentsOf: fileURL),
              let session = try? JSONDecoder().decode(GuidedStrengthSession.self, from: data) else { return nil }
        guard now.timeIntervalSince(session.startedAt) < Self.maximumAge else {
            clear()
            return nil
        }
        return session
    }

    @MainActor
    func save(_ session: GuidedStrengthSession) {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(session).write(
                to: fileURL,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
            // An atomic write replaces the file and drops the flag.
            BackupExclusion.exclude(fileURL)
        } catch {
            // A convenience: a failed write only means a kill loses the session, as before.
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

/// Mounts the running session over the app as a sheet, and its bar above the tabs. The sheet is a
/// view that slides, not a system `.sheet`: closing one destroys its view, and with it the sets,
/// the rest, the clock and the heart-rate sensor. Dragged down by its header, it follows the finger
/// and past `GuidedWorkoutSheetDrag` slides into the bar; short of it, it comes back.
struct GuidedWorkoutDockHost: ViewModifier {
    let dock: GuidedWorkoutDock
    @State private var dragOffset: CGFloat = 0

    func body(content: Content) -> some View {
        accessory(content)
            .overlay {
                if let active = dock.active {
                    GeometryReader { proxy in
                        ZStack(alignment: .top) {
                            Color.black.opacity(dock.isMinimized ? 0 : 0.25)
                                .ignoresSafeArea()
                                .allowsHitTesting(false)
                            sheet(active)
                                .offset(y: dock.isMinimized ? proxy.size.height + proxy.safeAreaInsets.bottom + 40 : dragOffset)
                        }
                    }
                    .transition(.move(edge: .bottom))
                }
            }
            .animation(SharpitMotion.reveal, value: dock.isMinimized)
            .animation(SharpitMotion.reveal, value: dock.active?.id)
            .environment(dock)
    }

    private func sheet(_ active: GuidedWorkoutDock.Active) -> some View {
        GuidedStrengthWorkoutView(session: active.session, finish: active.finish)
            .id(active.id)
            .safeAreaPadding(.top, GuidedWorkoutSheetDrag.grabberRoom)
            .background(SharpitCanvasBackground().ignoresSafeArea(edges: .bottom))
            // Rounded at the top only: the mask runs past the foot so the canvas reaches the screen's edge.
            .mask {
                UnevenRoundedRectangle(topLeadingRadius: 38, topTrailingRadius: 38, style: .continuous)
                    .padding(.bottom, -200)
            }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(SharpitColor.outline)
                    .frame(width: 36, height: 5)
                    .padding(.top, 6)
                    .accessibilityHidden(true)
            }
            .padding(.top, 8)
            .simultaneousGesture(headerDrag)
            .allowsHitTesting(!dock.isMinimized)
            .accessibilityHidden(dock.isMinimized)
            .accessibilityAction(named: Text("Réduire la séance")) { dock.minimize() }
            .accessibilityAction(.escape) { dock.minimize() }
    }

    /// Only a drag that starts on the header moves the sheet: below it the page scrolls.
    private var headerDrag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard GuidedWorkoutSheetDrag.startsOnHeader(value.startLocation.y) else { return }
                dragOffset = max(0, value.translation.height)
            }
            .onEnded { value in
                let minimizes = GuidedWorkoutSheetDrag.startsOnHeader(value.startLocation.y)
                    && GuidedWorkoutSheetDrag.minimizes(
                        translation: value.translation.height,
                        predicted: value.predictedEndTranslation.height
                    )
                SharpitMotion.run {
                    if minimizes { dock.minimize() }
                    dragOffset = 0
                }
            }
    }

    /// The system's bar above the tabs (iOS 26.1), else a glass capsule floating over them.
    @ViewBuilder
    private func accessory(_ content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: dock.isMinimized) { bar }
        } else {
            content.overlay(alignment: .bottom) {
                if dock.isMinimized {
                    bar
                        .frame(minHeight: SharpitSpacing.rowHeight)
                        .sharpitGlassCapsule()
                        .padding(.horizontal, SharpitSpacing.pageInset)
                        // shortcut: clears the iPhone tab bar by a fixed height; revisit if the bar's height changes.
                        .padding(.bottom, 64)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    @ViewBuilder private var bar: some View {
        if let active = dock.active {
            GuidedWorkoutAccessory(session: active.session) { dock.expand() }
        }
    }
}

/// When a drag on the session's header lets the sheet go.
enum GuidedWorkoutSheetDrag {
    /// The grabber's room above the navigation bar.
    static let grabberRoom: CGFloat = 12
    /// The grabber and the navigation bar.
    static let headerHeight: CGFloat = 72

    static func startsOnHeader(_ y: CGFloat) -> Bool { y <= headerHeight }

    /// Past a third of a short screen, or flung down.
    static func minimizes(translation: CGFloat, predicted: CGFloat) -> Bool {
        translation > 140 || predicted > 320
    }
}

/// « Renfo · 12:34 » above the tabs while a session runs out of sight; a tap brings it back.
struct GuidedWorkoutAccessory: View {
    let session: GuidedStrengthSession
    let onExpand: () -> Void

    var body: some View {
        Button(action: onExpand) {
            HStack(spacing: SharpitSpacing.sm) {
                Image(systemName: "dumbbell")
                    .foregroundStyle(SharpitColor.foreground)
                Text(session.title)
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1)
                Spacer(minLength: SharpitSpacing.xs)
                TimelineView(.periodic(from: session.startedAt, by: 1)) { context in
                    Text(PlannedSessionFormat.elapsedClock(Int(context.date.timeIntervalSince(session.startedAt))))
                        .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline, digits: true))
                        .foregroundStyle(SharpitColor.foreground)
                        .monospacedDigit()
                }
                Image(systemName: "chevron.up")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
            .padding(.horizontal, SharpitSpacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Séance en cours : \(session.title)"))
        .accessibilityHint("Rouvre la séance")
    }
}
