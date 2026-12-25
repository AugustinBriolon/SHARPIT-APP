import Foundation

/// One prescribed set the athlete ticks off on the phone — Strong's CellSet, without the grid.
struct GuidedStrengthSetTarget: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    /// Changes when the athlete replaces the exercise, its sets kept (`replaceExercise`).
    var exerciseName: String
    /// Stable catalog handle: the exercise's motion, muscles and equipment are found by it.
    var exerciseCatalogId: String?
    var setNumber: Int
    var setCount: Int
    let targetReps: Int
    let targetWeightKg: Double?
    let targetDurationSec: Int?
    let restSec: Int?
    let restIsTimed: Bool
    var notes: String?
    /// Done one side then the other: the reps or the hold are per side, each set covers both.
    var perSide = false
    /// The letter shared by the exercises done in turn, nil for one done alone (SHARPIT ADR-233).
    var superset: String? = nil

    var loggedReps: Int
    var loggedWeightKg: Double?
    var loggedDurationSec: Int?
    /// Athlete can flip a set between load (reps × kg) and timed hold (min / s).
    var usesDuration: Bool
    var isDone: Bool
    var isSkipped: Bool
    /// Warm-up, drop set or to failure (SHARPIT ADR-163); a working set otherwise.
    var kind: StrengthSetKind = .working

    var isHold: Bool { usesDuration }

    /// Edit duration in whole minutes when the hold is ≥ 60 s (or unset).
    var durationUsesMinutes: Bool {
        let sec = loggedDurationSec ?? targetDurationSec ?? 0
        return sec == 0 || sec >= 60
    }

    var targetLine: String {
        if let duration = targetDurationSec, duration > 0, targetReps == 0 || usesDuration {
            return PlannedSessionFormat.durationSeconds(duration) + sideSuffix
        }
        var parts = ["\(targetReps) rep\(targetReps == 1 ? "" : "s")" + sideSuffix]
        if let kg = targetWeightKg, kg > 0 { parts.append(Self.kilograms(kg)) }
        return parts.joined(separator: " · ")
    }

    /// « par côté », or nothing.
    var sideSuffix: String { perSide ? String(localized: " par côté") : "" }

    /// `12 × 95 kg` as logged (or the prescription when still open).
    var readoutLine: String {
        if isHold {
            let sec = loggedDurationSec ?? targetDurationSec ?? 0
            return PlannedSessionFormat.durationSeconds(sec) + sideSuffix
        }
        let reps = isDone ? loggedReps : max(loggedReps, targetReps)
        let kg = isDone ? loggedWeightKg : (loggedWeightKg ?? targetWeightKg)
        // No load is no load: « 1 × 0 kg » read as a weight lifted.
        if let kg, kg > 0 {
            return "\(reps) × \(Self.kilograms(kg))" + sideSuffix
        }
        return "\(reps) rep\(reps == 1 ? "" : "s")" + sideSuffix
    }

    static func defaultUsesDuration(reps: Int, durationSec: Int?) -> Bool {
        (durationSec ?? 0) > 0 && reps == 0
    }

    nonisolated static func kilograms(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        guard rounded.isFinite else { return String(localized: "— kg") }
        if rounded == rounded.rounded() { return Int(exactly: rounded).map { "\($0) kg" } ?? String(localized: "— kg") }
        return String(format: String(localized: "%.1f kg"), rounded).replacingOccurrences(of: ".", with: ",")
    }

    /// Volume figure without the unit, for the Strong-style header (`3 590`).
    static func volumeFigure(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = AppLanguage.locale
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value.rounded())) ?? "\(Int(value.rounded()))"
    }

    /// Widest volume a session reaches (5 digits); the views reserve its width so the column holds.
    static let volumeFigureTemplate = volumeFigure(88_888)
}

/// One exercise block in the session overview / detail card.
/// How long the rest after a set lasts: the plan's when it sets one, else a default. The session
/// always rests between two sets (the athlete's call, 2026-12-04), never after its last.
enum GuidedRestPolicy {
    static let defaultSec = 90

    static func seconds(after done: GuidedStrengthSetTarget, next: GuidedStrengthSetTarget?) -> Int? {
        guard next != nil else { return nil }
        if let planned = done.restSec, planned > 0 { return planned }
        return defaultSec
    }
}

