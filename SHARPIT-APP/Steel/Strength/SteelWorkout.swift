import Foundation
import Observation

/// A strength session being done: the sets, the rest between them, a hold being counted, how it ended.
/// It outlives its page: put aside, it keeps counting (`SteelWorkoutHost`).
@Observable
final class SteelWorkout {
    /// A rest that runs to an instant, or stands still while the session is paused.
    struct Rest: Equatable {
        var endsAt: Date
        var total: Int
        var held: Int?

        func remaining(at date: Date) -> Double { held.map(Double.init) ?? max(0, endsAt.timeIntervalSince(date)) }
    }

    struct Hold: Equatable {
        let set: GuidedStrengthSetTarget
        let clock: GuidedHoldClock
        var startedAt: Date
    }

    enum Stage: Equatable { case sets, rest, hold, end }

    private(set) var session: GuidedStrengthSession { didSet { if session != oldValue { onKept(session) } } }
    private(set) var rest: Rest?
    private(set) var hold: Hold?
    private(set) var endedAt: Date?
    /// The rest is counted while the athlete looks at the sets.
    var isLookingAway = false
    private(set) var efforts: [String: StrengthSetEffort] = [:]
    var rpe: SteelEffortWord?
    private(set) var isSaving = false
    private(set) var failure: String?
    let finish: GuidedStrengthFinishContext
    /// Held, not observed here: a beat a second would redraw the page.
    @ObservationIgnored let heart = GuidedHeartRateMonitor()

    private var chosen: String?
    private var picked: UUID?
    @ObservationIgnored private var waking: Task<Void, Never>?
    @ObservationIgnored private let onKept: (GuidedStrengthSession) -> Void
    @ObservationIgnored private let live: GuidedStrengthRestLiveActivityController?
    @ObservationIgnored private let library: StrengthLibraryStore

    /// Without `live`, nothing is shown on the Lock Screen: a test, a demo.
    init(
        session: GuidedStrengthSession, finish: GuidedStrengthFinishContext, live: GuidedStrengthRestLiveActivityController? = .shared,
        library: StrengthLibraryStore = .shared, onKept: @escaping (GuidedStrengthSession) -> Void = { _ in }
    ) {
        self.session = session
        self.finish = finish
        self.live = live
        self.library = library
        self.onKept = onKept
    }

    // MARK: - Read

    var stage: Stage {
        if endedAt != nil { return .end }
        if hold != nil { return .hold }
        return rest != nil && !isLookingAway ? .rest : .sets
    }

    var groups: [GuidedStrengthExerciseGroup] { session.exerciseGroups }

    /// The exercise on the page: the one gone to, else the one holding the next set, else the last.
    var shown: GuidedStrengthExerciseGroup? {
        let groups = groups
        return [chosen, session.current?.exerciseName].compactMap(\.self).lazy.compactMap { name in groups.first { $0.name == name } }.first ?? groups.last
    }

    var sets: [GuidedStrengthSetTarget] { shown.map { group in group.indices.map { session.targets[$0] } } ?? [] }

    /// The set the sentence speaks of: the one touched, else the first left to do.
    var inHand: GuidedStrengthSetTarget? { sets.first { $0.id == picked } ?? sets.first { !$0.isDone && !$0.isSkipped } }

    /// The exercise after the one shown that still has something to do, the first of the session if need be.
    var next: GuidedStrengthExerciseGroup? {
        let groups = groups
        guard let at = groups.firstIndex(where: { $0.id == shown?.id }) else { return nil }
        return (groups[(at + 1)...] + groups[..<at]).first { group in
            group.indices.contains { !session.targets[$0].isDone && !session.targets[$0].isSkipped }
        }
    }

    // MARK: - Sets

    func go(to exercise: String) { (chosen, picked) = (exercise, nil) }
    func pick(_ set: UUID) { picked = set }

