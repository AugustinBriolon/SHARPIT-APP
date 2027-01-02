import StoreKit
import SwiftUI
import UIKit

/// Creates the logged STRENGTH activity and links it back to the planned session.
struct GuidedStrengthFinishContext {
    let client: any ActivityMutating
    /// Nil for a session started on its own (Activité's « Séance libre »): nothing to link.
    var linker: (any PlannedSessionLinking)? = nil
    let tokenProvider: () async throws -> String
    /// Called once the activity exists (and the link was attempted).
    var onFinished: (String) -> Void = { _ in }
}

/// The same view used to log a session by hand: no clock, no rest, no heart rate — the sets are
/// entered as they would be live, then handed back to the form that holds the day and the time.
struct GuidedStrengthLogging {
    let tokenProvider: () async throws -> String
    let onLogged: ([StrengthExerciseDraft]) -> Void
}

/// The session followed on the phone, one exercise at a time: its mannequin, the strip of the
/// session's exercises, then its sets on one card (the athlete's mock-up, 2026-12-05).
struct GuidedStrengthWorkoutView: View {
    @State private var session: GuidedStrengthSession
    /// Nil when the session is only being logged (`logging`).
    let finish: GuidedStrengthFinishContext?
    var logging: GuidedStrengthLogging?
    /// The exercise picker is open for a new exercise (at the end, or beside another) or a swap.
    @State private var pickerIntent: PickerIntent?
    /// Asked before it goes: an exercise's sets and a single set each wait for a confirmation.
    @State private var exerciseToRemove: String?
    @State private var setToRemove: UUID?
    /// Reordering in the page: everything leaves but the exercises, laid as a column with their names.
    @State private var isReordering = false
    /// The exercise lifted by the finger while reordering; its offset lives in its own row.
    @State private var liftedExercise: String?
    /// The pictures travel between the strip and the reorder column.
    @Namespace private var stripNamespace
    /// « Abandonner » asks first: the sets done so far are lost (the athlete's call, 2026-11-29).
    @State private var isConfirmingAbandon = false
    @State private var noteTarget: ExerciseNoteTarget?
    /// The exercise the page shows, picked in the strip. Nil follows the session's next set to do.
    @State private var selectedExercise: String?
    /// Which way the strip was turned (+1 forward, -1 back): the new exercise slides in from that side.
    @State private var turnDirection: CGFloat = 1
    /// The sheet scrolled over the whole hero: the mannequin holds still, nobody sees it move.
    @State private var heroIsCovered = false
    /// The exercise under the strip's fixed ring, as the strip scrolls; picked once the strip rests.
    @State private var stripCentre: String?
    @State private var stripIsMoving = false
    @State private var stripScroll = ScrollPosition()
    /// The page at its top: the hero is in front, so a finger turns the mannequin. Scrolled, the page
    /// is in front and slides over it. At the top the two do not overlap, so the swap never shows.
    @State private var heroTakesTouches = true

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(ShellRouter.self) private var router: ShellRouter?
    /// When « Terminer » was tapped: the session's end, for its recap.
    @State private var endedAt: Date?
    @Environment(\.requestReview) private var requestReview
    /// Nil when shown on its own (the design gallery): then it is a plain cover.
    @Environment(GuidedWorkoutDock.self) private var dock: GuidedWorkoutDock?
    @State private var phase: Phase = .overview
    /// Pushed pages over the overview — the system push/pop and its edge swipe.
    @State private var path: [Route] = []
    @State private var restEndsAt: Date?
    @State private var restTotal = 0
    @State private var restPaused = false
    @State private var restPausedRemaining = 0
    @State private var restTask: Task<Void, Never>?
    @State private var rpe: Int?
    @State private var feeling: SessionFeeling?
    /// How hard each exercise's last sets were (SHARPIT ADR-158), by exercise name.
    @State private var efforts: [String: StrengthSetEffort] = [:]
    @State private var isSaving = false
    @State private var failure: String?
    @Environment(\.scenePhase) private var scenePhase
    /// Live text while a set field is focused — avoids reformatting mid-keystroke.
    @State private var repsDraft: [UUID: String] = [:]
    @State private var weightDraft: [UUID: String] = [:]
    @State private var durationDraft: [UUID: String] = [:]
    @FocusState private var focusedField: FieldFocus?
    /// Held, not observed: only `GuidedHeartRateChip` and the picker read what it publishes.
    @State private var heartRate = GuidedHeartRateMonitor()
    @State private var showingHeartRatePicker = false

    private enum FieldFocus: Hashable {
        case reps(UUID)
        case weight(UUID)
        case duration(UUID)
    }

    private enum PickerIntent: Identifiable, Equatable {
        case add(GuidedStrengthPlacement)
        case replace(String)

        var id: String {
            switch self {
            case let .add(placement): "add-\(placement)"
            case let .replace(name): "replace-\(name)"
            }
        }

        var isReplacing: Bool {
            if case .replace = self { return true }
            return false
        }

        /// The picker's question for this intent.
        var title: String {
            switch self {
            case .add(.end): String(localized: "Ajouter un exercice")
            case .add(.before): String(localized: "Ajouter avant")
            case .add(.after): String(localized: "Ajouter après")
            case .replace: String(localized: "Remplacer l’exercice")
            }
        }
    }

    private enum Phase: Equatable {
        case overview
        case summary
        /// Saved: what was done, read back once, before the session leaves.
        case recap(activityId: String)
    }

    private enum Route: Hashable {
        case exercise(String)
        /// A timed hold's countdown, both sides for a one-sided move.
        case hold(UUID)
        /// The exercise's sheet opened on « Évolution », from its card's foot.
        case evolution(String)
    }

    private var focusedExercise: String? {
        guard case let .exercise(name) = path.last else { return nil }
        return name
    }

    /// The exercise on the page and its place in the session: the one picked in the strip, else the
    /// one holding the next set to do, else the last. Nil for a session with no exercise yet.
    private var shownExercise: (group: GuidedStrengthExerciseGroup, order: Int)? {
        let groups = session.exerciseGroups
        let wanted = [selectedExercise, session.current?.exerciseName].compactMap { $0 }
        for name in wanted {
            if let index = groups.firstIndex(where: { $0.name == name }) { return (groups[index], index + 1) }
        }
        guard let last = groups.last else { return nil }
        return (last, groups.count)
    }

    /// Turns the page to another exercise: it slides in from the side the strip was pressed on.
    private func selectExercise(_ name: String) {
        let groups = session.exerciseGroups
        let from = groups.firstIndex { $0.name == shownExercise?.group.name } ?? 0
        guard let to = groups.firstIndex(where: { $0.name == name }), to != from else { return }
        turnDirection = to > from ? 1 : -1
        SharpitMotion.run(SharpitMotion.selection) { selectedExercise = name }
    }