struct GuidedStrengthExerciseGroup: Identifiable, Equatable, Sendable {
    var id: String { name }
    let name: String
    let exerciseCatalogId: String?
    let notes: String?
    let indices: [Int]

    func volumeKg(in targets: [GuidedStrengthSetTarget]) -> Double {
        indices.reduce(0) { partial, index in
            guard targets.indices.contains(index), targets[index].isDone else { return partial }
            let set = targets[index]
            let kg = set.loggedWeightKg ?? 0
            return partial + kg * Double(max(set.loggedReps, 1))
        }
    }

    func doneCount(in targets: [GuidedStrengthSetTarget]) -> Int {
        indices.filter { targets[$0].isDone }.count
    }
}

/// A phone-guided STRENGTH / mobilité workout expanded from `strengthPrescription`.
struct GuidedStrengthSession: Equatable, Codable, Sendable {
    let title: String
    let plannedSessionId: String?
    var targets: [GuidedStrengthSetTarget]
    let startedAt: Date
    /// Set while the session is paused: its clock stands still.
    var pausedAt: Date? = nil
    /// The time spent paused before `pausedAt`, left out of the session's length.
    var pausedSeconds: TimeInterval = 0

    var isPaused: Bool { pausedAt != nil }

    /// How long the session has run at `date`, its pauses left out.
    func elapsed(at date: Date) -> TimeInterval {
        let end = pausedAt.map { min($0, date) } ?? date
        return max(end.timeIntervalSince(startedAt) - pausedSeconds, 0)
    }

    mutating func pause(at date: Date = .now) {
        guard pausedAt == nil else { return }
        pausedAt = date
    }

    mutating func resume(at date: Date = .now) {
        guard let pausedAt else { return }
        pausedSeconds += max(date.timeIntervalSince(pausedAt), 0)
        self.pausedAt = nil
    }

    /// Moves whole exercises, their sets with them, as a list's drag reorders its lines.
    mutating func moveExercises(fromOffsets source: IndexSet, toOffset destination: Int) {
        let names = exerciseGroups.map(\.name)
        var order = names.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        order.insert(contentsOf: source.sorted().map { names[$0] }, at: destination - source.filter { $0 < destination }.count)
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        // A stable sort keeps each exercise's sets in their own order.
        targets = targets.enumerated()
            .sorted { (rank[$0.element.exerciseName] ?? 0, $0.offset) < (rank[$1.element.exerciseName] ?? 0, $1.offset) }
            .map(\.element)
        settleTurns()
    }

    /// Expands each prescribed exercise into N set rows. Nil when there is nothing to follow.
    static func make(
        title: String,
        plannedSessionId: String?,
        prescription: JSONValue?,
        startedAt: Date = .now
    ) -> GuidedStrengthSession? {
        let exercises = StrengthExerciseDraft.exercises(in: prescription).filter(\.isNamed)
        guard !exercises.isEmpty else { return nil }

        var blocks: [(superset: String?, targets: [GuidedStrengthSetTarget])] = []
        for exercise in exercises {
            var targets: [GuidedStrengthSetTarget] = []
            let count = max(exercise.sets, 1)
            let restIsTimed = exercise.restMode == "time" || (exercise.restMode == nil && (exercise.restSec ?? 0) > 0)
            for number in 1...count {
                let exerciseName = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let catalogId = ExerciseMediaCatalog.resolveCatalogId(
                    catalogId: exercise.exerciseCatalogId,
                    name: exerciseName
                )
                targets.append(
                    GuidedStrengthSetTarget(
                        id: UUID(),
                        exerciseName: exerciseName,
                        exerciseCatalogId: catalogId,
                        setNumber: number,
                        setCount: count,
                        targetReps: exercise.reps,
                        targetWeightKg: exercise.weightKg,
                        targetDurationSec: exercise.durationSec,
                        restSec: exercise.restSec,
                        restIsTimed: restIsTimed && (exercise.restSec ?? 0) > 0,
                        notes: number == 1 ? exercise.notes : nil,
                        perSide: exercise.perSide,
                        superset: exercise.superset,
                        loggedReps: max(exercise.reps, exercise.durationSec == nil ? 1 : 0),
                        loggedWeightKg: exercise.weightKg,
                        loggedDurationSec: exercise.durationSec,
                        usesDuration: GuidedStrengthSetTarget.defaultUsesDuration(
                            reps: exercise.reps,
                            durationSec: exercise.durationSec
                        ),
                        isDone: false,
                        isSkipped: false
                    )
                )
            }
            blocks.append((exercise.superset, targets))
        }
        return GuidedStrengthSession(
            title: title,
            plannedSessionId: plannedSessionId,
            targets: inTurn(blocks),
            startedAt: startedAt
        )
    }