    /// « Série faite », or « Commencer » for a set that is held.
    func act() {
        guard let set = inHand, !session.isPaused else { return }
        if set.isHold { start(set) } else { complete(set.id) }
    }

    func complete(_ id: UUID) {
        guard !session.isPaused, let done = session.targets.first(where: { $0.id == id }) else { return }
        session.completeSet(id: id)
        SharpitHaptics.play(session.setInHand(ofExercise: done.exerciseName) == nil ? .success : .notch(major: true))
        (chosen, picked) = (done.exerciseName, nil)
        guard let seconds = GuidedRestPolicy.seconds(after: done, next: session.current) else { return publish(force: true) }
        startRest(seconds)
    }

    func undo(_ id: UUID) {
        session.uncompleteSet(id: id)
        publish(force: true)
    }

    func set(reps: Int, of id: UUID) { change(id) { $0.loggedReps = min(500, max(0, reps)) } }
    func set(kilograms: Double, of id: UUID) { change(id) { $0.loggedWeightKg = kilograms > 0 ? kilograms : nil } }
    func set(seconds: Int, of id: UUID) { change(id) { $0.loggedDurationSec = max(5, seconds) } }
    func set(kind: StrengthSetKind, of id: UUID) { session.setKind(kind, id: id) }
    func count(inTime: Bool, _ id: UUID) { session.setUsesDuration(id: id, inTime) }
    func removeSet(_ id: UUID) { session.removeSet(id: id) }

    func addSet() {
        guard let name = shown?.name else { return }
        session.addSet(toExercise: name)
        (chosen, picked) = (name, nil)
    }

    /// The figures move under the finger; the Lock Screen follows once the set is done.
    private func change(_ id: UUID, _ edit: (inout GuidedStrengthSetTarget) -> Void) {
        guard let index = session.targets.firstIndex(where: { $0.id == id }) else { return }
        picked = id
        edit(&session.targets[index])
    }

    // MARK: - Exercises

    func add(_ picks: [ExercisePick]) {
        let known = Set(groups.map(\.name))
        session.insertExercises(picks, shown.map { .after($0.name) } ?? .end)
        if let added = groups.first(where: { !known.contains($0.name) }) { go(to: added.name) }
    }

    func replaceShown(with pick: ExercisePick) {
        guard let name = shown?.name, let index = groups.firstIndex(where: { $0.name == name }), session.replaceExercise(name, with: pick) else { return }
        go(to: groups[index].name)
    }

    func remove(_ exercise: String) {
        session.removeExercise(exercise)
        if chosen == exercise { chosen = nil }
        publish(force: rest == nil)
    }