    /// The hero and the card of the exercise shown: a quiet fade over a short slide from the side
    /// of the turn, the leaving one only fading — never a bounce (`SharpitMotion`'s arrival).
    private var turnTransition: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .offset(x: turnDirection * 16)), removal: .opacity)
    }

    /// A rest under way: the bar under the page, the Live Activity and its buttons follow it.
    private var restIsRunning: Bool { restEndsAt != nil || restPaused }

    init(session: GuidedStrengthSession, finish: GuidedStrengthFinishContext?, logging: GuidedStrengthLogging? = nil) {
        _session = State(initialValue: session)
        self.finish = finish
        self.logging = logging
    }

    private var isLogging: Bool { logging != nil }
    private var tokenProvider: (() async throws -> String)? { finish?.tokenProvider ?? logging?.tokenProvider }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                switch phase {
                case .overview:
                    overviewPage
                        .transition(.move(edge: .leading).combined(with: .opacity))
                case .summary:
                    summaryPage
                        .transition(.opacity)
                case let .recap(activityId):
                    recapPage(activityId: activityId)
                        .transition(.opacity)
                }
            }
            .animation(SharpitMotion.reveal, value: phase)
            // A wash names a state: a session under way is neutral, a saved one is good. The coach's
            // purple belongs to the coach.
            .cliniqueSheet(wash: isRecap ? .good : .neutral, height: phase == .overview ? 470 : 220)
            // The session's page has no title in its bar, as the mock-up: the exercise names itself.
            .navigationTitle(phase == .overview && !isLogging ? "" : session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .navigationDestination(for: Route.self) { route in
                Group {
                    switch route {
                    case let .exercise(name): exerciseGuide(name: name)
                    case let .hold(id): holdPage(id: id)
                    case let .evolution(name): exerciseGuide(name: name, opening: .evolution)
                    }
                }
                .cliniqueSheet(wash: .neutral, height: 220)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if !isLogging {
                        ToolbarItem(placement: .principal) { sessionStatus }
                    }
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .background(SharpitCanvasBackground())
        .sharpitRegularColumn()
        .sheet(isPresented: $showingHeartRatePicker) {
            GuidedHeartRatePickerSheet(monitor: heartRate)
        }
        .sheet(item: $pickerIntent) { intent in
            ExercisePickerSheet(
                library: StrengthLibraryStore.shared.exercises,
                title: intent.title,
                taken: Set(session.exerciseGroups.map { StrengthExerciseKey.of($0.name) }),
                tokenProvider: tokenProvider,
                isReplacing: intent.isReplacing
            ) { picks in
                // The page turns to what was just picked: the first exercise added, or the one put
                // in the replaced one's place.
                switch intent {
                case let .add(placement):
                    let before = Set(session.exerciseGroups.map(\.name))
                    session.insertExercises(picks, placement)
                    if let added = session.exerciseGroups.first(where: { !before.contains($0.name) }) {
                        selectedExercise = added.name
                    }
                case let .replace(name):
                    let index = session.exerciseGroups.firstIndex { $0.name == name }
                    if let pick = picks.first { session.replaceExercise(name, with: pick) }
                    let groups = session.exerciseGroups
                    if let index, groups.indices.contains(index) { selectedExercise = groups[index].name }
                }
            }
        }
        .alert(
            exerciseToRemove.map { String(localized: "Supprimer « \($0) » ?") } ?? "",
            isPresented: Binding(get: { exerciseToRemove != nil }, set: { if !$0 { exerciseToRemove = nil } })
        ) {
            Button("Supprimer l’exercice", role: .destructive) {
                if let name = exerciseToRemove {
                    SharpitMotion.run { session.removeExercise(name) }
                }
                exerciseToRemove = nil
            }
            Button("Annuler", role: .cancel) { exerciseToRemove = nil }
        } message: {
            Text("Ses séries disparaissent de la séance, cochées ou non.")
        }
        .alert(String(localized: "Abandonner la séance ?"), isPresented: $isConfirmingAbandon) {
            Button("Abandonner", role: .destructive) {
                stopTimers()
                close()
            }
            Button("Continuer la séance", role: .cancel) {}
        } message: {
            Text(GuidedStrengthReadout.abandonMessage(done: session.completedCount))
        }
        .alert(
            String(localized: "Retirer cette série ?"),
            isPresented: Binding(get: { setToRemove != nil }, set: { if !$0 { setToRemove = nil } })
        ) {
            Button("Retirer la série", role: .destructive) {
                if let id = setToRemove {
                    SharpitMotion.run { session.removeSet(id: id) }
                }
                setToRemove = nil
            }
            Button("Annuler", role: .cancel) { setToRemove = nil }
        } message: {
            Text("La série disparaît de la séance.")
        }
        .sheet(item: $noteTarget) { target in
            ExerciseNoteSheet(
                name: target.name,
                initial: StrengthLibraryStore.shared.athleteNote(of: target.name) ?? ""
            ) { text in
                guard let tokenProvider else { return }
                try await StrengthLibraryStore.shared.saveNote(name: target.name, note: text, tokenProvider: tokenProvider)
            }
        }
        // What the athlete last lifted or held opens each set the plan leaves without a figure.
        .task {
            guard let tokenProvider else { return }
            session.applyHistory(await StrengthLibraryStore.shared.load(tokenProvider: tokenProvider))
        }
        .onAppear {
            // Nothing planned (a free session): the first thing to do is pick an exercise.
            if session.targets.isEmpty { pickerIntent = .add(.end) }
            guard !isLogging else { return }
            publishLiveActivityIfNeeded()
            heartRate.startIfEnabled()
            GuidedStrengthLiveActions.register { handleLiveAction($0) }
        }
        .onDisappear {
            stopTimers()
            heartRate.stop()
            GuidedStrengthLiveActions.unregister()
        }
        .onChange(of: scenePhase) { _, scene in
            if scene == .background || scene == .inactive {
                // ActivityKit needs the request while we're still (barely) in session —
                // same pattern as the coach-reply Live Activity.
                publishLiveActivityIfNeeded()
            }
            if scene == .active {
                syncRestIfExpired()
            }
        }
        .onChange(of: phase) { _, _ in publishLiveActivityIfNeeded() }
        .onChange(of: session) { _, now in
            if !isLogging { dock?.keep(now) }
        }
        .onChange(of: path) { _, _ in publishLiveActivityIfNeeded() }
    }

    /// Absolute rest end → displayed seconds (paused freezes the value).
    private var restRemaining: Int {
        if restPaused { return restPausedRemaining }
        guard let endsAt = restEndsAt else { return 0 }
        return max(0, Int(ceil(endsAt.timeIntervalSinceNow)))
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        // « Réduire » is the header dragged down (`GuidedWorkoutDockHost`); finishing, pausing and
        // quitting sit in « … » (a Menu, not a confirmationDialog: it opens from the button).
        // Saved, the session has nothing left to hide or to quit: the recap's own buttons close it.
        if !isRecap {
            if isReordering {
                ToolbarItem(placement: .primaryAction) {
                    Button("OK") { SharpitMotion.run { isReordering = false } }
                        .fontWeight(.semibold)
                }
            } else if phase == .overview, !isLogging {
                // « Terminer » out of the menu, on the right (the athlete's call, 2026-12-05); « … » left.
                ToolbarItem(placement: .topBarLeading) { moreMenu }
                ToolbarItem(placement: .primaryAction) {
                    Button("Terminer") { finishSession() }
                        .fontWeight(.semibold)
                        .disabled(isSaving)
                        .accessibilityLabel("Terminer la séance")
                }
            } else {
                ToolbarItem(placement: .primaryAction) { moreMenu }
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            // Only on the session overview — never on a single exercise's sets.
            if phase == .overview, !isLogging {
                Button(
                    session.isPaused ? String(localized: "Reprendre la séance") : String(localized: "Mettre en pause"),
                    systemImage: session.isPaused ? "play.circle" : "pause.circle"
                ) {
                    togglePause()
                }
                if session.exerciseGroups.count > 1 {
                    Button("Réordonner les exercices", systemImage: "arrow.up.arrow.down") {
                        focusedField = nil
                        SharpitMotion.run { isReordering = true }
                    }
                }
            }
            Section {
                // One word, so the line never wraps.
                SharpitDeleteMenuButton(title: String(localized: "Abandonner"), symbol: "xmark.circle") {
                    isConfirmingAbandon = true
                }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .disabled(isSaving)
        .accessibilityLabel("Plus d'actions")
    }

    private var sessionStatus: some View {
        HStack(spacing: SharpitSpacing.sm) {
            GuidedHeartRateChip(monitor: heartRate) { showingHeartRatePicker = true }
            sessionElapsedClock
        }
    }

    private var sessionElapsedClock: some View {
        TimelineView(.periodic(from: session.startedAt, by: 1)) { context in
            Text(PlannedSessionFormat.elapsedClock(Int(session.elapsed(at: context.date))))
                .font(SharpitTypography.bodyEmphasis)
                .monospacedDigit()
                .foregroundStyle(SharpitColor.foreground)
                .contentTransition(.numericText())
                .accessibilityLabel("Durée de la séance")
        }
    }


    // MARK: - Overview

    /// The hero's height, and the room the scrolled page leaves for it above the strip.
    private static let heroHeight: CGFloat = 260

    private var overviewPage: some View {
        let shown = shownExercise
        // The hero stays put; the strip and the sheet scroll over it (the athlete's call, 2026-12-05).
        return ZStack(alignment: .top) {
            // Kept mounted while reordering, only unseen: the mannequin is not rebuilt on the way back.
            if let shown {
                exerciseHero(shown.group)
                    .padding(.top, SharpitSpacing.md)
                    .zIndex(heroTakesTouches ? 1 : 0)
                    .opacity(isReordering ? 0 : 1)
            }
            overviewScroll(shown)
                .zIndex(0.5)
                .opacity(isReordering ? 0 : 1)
                .allowsHitTesting(!isReordering)
            if isReordering {
                reorderColumn
                    .zIndex(2)
            }
        }
    }

    private func overviewScroll(_ shown: (group: GuidedStrengthExerciseGroup, order: Int)?) -> some View {
        ScrollView {
            // No gap between the hero's room, the strip and the sheet: the strip's own height
            // (the ring's row plus the arc's dip) is the only space, so it sits on the sheet.
            VStack(alignment: .leading, spacing: 0) {
                if let shown {
                    // The hero's room: it is drawn behind, pinned; the strip under it names the
                    // session's exercises and turns the page to another.
                    Color.clear
                        .frame(height: Self.heroHeight)
                        .allowsHitTesting(false)
                    if session.exerciseGroups.count > 1 {
                        // Reordering, the pictures have left for the column: their room stays.
                        if isReordering {
                            Color.clear.frame(height: Self.stripHeight)
                        } else {
                            exerciseStrip(selected: shown.group.name)
                        }
                    }
                }

                // Under them one white sheet rises over the wash (the athlete's mock-up, 2026-12-05):
                // the exercise's sets, then what can be added.
                VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                    if let shown {
                        exerciseCard(group: shown.group, order: shown.order)
                            // One card for a superset: it stays while its exercises take turns.
                            .id(session.partners(of: shown.group.name).first ?? shown.group.name)
                            .transition(turnTransition)
                        // Followed live, the figures stand at the page's foot; logged by hand, here.
                        if isLogging { sessionFigures }
                    }
                    // Outside the plan if need be: what was done on top is better noted than left out.
                    // Added right after the exercise shown, not at the session's end (the athlete's call, 2026-12-05).
                    SharpitDashedAddButton(title: String(localized: "Ajouter un exercice")) {
                        pickerIntent = .add(shown.map { .after($0.group.name) } ?? .end)
                    }

                    // A session followed live ends from « … » (the athlete's call, 2026-11-28); a session
                    // logged by hand has no « … » to end it, so it keeps its button.
                    if let logging {
                        Button {
                            stopTimers()
                            logging.onLogged(session.activityExercises())
                            dismiss()
                        } label: {
                            Text(GuidedStrengthReadout.finishTitle(done: session.completedCount, isLogging: true))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                        .disabled(session.completedCount == 0)
                    }
                }
                .padding(.horizontal, SharpitSpacing.pageInset)
                .padding(.top, SharpitSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
                        .fill(SharpitColor.card)
                        .shadow(color: .black.opacity(0.06), radius: 18, y: -4)
                        // A hairline edge: in the dark the sheet and the page share a colour and
                        // the shadow does not show, so the sheet's curve was lost.
                        .overlay(
                            UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
                                .stroke(SharpitColor.divider, lineWidth: 1)
                        )
                        // Runs on under the page's foot, so the sheet never ends mid-screen.
                        .padding(.bottom, -1_000)
                }
            }
            .padding(.top, SharpitSpacing.md)
            .padding(.bottom, SharpitSpacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        // No soft edge under the bar: it veiled the top of the mannequin, which never scrolls.
        .modifier(ScrollUnderGlass(hidesTopEdge: true))
        // Only a Bool crosses into the view's state, so a scroll redraws nothing but on that edge.
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > Self.heroHeight + SharpitSpacing.md
        } action: { _, covered in
            heroIsCovered = covered
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top <= 1
        } action: { _, atTop in
            heroTakesTouches = atTop
        }
        // No rest bar in the page (the athlete's call, 2026-12-05): the foot's clock counts the rest
        // down, and the Live Activity carries it — − 15 s, + 15 s, « Passer » — on the lock screen
        // and in the Island, where the iPhone is looked at between sets.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The heart rate, the clock and the sets done at the foot, as the mock-up keeps them.
            if !isLogging, focusedField == nil, !isReordering {
                sessionStats
                    .background(SharpitColor.card.ignoresSafeArea(edges: .bottom))
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("OK") { focusedField = nil }
            }
        }
    }

    /// The shown exercise's mannequin, moving, on the wash itself — no tile, no frame. The slot is
    /// always 220 pt: an exercise no motion draws shows its glyph there, so the page never jumps
    /// from one exercise to the next. The mannequin fades out at the top, where a bar or a cable
    /// leaves the frame, instead of being cut.
    private func exerciseHero(_ group: GuidedStrengthExerciseGroup) -> some View {
        let partners = session.partners(of: group.name)
        // A pair's figures stand ready together, one shown: built on its turn, the next one left the
        // place empty for seconds.
        return ZStack {
            ForEach(session.exerciseGroups.filter { partners.contains($0.name) }) { partner in
                let isShown = partner.name == group.name
                heroFigure(partner, isHeld: heroIsCovered || isReordering || !isShown)
                    .opacity(isShown ? 1 : 0)
                    .allowsHitTesting(isShown)
                    .accessibilityHidden(!isShown)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.heroHeight)
        .id(partners.first ?? group.name)
        .transition(turnTransition)
    }

    private func heroFigure(_ group: GuidedStrengthExerciseGroup, isHeld: Bool) -> some View {
        Group {
            if let motion = ExerciseMotionLibrary.motion(catalogId: group.exerciseCatalogId, name: group.name) {
                // No fade at the top (the athlete's call, 2026-12-05): the figure is drawn whole.
                ExerciseMannequinView(motion: motion, showsStage: false, isHeld: isHeld)
            } else {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(SharpitColor.slate)
                    .frame(width: 136, height: 136)
                    .background(Circle().fill(SharpitColor.tile))
                    .accessibilityHidden(true)
                    // Nothing to turn: a drag here scrolls the page.
                    .allowsHitTesting(false)
            }
        }
    }

    /// The session's exercises as round pictures: the shown one larger in an ink ring, a done one
    /// ticked. Centred while they fit, scrolled — the shown one kept in sight — when they do not.
    /// How far the strip's ends dip below its middle, in points.
    nonisolated private static let stripArc: CGFloat = 30
    private static let stripItem: CGFloat = 56
    /// Room between two pictures: the ring, wider while the strip turns, never touches a neighbour.
    private static let stripSpacing: CGFloat = 10
    /// How far the two pictures of a pair slide over one another.
    private static let stripOverlap: CGFloat = 13
    /// The ring's size while the strip turns; at rest it closes onto the picture, no gap.
    private static let stripRingTurning: CGFloat = 1.16

    /// How far a picture dips, from its distance to the middle in half-widths (0 at the middle).
    nonisolated private static func arcDip(_ distance: CGFloat) -> CGFloat {
        let clamped = min(distance, 1.2)
        return stripArc * clamped * clamped
    }
    private static let stripHeight: CGFloat = 80 + stripArc

    /// Where the strip rests for each exercise, in points from the first.
    private func stripStops(_ groups: [GuidedStrengthExerciseGroup]) -> [CGFloat] {
        var stops: [CGFloat] = [0]
        for index in groups.indices.dropLast() {
            stops.append(stops[index] + Self.stripItem + (isLinked(index, in: groups) ? -Self.stripOverlap : Self.stripSpacing))
        }
        return stops
    }

    private func scrollStrip(to name: String) {
        let groups = session.exerciseGroups
        guard let index = groups.firstIndex(where: { $0.name == name }) else { return }
        stripScroll.scrollTo(x: stripStops(groups)[index])
    }

    /// Whether the picture at `index` is tucked against the next one: a pair, side by side.
    private func isLinked(_ index: Int, in groups: [GuidedStrengthExerciseGroup]) -> Bool {
        guard groups.indices.contains(index), groups.indices.contains(index + 1) else { return false }
        return session.partners(of: groups[index].name).contains(groups[index + 1].name)
    }

    /// The one of a pair drawn over the other: whose turn it is, shown or not.
    private func isInFront(_ name: String, selected: String) -> Bool {
        let partners = session.partners(of: name)
        if partners.contains(selected) { return name == selected }
        let next = session.setsInTurn(with: name).first { !$0.isDone && !$0.isSkipped }?.exerciseName
        return name == (next ?? partners.first)
    }

    /// From a picture's middle to the middle of its pair's overlap, on the rim.
    private static let linkOffset = CGSize(width: (stripItem - stripOverlap) / 2, height: 21)

    /// The mark that ties the two pictures of a pair.
    private var linkBadge: some View {
        Image(systemName: "link")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(SharpitColor.foreground)
            .frame(width: 22, height: 22)
            .background(Circle().fill(SharpitColor.card))
            .overlay(Circle().strokeBorder(SharpitColor.divider, lineWidth: 1))
            .accessibilityHidden(true)
    }
    nonisolated private static let stripSpace = "exerciseStrip"

    private func exerciseStrip(selected: String) -> some View {
        // Always scrolled, with half the strip's width as margins: the first and the last exercise
        // come to the screen's middle like any other (the athlete's call, 2026-12-05).
        GeometryReader { geometry in
            let half = max(geometry.size.width / 2, 1)
            let groups = session.exerciseGroups
            let centre = groups.firstIndex { $0.name == (stripCentre ?? selected) } ?? 0
            let stops = stripStops(groups)
            ScrollView(.horizontal) {
                // Lazy: a session of forty exercises builds only the pictures on screen, so the
                // dial turns as lightly as with four.
                // Every picture overlaps the next; two that are no pair are held apart by the first's padding.
                LazyHStack(spacing: -Self.stripOverlap) {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { offset, group in
                        // The arc in two parts. At rest it is laid out (`offset`), from the picture's
                        // place in the dial, so the flight to the reorder column starts where it is
                        // drawn (plan 008). While the strip turns, the system adds what the motion
                        // changes, frame by frame and without state, so nothing trembles.
                        let rest = Self.arcDip(abs(stops[offset] - stops[centre]) / half)
                        exerciseStripItem(group, order: offset + 1, isSelected: group.name == selected)
                            .visualEffect { content, proxy in
                                let frame = proxy.frame(in: .named(Self.stripSpace))
                                let width = proxy.bounds(of: .named(Self.stripSpace))?.width ?? frame.maxX
                                let mid = max(width / 2, 1)
                                return content.offset(y: Self.arcDip(abs(frame.midX - mid) / mid) - rest)
                            }
                            // Laid out at once, never animated: the visual effect above already accounts for it.
                            .animation(nil) { $0.offset(y: rest) }
                            .matchedGeometryEffect(id: group.name, in: stripNamespace)
                            .padding(.trailing, isLinked(offset, in: groups) || offset == groups.count - 1 ? 0 : Self.stripOverlap + Self.stripSpacing)
                            .zIndex(isInFront(group.name, selected: selected) ? 1 : 0)
                    }
                }
                .frame(height: 80)
                .padding(.bottom, Self.stripArc)
                .padding(.horizontal, max((geometry.size.width - Self.stripItem) / 2, 0))
            }
            // A dial: the strip rests with a picture in the fixed ring, never between two. Its own stops,
            // since the pictures of a pair stand closer than the others.
            .scrollTargetBehavior(StripStopBehavior(stops: stops))
            .scrollPosition($stripScroll)
            .onScrollGeometryChange(for: Int.self) { geometry in
                StripStopBehavior.nearest(to: geometry.contentOffset.x, in: stops)
            } action: { _, index in
                // Under the finger only: a turn from elsewhere already named its exercise.
                if stripIsMoving, groups.indices.contains(index) { stripCentre = groups[index].name }
            }
            .scrollIndicators(.hidden)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                        .init(color: .black, location: 0.94), .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading, endPoint: .trailing
                )
            )
            // The page turns when the strip comes to rest, not at each picture crossed: the
            // mannequin is rebuilt once. A notch is felt at each picture entering the ring.
            .onScrollPhaseChange { old, phase in
                // The ring widens under the finger only (a drag, its fling): a programmatic scroll —
                // a tap, the re-centring below — may never report « idle » when it does not move,
                // and the ring stayed wide.
                stripIsMoving = phase == .interacting || phase == .decelerating
                guard phase == .idle, let name = stripCentre else { return }
                // The aligned target sometimes left the strip resting between two pictures: after a
                // finger's scroll, the one nearest the ring is brought right into it. Only then — not
                // after this re-centring's own animation, which would start it again and again.
                if old == .interacting || old == .decelerating {
                    SharpitMotion.run(SharpitMotion.selection) { scrollStrip(to: name) }
                }
                if name != selected { selectExercise(name) }
            }
            .onChange(of: stripCentre) { _, _ in
                if stripIsMoving { SharpitHaptics.play(.notch(major: false)) }
            }
            .task {
                stripCentre = selected
                scrollStrip(to: selected)
            }
            // An exercise added, taken out or moved: the shown one stays in the ring.
            .onChange(of: stops) { _, _ in scrollStrip(to: selected) }
            .onChange(of: selected) { _, name in
                guard stripCentre != name else { return }
                // The page's own turn curve, so the strip and the card settle together.
                SharpitMotion.run(SharpitMotion.selection) {
                    stripCentre = name
                    scrollStrip(to: name)
                }
            }
        }
        // The ring stays put in the strip's middle (the athlete's call, 2026-12-05); the exercise
        // shown comes into it.
        .overlay(alignment: .top) {
            // Wider while the strip turns, closing onto the picture when it rests: the ring alone
            // moves, the pictures keep their size.
            // Drawn outside the picture's edge: at rest it sits on the circle, never over the picture
            // (it hid the head of a pull-up); turning, it stands wider than the circle.
            // Thicker in the dark, where 2.5 pt of blue on near-black read too thin.
            let line: CGFloat = colorScheme == .dark ? 3.5 : 2.5
            Circle()
                .strokeBorder(SharpitColor.statusProtectMark, lineWidth: line)
                .frame(width: Self.stripItem + 2 * line, height: Self.stripItem + 2 * line)
                .scaleEffect(stripIsMoving ? Self.stripRingTurning : 1)
                .overlay {
                    let partners = session.partners(of: selected)
                    if partners.count > 1 {
                        linkBadge
                            .offset(
                                x: partners.first == selected ? Self.linkOffset.width : -Self.linkOffset.width,
                                y: Self.linkOffset.height
                            )
                            .opacity(stripIsMoving ? 0 : 1)
                    }
                }
                .animation(SharpitMotion.selection, value: stripIsMoving)
                .animation(SharpitMotion.selection, value: selected)
                .padding(.top, (80 - Self.stripItem) / 2 - line)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(height: Self.stripHeight)
        // Fixed to the strip, not its scrolled content: the arc is measured from the strip's middle.
        .coordinateSpace(.named(Self.stripSpace))
    }

    // MARK: - Reorder

    private static let reorderRowHeight: CGFloat = 64

    /// The session's exercises as a column, each picture arrived from the strip beside its name;
    /// a row is dragged by its handle, the rest of the page gone until « OK ».
    private var reorderColumn: some View {
        let groups = session.exerciseGroups
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    GuidedReorderRow(
                        group: group, index: index, count: groups.count,
                        namespace: stripNamespace, rowHeight: Self.reorderRowHeight,
                        isLifted: liftedExercise == group.name,
                        lift: { liftedExercise = group.name },
                        move: { target in
                            SharpitMotion.run(SharpitMotion.selection) {
                                session.moveExercises(fromOffsets: [index], toOffset: target > index ? target + 1 : target)
                            }
                            SharpitHaptics.play(.notch(major: false))
                        },
                        drop: { SharpitMotion.run(SharpitMotion.selection) { liftedExercise = nil } },
                        moveBy: { delta in moveExercise(from: index, to: index + delta) }
                    )
                }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.vertical, SharpitSpacing.md)
        }
        .scrollDisabled(liftedExercise != nil)
    }

    private func moveExercise(from index: Int, to target: Int) {
        guard session.exerciseGroups.indices.contains(target) else { return }
        SharpitMotion.run(SharpitMotion.selection) {
            session.moveExercises(fromOffsets: [index], toOffset: target > index ? target + 1 : target)
        }
    }

    private func exerciseStripItem(_ group: GuidedStrengthExerciseGroup, order: Int, isSelected: Bool) -> some View {
        let done = group.doneCount(in: session.targets)
        let total = group.indices.count
        let isDone = total > 0 && done >= total
        let partners = session.partners(of: group.name)
        return Button {
            focusedField = nil
            selectExercise(group.name)
        } label: {
            // One size for every picture: the shown one is scaled up from its centre, never laid
            // out larger, so nothing slides in from a corner and the row never relays out.
            ExerciseThumbView(catalogId: group.exerciseCatalogId, name: group.name, size: Self.stripItem)
                // Opaque: the strip scrolls over the hero, which must not show through.
                .background(SharpitColor.tile)
                // In the dark the pictures wait dimmed, so the shown one — in its ring — stands out;
                // the picture alone, not the check laid over it.
                .opacity(colorScheme == .dark && !isSelected ? 0.6 : 1)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(SharpitColor.divider, lineWidth: 1))
                .overlay {
                    // A finished exercise recedes into the page and carries one thin check in its
                    // middle (the athlete's call, 2026-12-05): no badge, no fill — shown by fade and
                    // a small scale about its centre.
                    ZStack {
                        Circle().fill(SharpitColor.card.opacity(0.84))
                        Image(systemName: "checkmark")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(SharpitColor.statusGoodMark)
                            .scaleEffect(isDone ? 1 : 0.7)
                    }
                    .opacity(isDone ? 1 : 0)
                    .accessibilityHidden(true)
                }
                .contentShape(Circle())
                // A pair's front picture is cut out of the one behind it, and carries the link; the
                // shown pair's sits on the ring instead (`exerciseStrip`).
                .background { if partners.count > 1 { Circle().fill(SharpitColor.card).padding(-2) } }
                .overlay {
                    if partners.count > 1, let shown = shownExercise?.group.name, !partners.contains(shown),
                       isInFront(group.name, selected: shown) {
                        linkBadge.offset(
                            x: partners.first == group.name ? Self.linkOffset.width : -Self.linkOffset.width,
                            y: Self.linkOffset.height
                        )
                    }
                }
        }
        .buttonStyle(.sharpitPressable)
        .animation(SharpitMotion.selection, value: done)
        .accessibilityLabel("\(group.name), exercice \(order), \(GuidedStrengthReadout.setsLine(done: done, total: total))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The session so far, under the card: the sets done out of all, and what they weigh once a
    /// loaded set is done. The clock and the heart rate stay in the bar.
    private var sessionFigures: some View {
        let done = session.completedCount
        let total = session.targets.count
        let volume = session.doneVolumeKg
        return HStack(spacing: SharpitSpacing.lg) {
            sessionFigure(symbol: "checkmark.circle", value: "\(done) / \(total)")
                .accessibilityLabel(GuidedStrengthReadout.setsLine(done: done, total: total))
            if volume > 0 {
                let figure = GuidedStrengthSetTarget.volumeFigure(volume)
                sessionFigure(symbol: "scalemass", value: "\(figure) kg")
                    .accessibilityLabel(Text(verbatim: "\(figure) kilogrammes"))
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The page's foot (the athlete's mock-up, 2026-12-05): the heart rate (a tap picks the sensor),
    /// the session's clock (a tap pauses or resumes it) and the sets done out of all. Bounded figures
    /// only: the volume ran to six digits and broke the row. No calories: the app measures none.
    private var sessionStats: some View {
        HStack(spacing: 0) {
            GuidedHeartRateChip(monitor: heartRate, style: .stat) { showingHeartRatePicker = true }
                .frame(maxWidth: .infinity)
            statDivider
            // A tap pauses or resumes at once. The gesture sits on the timeline, not on a Button inside
            // it: the label redrawn every second dropped the button's taps (seen in the simulator).
            TimelineView(.periodic(from: session.startedAt, by: 1)) { context in
                clockStat(at: context.date)
            }
            .contentShape(Rectangle())
            .onTapGesture { togglePause() }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { togglePause() }
            .accessibilityLabel(
                session.isPaused ? String(localized: "Séance en pause")
                    : restIsRunning ? String(localized: "Repos, \(PlannedSessionFormat.restClock(restRemaining))")
                    : String(localized: "Durée de la séance")
            )
            .accessibilityHint(session.isPaused ? String(localized: "Reprendre la séance") : String(localized: "Mettre en pause"))
            .frame(maxWidth: .infinity)
            statDivider
            GuidedSessionStat(
                symbol: "checkmark", tint: SharpitColor.statusGood, mark: SharpitColor.statusGoodMark,
                value: "\(session.completedCount)/\(session.targets.count)",
                // As wide as « 35/35 » from the start: 9 → 10 sets does not widen the row.
                reserve: "\(session.targets.count)/\(session.targets.count)"
            )
            .accessibilityLabel(GuidedStrengthReadout.setsLine(done: session.completedCount, total: session.targets.count))
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, SharpitSpacing.pageInset)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(SharpitColor.divider).frame(height: 1) }
    }

    /// The foot's clock: the session's time, or the rest left — its tile ringed by what remains —
    /// while one runs. Paused, the glyph says so and nothing counts.
    @ViewBuilder
    private func clockStat(at date: Date) -> some View {
        if restIsRunning {
            let remaining = restRemaining
            GuidedSessionStat(
                symbol: session.isPaused ? "pause.fill" : "hourglass",
                tint: SharpitColor.statusProtect, mark: SharpitColor.statusProtectMark,
                value: PlannedSessionFormat.restClock(remaining),
                // A countdown only shrinks: it holds the width of where it started, so 10:00 → 9:59
                // does not narrow the row mid-transition (seen on the simulator, 2026-12-05).
                reserve: PlannedSessionFormat.restClock(max(restTotal, remaining)),
                countsDown: true,
                progress: restTotal > 0 ? Double(remaining) / Double(restTotal) : 0
            )
            .onChange(of: remaining) { _, value in
                if value <= 0 { syncRestIfExpired() }
            }
        } else {
            GuidedSessionStat(
                symbol: session.isPaused ? "pause.fill" : "timer",
                tint: SharpitColor.statusProtect, mark: SharpitColor.statusProtectMark,
                value: PlannedSessionFormat.elapsedClock(Int(session.elapsed(at: date)))
            )
        }
    }


    private var statDivider: some View {
        Rectangle().fill(SharpitColor.divider).frame(width: 1, height: 22).accessibilityHidden(true)
    }

    private func sessionFigure(symbol: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(SharpitColor.slate)
                .accessibilityHidden(true)
            Text(value)
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .subheadline, digits: true))
                .foregroundStyle(SharpitColor.foreground)
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
    }

    /// The shown exercise's card: its name (opening its sheet) over the set in hand, « Série 2
    /// sur 4 », then the sets themselves, typed and ticked in place, and at its foot « Évolution »
    /// and « Ajouter une série ».
    private func exerciseCard(group: GuidedStrengthExerciseGroup, order: Int) -> some View {
        let partners = session.partners(of: group.name)
        let isPair = partners.count > 1
        let turns = session.setsInTurn(with: group.name)
        let inHand = turns.first { !$0.isDone && !$0.isSkipped }
        // A pair counts its rounds: one is done when each of its exercises has its set done.
        let done = isPair ? (inHand.map { $0.setNumber - 1 } ?? turns.map(\.setNumber).max() ?? 0) : group.doneCount(in: session.targets)
        let total = isPair ? turns.map(\.setNumber).max() ?? 0 : group.indices.count
        let setIds = turns.map(\.id)
        let usesDuration = group.indices.first.map { session.targets[$0].usesDuration } ?? false
        let title = GuidedStrengthReadout.setInHand(
            number: inHand?.setNumber, done: done, total: total
        )
        // Signed in is enough: the page reads the days from the server, and says so when there are none.
        // Waiting on the library kept on the iPhone hid it for exercises already logged.
        let hasHistory = tokenProvider != nil
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: SharpitSpacing.sm) {
                NavigationLink(value: Route.exercise(group.name)) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            // One line, cut at its end: the full name is on its sheet.
                            Text(group.name)
                                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .subheadline))
                                .foregroundStyle(SharpitColor.slate)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(SharpitColor.slate)
                                .accessibilityHidden(true)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(title.lead)
                                .foregroundStyle(SharpitColor.foreground)
                            if let trail = title.trail {
                                Text(trail)
                                    .foregroundStyle(SharpitColor.slate)
                            }
                        }
                        .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title, digits: true))
                        .tracking(-0.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel("\(group.name), exercice \(order), \(GuidedStrengthReadout.setsLine(done: done, total: total))")
                .accessibilityHint("Ouvre la fiche de l’exercice")
                .accessibilityAddTraits(.isHeader)

                Menu {
                    Button("Voir la fiche", systemImage: "doc.text") {
                        focusedField = nil
                        path.append(.exercise(group.name))
                    }
                    Button(
                        usesDuration ? String(localized: "Compter en répétitions") : String(localized: "Compter en durée"),
                        systemImage: usesDuration ? "number" : "timer"
                    ) {
                        focusedField = nil
                        // The sets still to do: a set done keeps what was logged.
                        let open = session.targets.filter { $0.exerciseName == group.name && !$0.isDone }.map(\.id)
                        for id in open {
                            session.setUsesDuration(id: id, !usesDuration)
                        }
                    }
                    Button("Remplacer l’exercice", systemImage: "arrow.left.arrow.right") {
                        focusedField = nil
                        pickerIntent = .replace(group.name)
                    }
                    Button("Ajouter un exercice avant", systemImage: "arrow.left.to.line") {
                        focusedField = nil
                        pickerIntent = .add(.before(group.name))
                    }
                    Button("Ajouter un exercice après", systemImage: "arrow.right.to.line") {
                        focusedField = nil
                        pickerIntent = .add(.after(group.name))
                    }
                    SharpitDeleteMenuButton(title: String(localized: "Supprimer l’exercice")) {
                        focusedField = nil
                        exerciseToRemove = group.name
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(SharpitColor.foreground)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(SharpitColor.tile))
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .accessibilityLabel("Actions sur \(group.name)")
            }

            CliniqueDivider()
                .padding(.top, SharpitSpacing.sm)

            VStack(spacing: 0) {
                ForEach(Array(setIds.enumerated()), id: \.element) { offset, id in
                    // A line between two rounds of a pair; a lone exercise's sets run on.
                    if isPair, offset > 0, turns[offset].setNumber != turns[offset - 1].setNumber {
                        CliniqueDivider().padding(.vertical, 2)
                    }
                    if session.canRemoveSet(id: id) {
                        SharpitSwipeToDelete(actionTitle: String(localized: "Supprimer")) {
                            focusedField = nil
                            setToRemove = id
                        } content: {
                            setRow(id: id)
                        }
                    } else {
                        setRow(id: id)
                    }
                }
            }
            .padding(.top, SharpitSpacing.xs)

            CliniqueDivider()
                .padding(.top, SharpitSpacing.xs)
            HStack(spacing: 0) {
                if hasHistory {
                    Button {
                        focusedField = nil
                        path.append(.evolution(group.name))
                    } label: {
                        Label("Évolution", systemImage: "chart.line.uptrend.xyaxis")
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.sharpitPressable)
                    Rectangle()
                        .fill(SharpitColor.divider)
                        .frame(width: 1, height: 22)
                        .accessibilityHidden(true)
                }
                Button {
                    SharpitMotion.run { partners.forEach { session.addSet(toExercise: $0) } }
                } label: {
                    Label("Ajouter une série", systemImage: "plus")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
            }
            .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .subheadline))
            .foregroundStyle(SharpitColor.foreground)
            .padding(.bottom, -SharpitSpacing.xs)
        }
    }

    /// Trailing volume, width reserved for the widest figure so 3–5 digits never move the row.
    private func volumeFigure(_ volume: Double) -> some View {
        ZStack(alignment: .trailing) {
            SharpitRowFigure(value: GuidedStrengthSetTarget.volumeFigureTemplate, unit: "kg")
                .hidden()
            SharpitRowFigure(
                value: volume > 0 ? GuidedStrengthSetTarget.volumeFigure(volume) : "—",
                unit: volume > 0 ? "kg" : nil
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(volume > 0 ? "\(GuidedStrengthSetTarget.volumeFigure(volume)) kilogrammes" : String(localized: "Aucun volume"))
    }

    // MARK: - Exercise sheet

    private func exerciseGuide(name: String, opening tab: ExerciseGuidePage.Tab = .guide) -> some View {
        let group = session.exerciseGroups.first { $0.name == name }
        let volume = group?.volumeKg(in: session.targets) ?? 0
        let position = session.exerciseGroups.firstIndex { $0.name == name }
            .map { String(localized: "Exercice \($0 + 1) sur \(session.exerciseGroups.count)") }
        return ExerciseGuidePage(
            name: name,
            catalogId: group?.exerciseCatalogId,
            position: position,
            coachNotes: group?.notes,
            volume: volume > 0 ? "\(GuidedStrengthSetTarget.volumeFigure(volume)) kg" : nil,
            tokenProvider: tokenProvider,
            opening: tab,
            onEditNote: { noteTarget = ExerciseNoteTarget(name: name) }
        )
    }

    /// One set on its exercise's card: its number, then each figure in its own field with its unit
    /// written in — « 12 rép. », « 10 kg », or « 45 s » for a hold — and the tick. A hold has its ▶,
    /// which counts it down on its own page.
    @ViewBuilder
    private func setRow(id: UUID) -> some View {
        if let set = session.targets.first(where: { $0.id == id }) {
            // The set in hand is the one its exercise asks for next: its ring is ink.
            let isPaired = session.partners(of: set.exerciseName).count > 1
            let inHand = session.setsInTurn(with: set.exerciseName).first { !$0.isDone && !$0.isSkipped }?.id == set.id
            HStack(spacing: SharpitSpacing.xs) {
                // The set's ring says what it is for: its number, or É / D / F; a tap picks it
                // (SHARPIT ADR-163).
                Menu {
                    Picker(String(localized: "Type de série"), selection: Binding(
                        get: { set.kind },
                        set: { session.setKind($0, id: set.id) }
                    )) {
                        ForEach(StrengthSetKind.allCases, id: \.self) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                } label: {
                    if isPaired, set.kind == .working {
                        pairedPicture(set, inHand: inHand)
                    } else {
                    Text(set.kind.badge ?? "\(set.setNumber)")
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body, digits: true))
                        .foregroundStyle(set.kind.status?.foreground ?? setNumberInk(isDone: set.isDone, inHand: inHand))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(set.kind.status?.fill ?? (inHand ? SharpitColor.foreground : Color.clear)))
                        .overlay(Circle().strokeBorder(
                            set.kind.status?.foreground ?? (inHand ? SharpitColor.foreground : SharpitColor.outline),
                            lineWidth: set.kind == .working ? 1 : 1.5
                        ))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel((isPaired ? "\(set.exerciseName), " : "") + (set.kind == .working ? String(localized: "Série \(set.setNumber)") : "\(String(localized: "Série \(set.setNumber)")), \(set.kind.label)"))
                .accessibilityHint(String(localized: "Choisir le type de série"))

                if set.isHold {
                    setField(
                        text: durationText(for: set.id),
                        unit: (set.durationUsesMinutes ? String(localized: "min") : String(localized: "s")) + sideSuffix(set),
                        keyboard: .numberPad,
                        focus: .duration(set.id),
                        accessibility: set.durationUsesMinutes ? String(localized: "Durée en minutes") : String(localized: "Durée en secondes")
                    )
                    // Kept in place once the set is done, hidden: the row must not shift on a tick.
                    Button {
                        focusedField = nil
                        path.append(.hold(set.id))
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(SharpitColor.foreground)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(SharpitColor.tile))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(set.isDone ? 0 : 1)
                    .disabled(set.isDone)
                    .accessibilityHidden(set.isDone)
                    .accessibilityLabel(set.perSide ? String(localized: "Lancer le maintien, côté gauche puis droit") : String(localized: "Lancer le maintien"))
                } else {
                    // Each figure carries its unit: « 15 × 10 kg » left the first one unnamed, and a
                    // load typed there was stored as repetitions — then prescribed back by the coach.
                    setField(
                        text: repsText(for: set.id),
                        unit: String(localized: "rép.") + sideSuffix(set),
                        keyboard: .numberPad,
                        focus: .reps(set.id),
                        accessibility: String(localized: "Répétitions")
                    )
                    // No load prescribed: an empty field, not a « 0 » read as a weight.
                    setField(
                        text: weightText(for: set.id),
                        unit: String(localized: "kg"),
                        placeholder: "—",
                        keyboard: .decimalPad,
                        focus: .weight(set.id),
                        accessibility: String(localized: "Charge en kilogrammes")
                    )
                }

                Button {
                    focusedField = nil
                    if set.isDone {
                        session.uncompleteSet(id: set.id)
                    } else {
                        completeSet(id: set.id)
                    }
                } label: {
                    // A filled disc once done, a quiet one waiting: the tick is always there to tap.
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(set.isDone ? Color.white : (inHand ? SharpitColor.foreground : SharpitColor.slate))
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(set.isDone ? SharpitColor.statusGoodMark : SharpitColor.tile))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Paused, repetitions and loads can still be typed; only a set cannot be ticked.
                .disabled(session.isPaused && !set.isDone)
                .opacity(session.isPaused && !set.isDone ? 0.35 : 1)
                .animation(SharpitMotion.selection, value: session.isPaused)
                .accessibilityLabel(set.isDone ? String(localized: "Série faite") : String(localized: "Marquer la série"))
            }
            .frame(minHeight: 56)
            .animation(SharpitMotion.reveal, value: set.isDone)
        }
    }

    /// In a pair, a set opens on its exercise's picture instead of its number: which of the two it
    /// is reads at a glance. The one in hand wears the strip's ring.
    private func pairedPicture(_ set: GuidedStrengthSetTarget, inHand: Bool) -> some View {
        ExerciseThumbView(catalogId: set.exerciseCatalogId, name: set.exerciseName, size: 36)
            .background(SharpitColor.tile)
            .clipShape(Circle())
            .opacity(set.isDone ? 0.45 : 1)
            .overlay(Circle().strokeBorder(SharpitColor.divider, lineWidth: 1))
            .overlay {
                if inHand { Circle().inset(by: -2.5).strokeBorder(SharpitColor.statusProtectMark, lineWidth: 2.5) }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    /// A plain set's number: the card's colour on the ink ring of the set in hand, slate once done.
    private func setNumberInk(isDone: Bool, inHand: Bool) -> Color {
        if inHand { return SharpitColor.card }
        return isDone ? SharpitColor.slate : SharpitColor.foreground
    }

    /// « /côté » after a unit when one set covers both sides.
    private func sideSuffix(_ set: GuidedStrengthSetTarget) -> String {
        set.perSide ? String(localized: "/côté") : ""
    }

    /// A figure typed in place, in a tile capsule with its unit after it; an ink line while typed.
    private func setField(
        text: Binding<String>,
        unit: String,
        placeholder: String = "0",
        keyboard: UIKeyboardType,
        focus: FieldFocus,
        accessibility: String
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            TextField(placeholder, text: text)
                .sharpitKeyboard(keyboard)
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body, digits: true))
                .foregroundStyle(SharpitColor.foreground)
                .multilineTextAlignment(.trailing)
                // Sized to its figure, so figure and unit sit together in the middle of the capsule
                // instead of against its right edge.
                .fixedSize()
                .focused($focusedField, equals: focus)
                .accessibilityLabel(accessibility)
            Text(unit)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .subheadline))
                .foregroundStyle(SharpitColor.slate)
                .lineLimit(1)
                .fixedSize()
                .accessibilityHidden(true)
        }
        .padding(.horizontal, SharpitSpacing.sm)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(Capsule().fill(SharpitColor.tile))
        .overlay {
            if focusedField == focus {
                Capsule().strokeBorder(SharpitColor.foreground, lineWidth: 1)
            }
        }
        .contentShape(Capsule())
        .onTapGesture { focusedField = focus }
    }

    @ViewBuilder
    private func holdPage(id: UUID) -> some View {
        if let set = session.targets.first(where: { $0.id == id }) {
            GuidedHoldPage(
                exerciseName: set.exerciseName,
                clock: GuidedHoldClock(
                    durationSec: set.loggedDurationSec ?? set.targetDurationSec ?? GuidedHoldClock.fallbackSec,
                    perSide: set.perSide
                )
            ) {
                completeSet(id: id)
                if path.last == .hold(id) { path.removeLast() }
            }
        }
    }

    // MARK: - Rest

    // MARK: - Ressenti

    private var isRecap: Bool {
        if case .recap = phase { return true }
        return false
    }

    /// « Comment s'est passée la séance ? »: the effort on a dial (`GuidedEffortDial`, the athlete's
    /// call), its word and what that level means, the feeling, then the save docked.
    private var summaryPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
                Text("Comment s'est passée la séance ?")
                    .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title))
                    .tracking(-0.5)
                    .foregroundStyle(SharpitColor.foreground)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                GuidedEffortDial(value: $rpe)
                    .frame(maxWidth: 320)
                    .frame(maxWidth: .infinity)

                // The level's word and what it means; height reserved so a turn never moves the page.
                VStack(spacing: SharpitSpacing.xs) {
                    Text(rpe.flatMap(SessionEffortReadout.word) ?? String(localized: "Tourne la jauge"))
                        .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title))
                        .foregroundStyle(rpe == nil ? SharpitColor.slate : SharpitColor.foreground)
                    Text(GuidedStrengthReadout.effortMeaning(rpe) ?? " ")
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.slate)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 44, alignment: .top)
                }
                .frame(maxWidth: .infinity)

                CliniqueDivider()

                feelingPicker

                exerciseEfforts

                if let failure {
                    Label(failure, systemImage: "exclamationmark.triangle")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, SharpitSpacing.lg)
        }
        .safeAreaInset(edge: .bottom) {
            SharpitBareActions {
                SharpitPrimaryButton(
                    title: String(localized: "Enregistrer la séance"),
                    isBusy: isSaving
                ) {
                    Task { await save() }
                }
                .disabled(isSaving)
                // « Terminer » is not a one-way door: back to the sets, nothing lost.
                Button("Reprendre la séance") {
                    failure = nil
                    endedAt = nil
                    SharpitMotion.run { phase = .overview }
                }
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
                .frame(maxWidth: .infinity, minHeight: 44)
                .disabled(isSaving)
            }
        }
    }

    /// « Tes exercices »: one line per exercise done, its effort in words picked from a menu —
    /// reps left in reserve, which the muscle freshness and the next loads read (SHARPIT ADR-158).
    @ViewBuilder
    private var exerciseEfforts: some View {
        let names = session.exerciseGroups.map(\.name).filter { name in
            session.targets.contains { $0.exerciseName == name && $0.isDone }
        }
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tes exercices")
                    .font(SharpitTypography.sectionTitle)
                    .tracking(SharpitTypography.sectionTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                    if index > 0 { CliniqueDivider() }
                    Menu {
                        Picker(name, selection: effortBinding(name)) {
                            Text("Pas noté").tag(StrengthSetEffort?.none)
                            ForEach(StrengthSetEffort.allCases) { effort in
                                Text(effort.label).tag(StrengthSetEffort?.some(effort))
                            }
                        }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name)
                                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                                    .foregroundStyle(SharpitColor.foreground)
                                    .multilineTextAlignment(.leading)
                                if let effort = efforts[name] {
                                    Text(effort.hint)
                                        .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .caption))
                                        .foregroundStyle(SharpitColor.slate)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            Spacer(minLength: SharpitSpacing.xs)
                            Text(efforts[name]?.label ?? String(localized: "Noter"))
                                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .subheadline))
                                .foregroundStyle(efforts[name] == nil ? SharpitColor.slate : SharpitColor.foreground)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(SharpitColor.slate)
                        }
                        .padding(.vertical, 12)
                        .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .accessibilityHint(String(localized: "Dis comment étaient tes dernières séries"))
                }
            }
        }
    }

    private func effortBinding(_ name: String) -> Binding<StrengthSetEffort?> {
        Binding(get: { efforts[name] }, set: { efforts[name] = $0 })
    }

    /// The feeling on the five tiles, as the session's own sheet asks it.
    private var feelingPicker: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SessionFeelingPicker(selection: feeling) { feeling = $0 }
            // Reserve height so selecting doesn't jump the layout (CLS).
            Text(feeling?.hint ?? " ")
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .subheadline))
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(feeling == nil)
        }
    }

    // MARK: - Recap

    /// What was done, once it is saved: the seal, the session's name and when, its figures, then
    /// each exercise and its sets. « Voir l’activité » opens it in Activité; « Terminé » closes.
    private func recapPage(activityId: String) -> some View {
        let recap = GuidedStrengthRecap(session: session, endedAt: endedAt ?? .now)
        return ScrollView {
            VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
                VStack(spacing: SharpitSpacing.sm) {
                    GuidedSessionSavedSeal()
                    Text(session.title)
                        .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title))
                        .tracking(-0.5)
                        .foregroundStyle(SharpitColor.foreground)
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text(recap.when)
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                }
                .frame(maxWidth: .infinity)

                recapFigures(recap)

                VStack(alignment: .leading, spacing: 0) {
                    Text("Exercices")
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                        .padding(.bottom, SharpitSpacing.xs)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(recap.exercises) { exercise in
                        CliniqueDivider()
                        HStack(alignment: .top, spacing: SharpitSpacing.sm) {
                            ExerciseThumbView(catalogId: exercise.catalogId, name: exercise.name, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body))
                                    .foregroundStyle(SharpitColor.foreground)
                                ForEach(Array(exercise.lines.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .subheadline, digits: true))
                                        .foregroundStyle(SharpitColor.slate)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 12)
                        .accessibilityElement(children: .combine)
                    }
                    CliniqueDivider()
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, SharpitSpacing.lg)
        }
        // A session saved is the win: paper falls over its recap, once (the athlete's call).
        .overlay(alignment: .top) {
            GuidedConfetti()
                .ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom) {
            SharpitBareActions {
                HStack(spacing: SharpitSpacing.sm) {
                    if router != nil {
                        Button {
                            leaveRecap(activityId: activityId, opening: true)
                        } label: {
                            Text("Voir l’activité").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(CliniqueButtonStyle(kind: .secondary, isLarge: true))
                    }
                    Button {
                        leaveRecap(activityId: activityId, opening: false)
                    } label: {
                        Text("Terminé").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                }
            }
        }
    }

    /// Two figures a row between hairlines, as a session's page reads them.
    private func recapFigures(_ recap: GuidedStrengthRecap) -> some View {
        var figures: [(String, String)] = [
            (String(localized: "Durée"), recap.duration),
            (String(localized: "Séries"), "\(recap.sets)"),
        ]
        if recap.reps > 0 { figures.append((String(localized: "Répétitions"), "\(recap.reps)")) }
        if recap.volumeKg > 0 {
            figures.append((String(localized: "Volume"), "\(GuidedStrengthSetTarget.volumeFigure(recap.volumeKg)) kg"))
        }
        if let rpe {
            let word = SessionEffortReadout.word(rpe).map { " · \($0)" } ?? ""
            figures.append((String(localized: "Effort"), "\(rpe)/10\(word)"))
        }
        let rows = stride(from: 0, to: figures.count, by: 2).map { Array(figures[$0..<min($0 + 2, figures.count)]) }
        return VStack(spacing: 0) {
            CliniqueDivider()
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: SharpitSpacing.md) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, figure in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(figure.0)
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.slate)
                            Text(figure.1)
                                .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title3, digits: true))
                                .foregroundStyle(SharpitColor.foreground)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                    if row.count == 1 { Spacer().frame(maxWidth: .infinity) }
                }
                .padding(.vertical, 12)
                CliniqueDivider()
            }
        }
    }

    /// The screen behind is told now (its toast, its refresh), then the session leaves; « Voir
    /// l’activité » then opens the session in Activité.
    private func leaveRecap(activityId: String, opening: Bool) {
        finish?.onFinished(activityId)
        close()
        if opening { router?.openActivity(id: activityId) }
    }

    // MARK: - Actions

    private func completeSet(id: UUID) {
        // Paused, nothing is ticked — from the page or the Live Activity.
        guard !session.isPaused, let done = session.targets.first(where: { $0.id == id }) else { return }
        // The card closes into its line and the next set opens into the card, rather than swapping.
        SharpitMotion.run { session.completeSet(id: id) }
        // An exercise's last set is a win, felt as one (docs/adr/0045); any other set, a notch.
        let finishesExercise = session.setInHand(ofExercise: done.exerciseName) == nil
        SharpitHaptics.play(finishesExercise ? .success : .notch(major: true))
        // The page stays on the exercise: it never turns by itself, not even on its last set (the
        // athlete's call, 2026-12-05). Pinned, or it would follow the session's next set.
        if selectedExercise == nil { selectedExercise = done.exerciseName }
        // Inside a pair the card is the same: only the figure above it and the strip follow the
        // exercise whose turn it is.
        if let next = session.setsInTurn(with: done.exerciseName).first(where: { !$0.isDone && !$0.isSkipped }),
           next.exerciseName != done.exerciseName {
            Task {
                // The tick is seen first; sent with it, the strip's scroll was lost in its animation.
                try? await Task.sleep(for: .milliseconds(350))
                // Picked something else meanwhile: the athlete's choice stands.
                guard selectedExercise == done.exerciseName else { return }
                selectExercise(next.exerciseName)
            }
        }
        guard !isLogging, let seconds = GuidedRestPolicy.seconds(after: done, next: session.current) else { return }
        startRest(seconds: seconds)
    }

    private func startRest(seconds: Int, next: GuidedStrengthSetTarget? = nil) {
        let nextSet = next ?? session.current
        let resuming = restPaused
        let endsAt = Date().addingTimeInterval(TimeInterval(max(seconds, 0)))
        restTask?.cancel()
        restEndsAt = endsAt
        if !resuming { restTotal = seconds }
        restPaused = false
        restPausedRemaining = 0
        GuidedStrengthRestLiveActivityController.shared.setContext(.init(session: session))
        GuidedStrengthRestLiveActivityController.shared.startRest(
            sessionTitle: session.title,
            startedAt: session.startedAt,
            endsAt: endsAt,
            nextExercise: nextSet?.exerciseName ?? "",
            nextSetLine: nextSet.map { String(localized: "série \($0.setNumber) · \($0.readoutLine)") } ?? ""
        )
        scheduleRestWake(at: endsAt)
    }

    private func extendRest(by seconds: Int) {
        if restPaused {
            restPausedRemaining += seconds
            restTotal += seconds
            GuidedStrengthRestLiveActivityController.shared.setPaused(remaining: restPausedRemaining)
            return
        }
        guard let endsAt = restEndsAt else { return }
        let nextEnds = endsAt.addingTimeInterval(TimeInterval(seconds))
        restEndsAt = nextEnds
        restTotal += seconds
        GuidedStrengthRestLiveActivityController.shared.updateEndsAt(nextEnds)
        scheduleRestWake(at: nextEnds)
    }

    /// A Live Activity button, run in the app: the same actions as the session's own controls.
    private func handleLiveAction(_ action: GuidedStrengthLiveAction) {
        guard phase == .overview else { return }
        switch action {
        case .completeSet:
            if let current = session.current { completeSet(id: current.id) }
        case .skipSet:
            SharpitMotion.run { session.skipCurrent() }
            publishLiveActivityIfNeeded(forceActive: true)
        case let .adjustRest(seconds):
            guard restIsRunning else { return }
            if restRemaining + seconds <= 0 { endRest() } else { extendRest(by: seconds) }
        case .skipRest:
            if restIsRunning { endRest() }
        case .resumeRest:
            if restPaused { toggleRestPause() }
        }
    }

    /// « Terminer la séance »: the clocks stop and the session asks how it went. With no set done
    /// there is nothing to ask about nor to save: it just closes.
    private func finishSession() {
        guard session.completedCount > 0 else {
            stopTimers()
            close()
            return
        }
        if session.isPaused { session.resume() }
        // The activity stays: it shows the summary once saved, or picks up again on « Reprendre ».
        stopRest(keepingLiveActivity: false)
        endedAt = .now
        SharpitMotion.run { phase = .summary }
    }

    /// A pause stops the session's clock and any rest under way; resuming starts both again.
    private func togglePause() {
        if session.isPaused {
            session.resume()
            if restPaused { toggleRestPause() }
            publishLiveActivityIfNeeded(forceActive: true)
        } else {
            if restEndsAt != nil, !restPaused { toggleRestPause() }
            session.pause()
            publishLiveActivityIfNeeded(forceActive: true)
        }
    }

    private func toggleRestPause() {
        if restPaused {
            startRest(seconds: max(restPausedRemaining, 1))
            return
        }
        let remaining = restRemaining
        restTask?.cancel()
        restTask = nil
        restEndsAt = nil
        restPaused = true
        restPausedRemaining = remaining
        GuidedStrengthRestLiveActivityController.shared.setPaused(remaining: remaining)
    }

    private func scheduleRestWake(at endsAt: Date) {
        restTask?.cancel()
        restTask = Task { @MainActor in
            let delay = endsAt.timeIntervalSinceNow
            if delay > 0 {
                try? await Task.sleep(for: .seconds(delay))
            }
            guard !Task.isCancelled else { return }
            finishRestCountdown()
        }
    }

    private func syncRestIfExpired() {
        guard restIsRunning, !restPaused else { return }
        guard let endsAt = restEndsAt, endsAt.timeIntervalSinceNow <= 0 else { return }
        finishRestCountdown()
    }

    private func finishRestCountdown() {
        guard restIsRunning else { return }
        SharpitHaptics.play(.notch(major: true))
        endRest()
    }

    /// The rest ends where the athlete is; only a rest page on top is closed.
    private func endRest() {
        stopRest()
    }

    private func stopRest(keepingLiveActivity: Bool = true) {
        restTask?.cancel()
        restTask = nil
        restEndsAt = nil
        restTotal = 0
        restPaused = false
        restPausedRemaining = 0
        if keepingLiveActivity {
            publishLiveActivityIfNeeded(forceActive: true)
        }
    }

    private func stopTimers() {
        stopRest(keepingLiveActivity: false)
        GuidedStrengthRestLiveActivityController.shared.end()
    }

    private func publishLiveActivityIfNeeded(forceActive: Bool = false) {
        guard !isLogging else { return }
        guard phase == .overview else { return }
        if restIsRunning, !forceActive { return }

        GuidedStrengthRestLiveActivityController.shared.setContext(.init(session: session))
        let focus = focusedExercise
        let current = session.current
        let exercise = focus ?? current?.exerciseName ?? ""
        let detail: String = {
            if session.isPaused { return String(localized: "En pause") }
            if let current, current.exerciseName == exercise {
                return String(localized: "série \(current.setNumber) · \(current.readoutLine)")
            }
            if let focus,
               let group = session.exerciseGroups.first(where: { $0.name == focus }) {
                let done = group.doneCount(in: session.targets)
                return String(localized: "\(done)/\(group.indices.count) séries")
            }
            return String(localized: "\(session.completedCount) série\(session.completedCount == 1 ? "" : "s")")
        }()

        if forceActive {
            GuidedStrengthRestLiveActivityController.shared.resumeActive(
                nextExercise: exercise,
                nextSetLine: detail
            )
        }
        GuidedStrengthRestLiveActivityController.shared.ensureActive(
            sessionTitle: session.title,
            startedAt: session.startedAt,
            nextExercise: exercise,
            nextSetLine: detail
        )
    }

    /// Saved or quit: off the dock when it runs there, else the cover closes.
    private func close() {
        if let dock, !isLogging { dock.end() } else { dismiss() }
    }

    private func save() async {
        if session.completedCount == 0 {
            close()
            return
        }
        isSaving = true
        failure = nil
        defer { isSaving = false }
        guard let finish else { return }
        let draft = session.activityDraft(finishedAt: endedAt ?? .now, rpe: rpe, feeling: feeling, efforts: efforts)
        guard draft.missingRequirement == nil else {
            failure = draft.missingRequirement
            return
        }
        do {
            // A fresh token per try: one read before a slow first try is refused on the next.
            let activityId = try await SharpitRetry.run {
                try await finish.client.createActivity(draft.creation(), token: try await finish.tokenProvider())
            }
            if let plannedId = session.plannedSessionId, let token = try? await finish.tokenProvider() {
                try? await finish.linker?.link(sessionId: plannedId, activityId: activityId, token: token)
            }
            ReviewPrompt.askAfterWin(requestReview)
            // Mirrored into Apple Santé behind: the session is saved either way.
            let (title, start, end) = (session.title, session.startedAt, endedAt ?? .now)
            Task { try? await HealthKitWriter().saveStrengthWorkout(activityId: activityId, title: title, start: start, end: end) }
            // The sets just saved are the next session's defaults.
            Task { await StrengthLibraryStore.shared.load(tokenProvider: finish.tokenProvider, fresh: true) }
            // The recap first; the screen behind is told when it closes (`leaveRecap`).
            let recap = GuidedStrengthRecap(session: session, endedAt: endedAt ?? .now)
            GuidedStrengthRestLiveActivityController.shared.finish(
                summary: .init(duration: recap.duration, sets: recap.sets, volumeKg: recap.volumeKg)
            )
            SharpitMotion.run { phase = .recap(activityId: activityId) }
        } catch let SharpitAPIError.message(reason) {
            failure = reason
        } catch {
            failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "La séance"))
        }
    }

    private func repsText(for id: UUID) -> Binding<String> {
        Binding(
            get: {
                if focusedField == .reps(id), let draft = repsDraft[id] { return draft }
                guard let reps = session.targets.first(where: { $0.id == id })?.loggedReps else { return "" }
                return "\(reps)"
            },
            set: { text in
                repsDraft[id] = text
                guard let index = session.targets.firstIndex(where: { $0.id == id }) else { return }
                let digits = text.filter(\.isNumber)
                if let value = Int(digits) {
                    session.targets[index].loggedReps = min(max(value, 0), 500)
                } else if digits.isEmpty {
                    session.targets[index].loggedReps = 0
                }
            }
        )
    }

    private func weightText(for id: UUID) -> Binding<String> {
        Binding(
            get: {
                if focusedField == .weight(id), let draft = weightDraft[id] { return draft }
                guard let kg = session.targets.first(where: { $0.id == id })?.loggedWeightKg else { return "" }
                return ActivityDraft.number(kg, digits: 1)
            },
            set: { text in
                weightDraft[id] = text
                guard let index = session.targets.firstIndex(where: { $0.id == id }) else { return }
                let trimmed = text.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty {
                    session.targets[index].loggedWeightKg = nil
                } else if let value = ActivityDraft.parse(trimmed) {
                    session.targets[index].loggedWeightKg = value
                }
            }
        )
    }

    private func durationText(for id: UUID) -> Binding<String> {
        Binding(
            get: {
                if focusedField == .duration(id), let draft = durationDraft[id] { return draft }
                guard let set = session.targets.first(where: { $0.id == id }),
                      let sec = set.loggedDurationSec
                else { return "" }
                if set.durationUsesMinutes {
                    return "\(max(sec / 60, sec > 0 ? 1 : 0))"
                }
                return "\(sec)"
            },
            set: { text in
                durationDraft[id] = text
                guard let index = session.targets.firstIndex(where: { $0.id == id }) else { return }
                let digits = text.filter(\.isNumber)
                let usesMinutes = session.targets[index].durationUsesMinutes
                if let value = Int(digits) {
                    let sec = usesMinutes ? min(max(value, 0), 180) * 60 : min(max(value, 0), 3600)
                    session.targets[index].loggedDurationSec = sec
                } else if digits.isEmpty {
                    session.targets[index].loggedDurationSec = 0
                }
            }
        )
    }
}