    /// Neighbours of one superset go round together: the first set of each, then the second. An
    /// exercise with more sets than its partner ends alone.
    private static func inTurn(_ blocks: [(superset: String?, targets: [GuidedStrengthSetTarget])]) -> [GuidedStrengthSetTarget] {
        var ordered: [GuidedStrengthSetTarget] = []
        var start = blocks.startIndex
        while start < blocks.endIndex {
            var end = start + 1
            while let superset = blocks[start].superset, end < blocks.endIndex, blocks[end].superset == superset { end += 1 }
            let partners = blocks[start..<end].map(\.targets)
            for round in 0..<(partners.map(\.count).max() ?? 0) {
                ordered += partners.compactMap { $0.indices.contains(round) ? $0[round] : nil }
            }
            start = end
        }
        return ordered
    }

    /// A session logged by hand, opened on the exercises already written — their sets done —
    /// or empty, for the athlete to add what they did.
    static func logging(title: String, exercises: [StrengthExerciseDraft], startedAt: Date = .now) -> GuidedStrengthSession {
        var session = GuidedStrengthSession(title: title, plannedSessionId: nil, targets: [], startedAt: startedAt)
        for exercise in exercises where exercise.isNamed {
            // Written by hand: its sets as they were, all done.
            session.targets += Self.block(
                name: exercise.name.trimmingCharacters(in: .whitespacesAndNewlines),
                catalogId: exercise.exerciseCatalogId, note: exercise.notes,
                sets: exercise.sets, reps: exercise.reps, weightKg: exercise.weightKg,
                durationSec: exercise.durationSec, isDone: true
            ).map { set in
                var set = set
                set.kind = exercise.kind
                return set
            }
        }
        // An exercise saved as several blocks (one per run of identical sets) reads as one, its
        // sets numbered through.
        var counts: [String: Int] = [:]
        for index in session.targets.indices {
            let name = session.targets[index].exerciseName
            counts[name, default: 0] += 1
            session.targets[index].setNumber = counts[name] ?? 1
        }
        for index in session.targets.indices {
            session.targets[index].setCount = counts[session.targets[index].exerciseName] ?? 1
        }
        return session
    }

