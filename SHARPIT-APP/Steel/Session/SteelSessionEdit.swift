import Foundation
import Observation

/// A session to come under the athlete's hand: what is shown, what it was, and what a change makes of
/// it. Nothing is sent before « Garder ».
@Observable
final class SteelSessionEdit {
    private(set) var item: V1PlannedSessionItem
    private(set) var original: PlannedSessionDraft
    var draft: PlannedSessionDraft { didSet { readLegs() } }
    private(set) var legs: [SteelLeg] = []
    /// The session as the server last wrote it: its advice, its reasons and what goes around it stay on
    /// screen while a change is on its way there and back.
    private(set) var told: V1PlannedSessionItem
    /// What a change just kept should cost, until the server says it.
    private var keptLoad: Double?

    init(item: V1PlannedSessionItem) {
        self.item = item
        told = item
        let draft = PlannedSessionDraft(session: item)
        original = draft
        self.draft = draft
        readLegs()
    }

    /// The plan read again: shown, unless the athlete is in the middle of a change.
    func take(_ fresh: V1PlannedSessionItem, now: Date = .now, calendar: Calendar = .current) {
        guard fresh != item, !isChanged else { return }
        // Moved past the weeks the tabs read, the session is handed back as it was when its page opened.
        let read = calendar.dateInterval(of: .weekOfYear, for: now).flatMap { calendar.date(byAdding: .day, value: 14, to: $0.start) } ?? now
        guard item.date < read || calendar.isDate(fresh.date, inSameDayAs: item.date) else { return }
        item = fresh
        if Self.isTold(fresh) { (told, keptLoad) = (fresh, nil) }
        original = PlannedSessionDraft(session: fresh)
        draft = original
    }

    /// What was kept becomes what the next change starts from.
    func keep(_ edited: V1PlannedSessionItem) {
        keptLoad = load
        // Steps told for one sport say nothing of another.
        if edited.activityType != item.activityType { told = edited }
        item = edited
        original = draft
        readLegs()
    }

    /// Only the server says what each step is; the app's own copy of a change does not.
    private static func isTold(_ item: V1PlannedSessionItem) -> Bool {
        item.breakdown?.steps.allSatisfy { $0.kind == nil } != true || item.endurancePrescription == nil
    }

    var isChanged: Bool { draft != original }
    func undo() { draft = original }

    private func readLegs() { legs = SteelLegReading.legs(of: item, steps: draft.steps, told: told.breakdown?.steps) }

    // MARK: - Read

    var sport: V1ActivityType { item.activityType }
    var name: String { SteelSessionReading.titled(item.title, sport: sport).name }
    var hour: Double? { draft.startTime.map { SteelSessionReading.clock(PlannedSessionClock.string($0)) ?? 0 } }
    var minutes: Int? { draft.durationMin }
    /// Still when the server last read it: a forecast speaks of that day and that hour alone.
    var keepsItsHour: Bool { Calendar.current.isDate(draft.day, inSameDayAs: told.date) && hour == SteelSessionReading.clock(told.startTime) }
    var shape: [SteelSession.Stretch]? { SteelLegReading.shape(of: legs) }

    /// What the session costs. While it is being changed, the server's figure follows the effort drawn.
    var load: Double? {
        guard let load = keptLoad ?? item.load, load > 0 else { return nil }
        guard isChanged else { return load }
        let before = Self.cost(SteelLegReading.legs(of: item, steps: original.steps))
        if let before, before > 0, let now = Self.cost(legs), draft.steps != original.steps { return load * now / before }
        guard let was = original.durationMin, was > 0, let minutes else { return load }
        return load * Double(minutes) / Double(was)
    }

    private static func cost(_ legs: [SteelLeg]) -> Double? {
        guard legs.allSatisfy({ $0.seconds > 0 }) else { return nil }
        return legs.flatMap(\.stretches).reduce(0) { $0 + $1.seconds * $1.effort * $1.effort }
    }

    /// The stretch the session is about: the hardest, the longest of those.
    var mainLeg: SteelLeg? {
        legs.max { (Self.peak($0), $0.seconds) < (Self.peak($1), $1.seconds) }
    }