/// « Séance enregistrée »: the recap's seal, arriving once with the page, under the confetti.
private struct GuidedSessionSavedSeal: View {
    @State private var shown = false

    var body: some View {
        CliniqueStatusPill(String(localized: "Séance enregistrée"), status: .good)
            .scaleEffect(shown ? 1 : 0.85)
            .opacity(shown ? 1 : 0)
            .onAppear { SharpitMotion.run(SharpitMotion.reveal) { shown = true } }
    }
}

/// The heart-rate chip of the session's bar, on its own: it alone is redrawn when the sensor
/// speaks. Read in the session's page, each beat redrew every exercise card, once a second, under
/// a scrolling finger.
/// A row of the reorder column (plan 007). The finger's offset is this row's own gesture state, so a
/// drag frame redraws the row alone; the page hears only a lift, each place crossed, and the drop.
/// Lifted, the row takes no animation: the rows it passes spring, it stays under the finger.
private struct GuidedReorderRow: View {
    let group: GuidedStrengthExerciseGroup
    let index: Int
    let count: Int
    let namespace: Namespace.ID
    let rowHeight: CGFloat
    let isLifted: Bool
    let lift: () -> Void
    let move: (_ toIndex: Int) -> Void
    let drop: () -> Void
    let moveBy: (_ delta: Int) -> Void