    /// Moves an exercise to a place among the others, its sets with it.
    func move(from: Int, to: Int) {
        session.moveExercises(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
    }

    // MARK: - Rest

    private func startRest(_ seconds: Int) {
        rest = Rest(endsAt: .now.addingTimeInterval(Double(seconds)), total: seconds)
        isLookingAway = false
        tellRest()
    }

    private func tellRest() {
        guard let rest else { return }
        let next = session.current
        live?.setContext(.init(session: session))
        live?.startRest(
            sessionTitle: session.title, startedAt: session.startedAt, endsAt: rest.endsAt, nextExercise: next?.exerciseName ?? "",
            nextSetLine: next.map { String(localized: "série \($0.setNumber) · \($0.readoutLine)") } ?? ""
        )
        wake(at: rest.endsAt)
    }

    func stretchRest(by seconds: Int, now: Date = .now) {
        guard var rest else { return }
        if rest.remaining(at: now) + Double(seconds) <= 0 { return endRest() }
        rest.total = max(1, rest.total + seconds)
        if let held = rest.held {
            rest.held = held + seconds
            self.rest = rest
            live?.setPaused(remaining: held + seconds)
        } else {
            rest.endsAt += Double(seconds)
            self.rest = rest
            live?.updateEndsAt(rest.endsAt)
            wake(at: rest.endsAt)
        }
    }

    /// The page then turns to what comes next, as the rest announced it.
    func endRest() {
        waking?.cancel()
        rest = nil
        isLookingAway = false
        (chosen, picked) = (nil, nil)
        publish(force: true)
    }

    // MARK: - Hold

    private func start(_ set: GuidedStrengthSetTarget) {
        if rest != nil { endRest() }
        chosen = set.exerciseName
        let clock = GuidedHoldClock(durationSec: set.loggedDurationSec ?? set.targetDurationSec ?? GuidedHoldClock.fallbackSec, perSide: set.perSide)
        hold = Hold(set: set, clock: clock, startedAt: .now)
        wake(at: .now.addingTimeInterval(Double(clock.totalSec)))
    }

    /// Past the count-in or the change of sides, at once.
    func skipAhead(now: Date = .now) {
        guard var hold, let target = hold.clock.skipTarget(from: hold.clock.phase(elapsed: now.timeIntervalSince(hold.startedAt))) else { return }
        hold.startedAt = now.addingTimeInterval(-target)
        self.hold = hold
        wake(at: hold.startedAt.addingTimeInterval(Double(hold.clock.totalSec)))
    }

    /// Stopped short, the set is written as long as it was held; before it began, it is still to do.
    func stopHold(now: Date = .now) {
        guard let hold else { return }
        waking?.cancel()
        self.hold = nil
        let elapsed = now.timeIntervalSince(hold.startedAt)
        guard let held = Self.held(hold.clock, elapsed: elapsed) else { return }
        finish(hold.set, held: held)
    }

    /// The seconds held, the shorter side's when there are two; nil when nothing was.
    static func held(_ clock: GuidedHoldClock, elapsed: TimeInterval) -> Int? {
        var left = elapsed
        var sides: [Int] = []
        for segment in clock.segments {
            if case .hold = segment.step, left > 0 { sides.append(min(segment.seconds, Int(left.rounded(.down)))) }
            left -= Double(segment.seconds)
        }
        // A side stopped as it began says nothing of the other.
        let done = sides.filter { $0 >= 3 }
        return done.min()
    }

    private func finish(_ set: GuidedStrengthSetTarget, held: Int) {
        let asked = set.loggedDurationSec
        if held < set.loggedDurationSec ?? 0 { change(set.id) { $0.loggedDurationSec = held } }
        complete(set.id)
        // One set cut short does not shorten those after it.
        if let next = session.setInHand(ofExercise: set.exerciseName), next.isHold, next.loggedDurationSec != asked,
           let index = session.targets.firstIndex(where: { $0.id == next.id }) {
            session.targets[index].loggedDurationSec = asked
        }
    }

    // MARK: - Time

    private func wake(at date: Date) {
        waking?.cancel()
        waking = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            self?.catchUp()
        }
    }

    /// What ended while nobody looked, the iPhone locked, ends now.
    func catchUp(now: Date = .now) {
        if let hold, now.timeIntervalSince(hold.startedAt) >= Double(hold.clock.totalSec) - 0.05 {
            self.hold = nil
            finish(hold.set, held: hold.clock.durationSec)
        } else if let rest, rest.held == nil, rest.remaining(at: now) <= 0.05 {
            SharpitHaptics.play(.notch(major: true))
            endRest()
        }
    }

    func togglePause(now: Date = .now) {
        if session.isPaused {
            session.resume(at: now)
            if let held = rest?.held {
                rest?.held = nil
                rest?.endsAt = now.addingTimeInterval(Double(held))
                tellRest()
            } else {
                publish(force: true)
            }
        } else {
            if hold != nil { stopHold(now: now) }
            if let left = rest?.remaining(at: now), rest?.held == nil {
                waking?.cancel()
                rest?.held = Int(left.rounded(.up))
                live?.setPaused(remaining: Int(left.rounded(.up)))
            }
            session.pause(at: now)
            if rest == nil { publish(force: true) }
        }
    }