    /// Adds an exercise at the end — outside the plan if need be: better noted than left out. Its
    /// sets open on what the athlete last did (`history`), else on three sets of ten. An exercise
    /// already in the session gets one more set instead of a second block.
    mutating func addExercise(name rawName: String, catalogId: String? = nil, note: String? = nil, history: V1StrengthExercise? = nil) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = targets.first(where: { StrengthExerciseKey.of($0.exerciseName) == StrengthExerciseKey.of(name) }) {
            addSet(toExercise: existing.exerciseName)
            return
        }
        insertExercise(ExercisePick(name: name, catalogId: catalogId, note: note, history: history), .end)
    }

    /// Puts an exercise's block at a place in the session: at the end, or just before or after
    /// another exercise's. One block per exercise, so one already in the session is left alone
    /// (false). Its sets open on what the athlete last did, else on three sets of ten.
    @discardableResult
    mutating func insertExercise(_ pick: ExercisePick, _ placement: GuidedStrengthPlacement) -> Bool {
        let name = pick.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !contains(exercise: name) else { return false }
        let last = pick.history?.last
        let block = Self.block(
            name: name, catalogId: pick.catalogId ?? pick.history?.catalogId, note: pick.note ?? pick.history?.note,
            sets: last?.sets ?? 3, reps: last?.reps ?? 10, weightKg: last?.weightKg,
            durationSec: last?.durationSec, isDone: false
        )
        targets.insert(contentsOf: block, at: index(for: placement))
        settleTurns()
        return true
    }

    /// Several at once, kept in the order given: each goes after the one before it.
    mutating func insertExercises(_ picks: [ExercisePick], _ placement: GuidedStrengthPlacement) {
        var next = placement
        for pick in picks where insertExercise(pick, next) {
            if case .before = placement { continue }
            next = .after(pick.name.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Swaps an exercise for another, its sets kept: the name, picture and note change, not the
    /// figures. Refused (false) when the new one is already in the session or the name is empty.
    @discardableResult
    mutating func replaceExercise(_ name: String, with pick: ExercisePick) -> Bool {
        let newName = pick.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty, !contains(exercise: newName) else { return false }
        let resolved = ExerciseMediaCatalog.resolveCatalogId(catalogId: pick.catalogId, name: newName)
        for index in targets.indices where targets[index].exerciseName == name {
            targets[index].exerciseName = newName
            targets[index].exerciseCatalogId = resolved
            if targets[index].setNumber == 1 { targets[index].notes = pick.note }
        }
        return true
    }

    /// Takes an exercise out of the session with all its sets, done or not. The caller asks first.
    mutating func removeExercise(_ name: String) {
        targets.removeAll { $0.exerciseName == name }
    }

    private func contains(exercise name: String) -> Bool {
        targets.contains { StrengthExerciseKey.of($0.exerciseName) == StrengthExerciseKey.of(name) }
    }

    /// Where a block lands: the end, or the first set of the exercise beside which it goes.
    private func index(for placement: GuidedStrengthPlacement) -> Int {
        switch placement {
        case .end:
            return targets.endIndex
        case let .before(name):
            return targets.firstIndex { $0.exerciseName == name } ?? targets.endIndex
        case let .after(name):
            return (targets.lastIndex { $0.exerciseName == name }.map { $0 + 1 }) ?? targets.endIndex
        }
    }

    private static func block(
        name: String, catalogId: String?, note: String?,
        sets: Int, reps: Int, weightKg: Double?, durationSec: Int?, isDone: Bool
    ) -> [GuidedStrengthSetTarget] {
        let count = max(sets, 1)
        let usesDuration = GuidedStrengthSetTarget.defaultUsesDuration(reps: reps <= 1 && (durationSec ?? 0) > 0 ? 0 : reps, durationSec: durationSec)
        let resolved = ExerciseMediaCatalog.resolveCatalogId(catalogId: catalogId, name: name)
        return (1...count).map { number in
            GuidedStrengthSetTarget(
                id: UUID(), exerciseName: name, exerciseCatalogId: resolved,
                setNumber: number, setCount: count,
                targetReps: usesDuration ? 0 : reps, targetWeightKg: weightKg, targetDurationSec: durationSec,
                restSec: nil, restIsTimed: false, notes: number == 1 ? note : nil,
                loggedReps: usesDuration ? 0 : max(reps, 1), loggedWeightKg: weightKg, loggedDurationSec: durationSec,
                usesDuration: usesDuration, isDone: isDone, isSkipped: false
            )
        }
    }

    /// Marks one set as a warm-up, a drop set, to failure, or back to work (SHARPIT ADR-163).
    mutating func setKind(_ kind: StrengthSetKind, id: UUID) {
        guard let index = targets.firstIndex(where: { $0.id == id }) else { return }
        targets[index].kind = kind
    }

    /// Opens each set not yet done on what the athlete last lifted or held, where the plan
    /// prescribes neither a load nor a time: the plan's own figures always win.
    mutating func applyHistory(_ exercises: [V1StrengthExercise]) {
        let byKey = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for index in targets.indices where !targets[index].isDone && !targets[index].isSkipped {
            guard let last = byKey[StrengthExerciseKey.of(targets[index].exerciseName)]?.last else { continue }
            if targets[index].usesDuration {
                if (targets[index].targetDurationSec ?? 0) <= 0, let seconds = last.durationSec, seconds > 0 {
                    targets[index].loggedDurationSec = seconds
                }
            } else if targets[index].targetWeightKg == nil, targets[index].loggedWeightKg == nil,
                      let kg = last.weightKg, kg > 0 {
                targets[index].loggedWeightKg = kg
            }
        }
    }

    var exerciseGroups: [GuidedStrengthExerciseGroup] {
        var order: [String] = []
        var indices: [String: [Int]] = [:]
        var notes: [String: String?] = [:]
        var catalogIds: [String: String?] = [:]
        for (index, target) in targets.enumerated() {
            if indices[target.exerciseName] == nil {
                order.append(target.exerciseName)
                indices[target.exerciseName] = []
                notes[target.exerciseName] = target.notes
                catalogIds[target.exerciseName] = target.exerciseCatalogId
            }
            indices[target.exerciseName]?.append(index)
        }
        return order.map { name in
            GuidedStrengthExerciseGroup(
                name: name,
                exerciseCatalogId: catalogIds[name] ?? nil,
                notes: notes[name] ?? nil,
                indices: indices[name] ?? []
            )
        }
    }

    /// The exercises done in turn with this one, itself included, in the session's order; itself
    /// alone when it is in no superset, or its partner has left it: taken out, or moved away.
    func partners(of name: String) -> [String] {
        let names = exerciseGroups.map(\.name)
        func superset(_ name: String) -> String? { targets.first { $0.exerciseName == name }?.superset }
        guard let letter = superset(name), let index = names.firstIndex(of: name) else { return [name] }
        let before = names[..<index].reversed().prefix { superset($0) == letter }.reversed()
        let after = names[(index + 1)...].prefix { superset($0) == letter }
        return before + [name] + after
    }

    /// Puts the sets back in the order they are done, once exercises were moved or added.
    private mutating func settleTurns() {
        var settled: [GuidedStrengthSetTarget] = []
        var placed: Set<String> = []
        for name in exerciseGroups.map(\.name) where !placed.contains(name) {
            placed.formUnion(partners(of: name))
            settled += setsInTurn(with: name)
        }
        targets = settled
    }

    /// The sets of an exercise and its partners, round by round.
    func setsInTurn(with name: String) -> [GuidedStrengthSetTarget] {
        let order = partners(of: name)
        return targets.filter { order.contains($0.exerciseName) }.sorted {
            ($0.setNumber, order.firstIndex(of: $0.exerciseName) ?? 0) < ($1.setNumber, order.firstIndex(of: $1.exerciseName) ?? 0)
        }
    }

    var currentIndex: Int {
        targets.firstIndex { !$0.isDone && !$0.isSkipped } ?? targets.count
    }

    var current: GuidedStrengthSetTarget? {
        let index = currentIndex
        guard targets.indices.contains(index) else { return nil }
        return targets[index]
    }

    var isFinished: Bool { current == nil }

    var completedCount: Int { targets.filter(\.isDone).count }

    /// Completes a specific set (Strong-style tap on a row) and carries values forward.
    mutating func completeSet(id: UUID) {
        guard let index = targets.firstIndex(where: { $0.id == id }) else { return }
        targets[index].isDone = true
        targets[index].isSkipped = false
        carryForward(from: index)
        renumber(exercise: targets[index].exerciseName)
    }

    /// The set an exercise's page asks for next: its first one neither done nor skipped, when it
    /// is counted in reps (a hold has its own page).
    func nextSet(ofExercise name: String) -> GuidedStrengthSetTarget? {
        targets.first { $0.exerciseName == name && !$0.isDone && !$0.isSkipped }.flatMap { $0.isHold ? nil : $0 }
    }

    /// An exercise's set in hand: its first one neither done nor skipped, a hold included.
    func setInHand(ofExercise name: String) -> GuidedStrengthSetTarget? {
        targets.first { $0.exerciseName == name && !$0.isDone && !$0.isSkipped }
    }

    /// What the done sets weigh together, in kilograms.
    var doneVolumeKg: Double {
        exerciseGroups.reduce(0) { $0 + $1.volumeKg(in: targets) }
    }

    /// One repetition more or fewer, never below zero.
    mutating func stepReps(id: UUID, by delta: Int) {
        guard let index = targets.firstIndex(where: { $0.id == id }) else { return }
        targets[index].loggedReps = min(max(targets[index].loggedReps + delta, 0), 500)
    }

    /// The load moved by a plate's step; stepped down to nothing it is unset, not « 0 kg ».
    mutating func stepWeight(id: UUID, by deltaKg: Double) {
        guard let index = targets.firstIndex(where: { $0.id == id }) else { return }
        let next = (targets[index].loggedWeightKg ?? 0) + deltaKg
        targets[index].loggedWeightKg = next > 0 ? next : nil
    }

    mutating func uncompleteSet(id: UUID) {
        guard let index = targets.firstIndex(where: { $0.id == id }) else { return }
        targets[index].isDone = false
        targets[index].isSkipped = false
    }

    mutating func completeCurrent() {
        let index = currentIndex
        guard targets.indices.contains(index) else { return }
        completeSet(id: targets[index].id)
    }

    mutating func skipCurrent() {
        let index = currentIndex
        guard targets.indices.contains(index) else { return }
        targets[index].isSkipped = true
        targets[index].isDone = false
    }

    /// Appends an open set cloned from the last row of that exercise (Strong « + Add a set »).
    mutating func addSet(toExercise name: String) {
        guard let lastIndex = targets.lastIndex(where: { $0.exerciseName == name }) else { return }
        let last = targets[lastIndex]
        let inserted = GuidedStrengthSetTarget(
            id: UUID(),
            exerciseName: name,
            exerciseCatalogId: last.exerciseCatalogId,
            setNumber: last.setNumber + 1,
            setCount: last.setCount + 1,
            targetReps: last.targetReps,
            targetWeightKg: last.targetWeightKg,
            targetDurationSec: last.targetDurationSec,
            restSec: last.restSec,
            restIsTimed: last.restIsTimed,
            notes: nil,
            perSide: last.perSide,
            superset: last.superset,
            loggedReps: last.loggedReps,
            loggedWeightKg: last.loggedWeightKg,
            loggedDurationSec: last.loggedDurationSec,
            usesDuration: last.usesDuration,
            isDone: false,
            isSkipped: false
        )
        targets.insert(inserted, at: lastIndex + 1)
        renumber(exercise: name)
    }

    /// Flip a set between load (reps × kg) and timed hold.
    mutating func setUsesDuration(id: UUID, _ on: Bool) {
        guard let index = targets.firstIndex(where: { $0.id == id }) else { return }
        targets[index].usesDuration = on
        if on {
            if (targets[index].loggedDurationSec ?? 0) <= 0 {
                targets[index].loggedDurationSec = targets[index].targetDurationSec ?? 60
            }
            targets[index].loggedReps = 0
        } else if targets[index].loggedReps <= 0 {
            targets[index].loggedReps = max(targets[index].targetReps, 1)
        }
    }

    /// Keeps at least one set per exercise so the card never goes empty mid-follow.
    func canRemoveSet(id: UUID) -> Bool {
        guard let name = targets.first(where: { $0.id == id })?.exerciseName else { return false }
        return targets.filter { $0.exerciseName == name }.count > 1
    }

    mutating func removeSet(id: UUID) {
        guard canRemoveSet(id: id),
              let index = targets.firstIndex(where: { $0.id == id }) else { return }
        let name = targets[index].exerciseName
        targets.remove(at: index)
        renumber(exercise: name)
    }

    /// Strong's previous-set button: the next undone set of the same exercise inherits the last log.
    private mutating func carryForward(from index: Int) {
        let source = targets[index]
        guard let next = targets[(index + 1)...].firstIndex(where: {
            $0.exerciseName == source.exerciseName && !$0.isDone && !$0.isSkipped
        }) else { return }
        targets[next].loggedReps = source.loggedReps
        targets[next].loggedWeightKg = source.loggedWeightKg
        targets[next].loggedDurationSec = source.loggedDurationSec
        targets[next].usesDuration = source.usesDuration
    }

    private mutating func renumber(exercise name: String) {
        let indices = targets.indices.filter { targets[$0].exerciseName == name }
        let count = indices.count
        for (offset, index) in indices.enumerated() {
            targets[index].setNumber = offset + 1
            targets[index].setCount = count
        }
    }

    /// Aggregated exercises for `ActivityDraft` — one row per named movement with completed sets.
    func activityExercises() -> [StrengthExerciseDraft] {
        var order: [String] = []
        var groups: [String: [GuidedStrengthSetTarget]] = [:]
        for target in targets where target.isDone {
            if groups[target.exerciseName] == nil {
                order.append(target.exerciseName)
                groups[target.exerciseName] = []
            }
            groups[target.exerciseName]?.append(target)
        }
        // One block per run of identical sets, in the order done: 1 × 10 at 40 kg then 2 × 8 at
        // 60 kg are two blocks, not three sets at the last load (SHARPIT ADR-162).
        return order.flatMap { name -> [StrengthExerciseDraft] in
            let done = groups[name] ?? []
            var runs: [[GuidedStrengthSetTarget]] = []
            for set in done {
                if let previous = runs.last?.last, Self.sameBlock(previous, set) {
                    runs[runs.count - 1].append(set)
                } else {
                    runs.append([set])
                }
            }
            let note = targets.first { $0.exerciseName == name }?.notes
            return runs.enumerated().map { index, run in
                let set = run[0]
                var block = StrengthExerciseDraft(
                    name: name,
                    sets: run.count,
                    reps: set.usesDuration ? 0 : set.loggedReps,
                    weightKg: set.usesDuration ? nil : set.loggedWeightKg,
                    durationSec: set.usesDuration ? set.loggedDurationSec : nil,
                    notes: index == 0 ? note : nil
                )
                block.kind = set.kind
                return block
            }
        }
    }

    private static func sameBlock(_ a: GuidedStrengthSetTarget, _ b: GuidedStrengthSetTarget) -> Bool {
        a.kind == b.kind
            && a.usesDuration == b.usesDuration
            && (a.usesDuration
                ? a.loggedDurationSec == b.loggedDurationSec
                : a.loggedReps == b.loggedReps && a.loggedWeightKg == b.loggedWeightKg)
    }

    func activityDraft(
        finishedAt: Date = .now,
        rpe: Int? = nil,
        feeling: SessionFeeling? = nil,
        efforts: [String: StrengthSetEffort] = [:]
    ) -> ActivityDraft {
        let elapsed = max(Int(self.elapsed(at: finishedAt) / 60), 1)
        var draft = ActivityDraft(date: startedAt)
        draft.sport = .strength
        draft.title = title
        draft.durationMin = elapsed
        draft.exercises = activityExercises().map { exercise in
            var rated = exercise
            rated.rpe = efforts[exercise.name]?.rpe
            return rated
        }
        draft.rpe = rpe
        draft.feeling = feeling
        return draft
    }
}

/// Where an exercise's block goes in a session: at the end, or beside another exercise's.
enum GuidedStrengthPlacement: Equatable, Sendable {
    case end
    case before(String)
    case after(String)
}

nonisolated enum GuidedStrengthReadout {
    /// Where an exercise stands in the session: « En cours » once a set is done, « Terminé » when
    /// all are; nothing before the first.
    static func standing(done: Int, total: Int) -> (label: String, status: CliniqueStatus)? {
        guard total > 0, done > 0 else { return nil }
        return done >= total
            ? (String(localized: "Terminé"), .good)
            : (String(localized: "En cours"), .watch)
    }

    /// Under an exercise's name on its card: « 3 séries », then « 1 sur 3 séries » once one is
    /// done, « 3 séries faites » at the end.
    static func setsLine(done: Int, total: Int) -> String {
        let noun = total == 1 ? String(localized: "série") : String(localized: "séries")
        if total > 0, done >= total {
            return total == 1 ? String(localized: "1 série faite") : String(localized: "\(total) séries faites")
        }
        if done > 0 { return String(localized: "\(done) sur \(total) \(noun)") }
        return "\(total) \(noun)"
    }

    /// The shown exercise's title: « Série 2 » then « sur 4 » while it has a set to do,
    /// « 4 séries faites » alone once it has none.
    static func setInHand(number: Int?, done: Int, total: Int) -> (lead: String, trail: String?) {
        // All done, the title keeps its shape — « Série 4 sur 4 » — only the figure moves (the athlete's call, 2026-12-05).
        if total > 0, done >= total { return (String(localized: "Série \(total)"), String(localized: "sur \(total)")) }
        guard let number else { return (setsLine(done: done, total: total), nil) }
        return (String(localized: "Série \(number)"), String(localized: "sur \(total)"))
    }

    /// What an effort level means for a strength session, under the scale: told by the
    /// repetitions left at the end of the sets, as a lifter reads it. Nil before a level is chosen.
    static func effortMeaning(_ rpe: Int?) -> String? {
        guard let rpe else { return nil }
        return switch rpe {
        case 1: String(localized: "Une séance d’entretien, sans effort ressenti.")
        case 2, 3: String(localized: "De la marge sur chaque série.")
        case 4, 5: String(localized: "Les séries passent, la fin se sent.")
        case 6: String(localized: "Les dernières répétitions demandent un effort.")
        case 7, 8: String(localized: "Deux ou trois répétitions en réserve à la fin des séries.")
        case 9: String(localized: "Une répétition en réserve, pas plus.")
        case 10: String(localized: "Plus aucune répétition possible.")
        default: nil
        }
    }

    /// What the overview's button says: nothing to end before a first set, the session to end
    /// when it is run live, the exercises to hand back when it is logged by hand.
    /// What abandoning loses: the sets done, said in figures; nothing when none is done yet.
    static func abandonMessage(done: Int) -> String {
        switch done {
        case 0: String(localized: "Rien ne sera enregistré.")
        case 1: String(localized: "La série faite ne sera pas enregistrée.")
        default: String(localized: "Les \(done) séries faites ne seront pas enregistrées.")
        }
    }

    static func finishTitle(done: Int, isLogging: Bool) -> String {
        if done == 0 { return String(localized: "Aucune série encore") }
        return isLogging ? String(localized: "Valider les exercices") : String(localized: "Terminer la séance")
    }
}

extension PlannedSessionFormat {
    /// `45 s` / `1 min 30 s` for hold timers.
    static func durationSeconds(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        let minutes = seconds / 60
        let rem = seconds % 60
        if rem == 0 { return "\(minutes) min" }
        return String(localized: "\(minutes) min \(rem) s")
    }

    /// `1:00` countdown for the rest ring.
    static func restClock(_ seconds: Int) -> String {
        String(format: "%d:%02d", max(seconds, 0) / 60, max(seconds, 0) % 60)
    }

    /// `12:34` / `1:02:03` elapsed session clock.
    static func elapsedClock(_ seconds: Int) -> String {
        let total = max(seconds, 0)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

/// A saved session read back on its recap: its length, what was done, and each exercise's sets
/// folded as the history writes them (« 3 × 8 · 20 kg »). Only the sets ticked count.
struct GuidedStrengthRecap {
    struct Exercise: Identifiable {
        let name: String
        let catalogId: String?
        let lines: [String]
        var id: String { name }
    }

    /// « 42 min », « 1 h 05 »
    let duration: String
    /// « 28 nov. · 11:36 »
    let when: String
    let sets: Int
    let reps: Int
    let volumeKg: Double
    let exercises: [Exercise]

    init(session: GuidedStrengthSession, endedAt: Date) {
        let done = session.targets.filter(\.isDone)
        duration = Self.length(Int(session.elapsed(at: endedAt)))
        when = "\(session.startedAt.formatted(.dateTime.day().month(.abbreviated))) · \(session.startedAt.formatted(date: .omitted, time: .shortened))"
        sets = done.count
        reps = done.filter { !$0.isHold }.reduce(0) { $0 + $1.loggedReps }
        volumeKg = done.filter { !$0.isHold }.reduce(0) { $0 + Double($1.loggedReps) * ($1.loggedWeightKg ?? 0) }
        exercises = session.exerciseGroups.compactMap { group in
            let sets = group.indices.map { session.targets[$0] }.filter(\.isDone)
            guard !sets.isEmpty else { return nil }
            return Exercise(name: group.name, catalogId: group.exerciseCatalogId, lines: Self.lines(sets))
        }
    }

    /// Consecutive sets alike folded into one block: 8, 8, 8 at 20 kg then 6 at 22,5 kg reads
    /// « 3 × 8 · 20 kg » over « 1 × 6 · 22,5 kg ».
    static func lines(_ sets: [GuidedStrengthSetTarget]) -> [String] {
        var blocks: [(count: Int, reps: Int, kg: Double?, seconds: Int?)] = []
        for set in sets {
            let reps = set.isHold ? 1 : set.loggedReps
            let kg = set.isHold ? nil : set.loggedWeightKg
            let seconds = set.isHold ? set.loggedDurationSec : nil
            if let last = blocks.last, last.reps == reps, last.kg == kg, last.seconds == seconds {
                blocks[blocks.count - 1].count += 1
            } else {
                blocks.append((1, reps, kg, seconds))
            }
        }
        return blocks.map {
            StrengthHistoryReadout.block(sets: $0.count, reps: $0.reps, weightKg: $0.kg, durationSec: $0.seconds)
        }
    }

    static func length(_ seconds: Int) -> String {
        let minutes = max(seconds, 0) / 60
        if minutes < 60 { return String(localized: "\(max(minutes, 1)) min") }
        return String(format: "%d h %02d", minutes / 60, minutes % 60)
    }
}