    @GestureState private var translation: CGFloat = 0
    /// The name arrives once the picture has flown in: a 6 pt rise and a fade (`SharpitMotion.arrival`).
    @State private var hasArrived = false
    /// Where the row stood when the finger took it: the offset is counted from there.
    @State private var startIndex: Int?

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            ExerciseThumbView(catalogId: group.exerciseCatalogId, name: group.name, size: 48)
                .background(SharpitColor.tile)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(SharpitColor.divider, lineWidth: 1))
                .matchedGeometryEffect(id: group.name, in: namespace)
            Text(group.name)
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
                .lineLimit(1)
                .opacity(hasArrived ? 1 : 0)
                .offset(y: hasArrived ? 0 : 6)
            Spacer(minLength: SharpitSpacing.xs)
            // The handle alone drags: the row itself still scrolls a long column.
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(SharpitColor.slate)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                // Before the column's own scroll, which otherwise takes a vertical drag first.
                .highPriorityGesture(dragGesture)
                .accessibilityHidden(true)
        }
        .frame(height: rowHeight)
        // In the hand: a touch larger, centred, as a card picked up.
        .scaleEffect(isLifted ? 1.02 : 1)
        .animation(SharpitMotion.selection, value: isLifted)
        .onAppear { SharpitMotion.run(SharpitMotion.arrival) { hasArrived = true } }
        .background {
            if isLifted {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(SharpitColor.card)
                    .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                    .padding(.horizontal, -SharpitSpacing.xs)
            }
        }
        .overlay(alignment: .bottom) {
            if index < count - 1, !isLifted { Rectangle().fill(SharpitColor.divider).frame(height: 1) }
        }
        .offset(y: isLifted ? translation - CGFloat(index - (startIndex ?? index)) * rowHeight : 0)
        .transaction { if isLifted { $0.animation = nil } }
        .zIndex(isLifted ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(group.name), exercice \(index + 1) sur \(count)")
        .accessibilityAction(named: Text("Monter")) { moveBy(-1) }
        .accessibilityAction(named: Text("Descendre")) { moveBy(1) }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating($translation) { value, state, _ in state = value.translation.height }
            .onChanged { value in
                let start = startIndex ?? index
                if startIndex == nil {
                    startIndex = index
                    lift()
                }
                let steps = Int((value.translation.height / rowHeight).rounded())
                let target = min(max(start + steps, 0), count - 1)
                if target != index { move(target) }
            }
            .onEnded { _ in
                startIndex = nil
                drop()
            }
    }
}