    private static func peak(_ leg: SteelLeg) -> Double { leg.shape.map(\.effort).max() ?? 0 }

    // MARK: - Change

    /// One notch more or less of a leg: a time more for a set, else its own length.
    func nudge(_ leg: SteelLeg, by direction: Int) {
        guard let block = leg.block, var steps = draft.steps,
              let index = steps.blocks.firstIndex(where: { $0.id == block }) else { return }
        switch steps.blocks[index] {
        case .repeated(_, let count, _):
            steps.setIterations(count + direction, ofBlock: block)
        case .step(var step):
            if case .time(let seconds) = step.length, seconds >= 180 {
                // Whole minutes: a quarter of one is not a choice anyone makes on a warm-up.
                let next = (Double(seconds) / 60).rounded() + Double(direction)
                step.length = .time(seconds: Int(max(1, next)) * 60)
            } else {
                step.length = EnduranceStepFormat.stepped(step.length, by: direction)
            }
            steps.update(step)
        }
        change(steps)
    }

    func change(_ steps: EnduranceStepsDraft) {
        var next = draft
        next.steps = steps
        next.durationMin = Self.minutes(of: steps, from: original, item: item)
        draft = next
    }

    /// The session's length follows its steps: what they gained or lost is added to what was asked.
    private static func minutes(of steps: EnduranceStepsDraft, from original: PlannedSessionDraft, item: V1PlannedSessionItem) -> Int? {
        func seconds(_ steps: EnduranceStepsDraft?) -> Double {
            SteelLegReading.legs(of: item, steps: steps).reduce(0) { $0 + $1.seconds }
        }
        guard let was = original.durationMin else { return nil }
        let before = seconds(original.steps)
        guard before > 0 else { return steps.isEmpty ? was : Int((seconds(steps) / 60).rounded()) }
        return max(1, was + Int(((seconds(steps) - before) / 60).rounded()))
    }

    /// A shorter version, a quarter less on a round figure, taken out of the main stretch; nil when the
    /// session is already short.
    func shorter() -> (draft: PlannedSessionDraft, minutes: Int, effect: String?)? {
        guard let was = original.durationMin, was >= 25 else { return nil }
        let target = Int(Double(was) * 0.75) / 5 * 5
        var short = original
        guard var steps = original.steps, !steps.isEmpty,
              let main = SteelLegReading.legs(of: item, steps: original.steps).max(by: { $0.seconds < $1.seconds }),
              let block = main.block, let index = steps.blocks.firstIndex(where: { $0.id == block })
        else {
            short.durationMin = target
            return (short, target, nil)
        }
        let cut = Double(was - target) * 60
        switch steps.blocks[index] {
        case .step(var step):
            guard case .time(let seconds) = step.length, Double(seconds) - cut >= 300 else { return nil }
            step.length = .time(seconds: seconds - Int(cut))
            steps.update(step)
        case .repeated(_, let count, _):
            let kept = Int((Double(count) * (1 - cut / main.seconds)).rounded())
            guard kept >= 1, kept < count else { return nil }
            steps.setIterations(kept, ofBlock: block)
        }
        short.steps = steps
        guard let minutes = Self.minutes(of: steps, from: original, item: item),
              let now = SteelLegReading.legs(of: item, steps: steps).first(where: { $0.block == block }) else { return nil }
        short.durationMin = minutes
        return (short, minutes, String(localized: "\(main.name) : \(now.dose) au lieu de \(main.dose)"))
    }

    func move(to day: Date, calendar: Calendar = .current) {
        draft.day = calendar.startOfDay(for: day)
    }

    /// A quarter of an hour at a time, from six in the evening for a session that had no hour.
    func shift(by quarters: Int, calendar: Calendar = .current) {
        let next = min(22, max(5, (hour ?? 18) + (hour == nil ? 0 : Double(quarters) * 0.25)))
        let minutes = Int((next * 60).rounded())
        draft.startTime = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: draft.day)
    }
}