    // MARK: - Lock Screen

    func appear() {
        guard live != nil else { return }
        publish()
        heart.startIfEnabled()
        GuidedStrengthLiveActions.register { [weak self] in self?.handle($0) }
    }

    func leave() {
        waking?.cancel()
        heart.stop()
        guard live != nil else { return }
        GuidedStrengthLiveActions.unregister()
        if endedAt == nil { live?.end() }
    }

    func handle(_ action: GuidedStrengthLiveAction) {
        guard endedAt == nil else { return }
        switch action {
        case .completeSet: if let set = session.current { complete(set.id) }
        case .skipSet:
            session.skipCurrent()
            publish(force: true)
        case .adjustRest(let seconds): stretchRest(by: seconds)
        case .skipRest: if rest != nil { endRest() }
        case .resumeRest: if session.isPaused { togglePause() }
        }
    }

    func publish(force: Bool = false) {
        guard let live, endedAt == nil, rest == nil || force else { return }
        live.setContext(.init(session: session))
        let current = session.current
        let exercise = current?.exerciseName ?? shown?.name ?? ""
        let line = session.isPaused
            ? String(localized: "En pause")
            : current.map { String(localized: "série \($0.setNumber) · \($0.readoutLine)") }
                ?? String(localized: "\(session.completedCount) série\(session.completedCount == 1 ? "" : "s")")
        if force { live.resumeActive(nextExercise: exercise, nextSetLine: line) }
        live.ensureActive(sessionTitle: session.title, startedAt: session.startedAt, nextExercise: exercise, nextSetLine: line)
    }

    // MARK: - End

    func end(now: Date = .now) {
        if session.isPaused { session.resume(at: now) }
        waking?.cancel()
        (rest, hold) = (nil, nil)
        endedAt = now
    }

    func goBack() {
        endedAt = nil
        failure = nil
        publish(force: true)
    }

    func rate(_ exercise: String, _ effort: StrengthSetEffort) { efforts[exercise] = effort }

    var recap: GuidedStrengthRecap { GuidedStrengthRecap(session: session, endedAt: endedAt ?? .now) }

    /// The activity's id once it is kept, nil when it could not be: the reason is then on the page.
    func save() async -> String? {
        guard !isSaving else { return nil }
        isSaving = true
        failure = nil
        defer { isSaving = false }
        let end = endedAt ?? .now
        let draft = session.activityDraft(finishedAt: end, rpe: rpe?.rawValue, efforts: efforts)
        if let missing = draft.missingRequirement {
            failure = missing
            return nil
        }
        do {
            // A fresh token per try: one read before a slow first try is refused on the next.
            let id = try await SharpitRetry.run { [finish] in try await finish.client.createActivity(draft.creation(), token: try await finish.tokenProvider()) }
            if let planned = session.plannedSessionId, let token = try? await finish.tokenProvider() {
                try? await finish.linker?.link(sessionId: planned, activityId: id, token: token)
            }
            if let live {
                // Mirrored into Apple Santé behind: the session is saved either way.
                let (title, start) = (session.title, session.startedAt)
                Task { try? await HealthKitWriter().saveStrengthWorkout(activityId: id, title: title, start: start, end: end) }
                live.finish(summary: .init(duration: recap.duration, sets: recap.sets, volumeKg: recap.volumeKg))
            }
            // The sets just saved are the next session's defaults.
            Task { [library, finish] in await library.load(tokenProvider: finish.tokenProvider, fresh: true) }
            return id
        } catch let SharpitAPIError.message(reason) {
            failure = reason
        } catch {
            failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "La séance"))
        }
        return nil
    }

    /// What was last lifted or held opens each set the plan leaves without a figure.
    func readHistory() async {
        let known = await library.load(tokenProvider: finish.tokenProvider)
        session.applyHistory(known)
    }
}