/// A figure of the page's foot: its glyph on a round tile in its hue, the value in ink.
private struct GuidedSessionStat: View {
    /// A value's shape: its digits as 0, the rest kept — « 12:34 » → « 00:00 ».
    nonisolated static func shape(of value: String) -> String {
        String(value.map { $0.isNumber ? "0" : $0 })
    }

    let symbol: String
    let tint: Color
    let mark: Color
    let value: String
    /// The value whose shape sets the width, when it is not the value itself (a countdown's start).
    var reserve: String? = nil
    /// The figures roll downwards, as a countdown's do.
    var countsDown = false
    /// What is left of a countdown, 1 → 0: a ring round the tile that empties.
    var progress: Double? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(mark)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint))
                .overlay {
                    if let progress {
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(mark, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            // Reduce Motion: the ring steps once a second instead of draining.
                            .animation(reduceMotion ? nil : .linear(duration: 1), value: progress)
                    }
                }
                .accessibilityHidden(true)
            // Centred on its own shape: every digit read as 0, so the value holds its width from one
            // second to the next (tabular figures) and the block stays centred in its column; the
            // width changes only when a digit is added — at 10 min, at an hour, at 100 bpm.
            Text(Self.shape(of: reserve ?? value))
                .hidden()
                .overlay {
                    Text(value)
                        .foregroundStyle(SharpitColor.foreground)
                        .contentTransition(.numericText(countsDown: countsDown))
                }
                .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body, digits: true))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
    }
}

/// Rests the exercise strip on the stop nearest to where the finger's fling would end.
private struct StripStopBehavior: ScrollTargetBehavior {
    let stops: [CGFloat]

    nonisolated static func nearest(to x: CGFloat, in stops: [CGFloat]) -> Int {
        stops.indices.min { abs(stops[$0] - x) < abs(stops[$1] - x) } ?? 0
    }

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard !stops.isEmpty else { return }
        target.rect.origin.x = stops[Self.nearest(to: target.rect.minX, in: stops)]
    }
}

private struct GuidedHeartRateChip: View {
    enum Style { case bar, stat }

    @ObservedObject var monitor: GuidedHeartRateMonitor
    var style: Style = .bar
    let open: () -> Void

    /// Tap opens the BLE device picker. BPM only after a real connection.
    /// Toolbar `Label` drops its title; use Image + Text so the bpm stays visible.
    var body: some View {
        Button {
            open()
        } label: {
            if style == .stat {
                GuidedSessionStat(
                    symbol: heartRateChipSymbol, tint: SharpitColor.statusAlert, mark: SharpitColor.statusAlertMark,
                    value: monitor.status == .connected ? monitor.bpm.map(String.init) ?? "…" : heartRateChipTitle
                )
                .contentShape(Rectangle())
            } else {
                barLabel
            }
        }
        .buttonStyle(.plain)
        // Force the toolbar to refresh when bpm ticks (principal placement can stall).
        .id("\(monitor.status)-\(monitor.bpm ?? -1)")
        .accessibilityLabel(heartRateAccessibilityLabel)
        .accessibilityHint("Choisir un capteur cardiaque Bluetooth")
    }

    private var barLabel: some View {
            HStack(spacing: 4) {
                Image(systemName: heartRateChipSymbol)
                    .font(SharpitTypography.meta)
                if let bpm = monitor.bpm, monitor.status == .connected {
                    Text("\(bpm)")
                        .font(SharpitTypography.bodyEmphasis)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("bpm")
                        .font(SharpitTypography.meta)
                } else {
                    Text(heartRateChipTitle)
                        .font(SharpitTypography.meta)
                }
            }
            .foregroundStyle(heartRateChipColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .fixedSize(horizontal: true, vertical: false)
            .contentShape(Rectangle())
    }

    private var heartRateChipSymbol: String {
        switch monitor.status {
        case .connected: return "heart.fill"
        case .unauthorized, .unavailable: return "heart.slash"
        default: return "heart"
        }
    }

    private var heartRateChipTitle: String {
        switch monitor.status {
        case .scanning, .connecting: return "…"
        case .connected where monitor.bpm == nil: return "…"
        case .connected: return String(localized: "FC")
        default: return String(localized: "FC")
        }
    }

    private var heartRateChipColor: Color {
        // Red only beside a figure: connected but silent, the red heart said nothing.
        if monitor.status == .connected, monitor.bpm != nil {
            return SharpitColor.destructive
        }
        return SharpitColor.slate
    }

    private var heartRateAccessibilityLabel: String {
        if let bpm = monitor.bpm, monitor.status == .connected {
            return String(localized: "Fréquence cardiaque \(bpm) battements par minute")
        }
        switch monitor.status {
        case .scanning, .connecting: return String(localized: "Recherche du capteur cardiaque")
        case .unauthorized, .unavailable: return String(localized: "Capteur cardiaque indisponible")
        case .connected: return String(localized: "Capteur cardiaque connecté")
        default: return String(localized: "Connecter un capteur cardiaque")
        }
    }
}
