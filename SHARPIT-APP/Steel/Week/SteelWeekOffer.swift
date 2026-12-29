import Foundation
import Observation

/// What the plan engine offers when the athlete is tired or short of time, drawn in the week itself:
/// each change is refused or accepted on its own row before anything is written.
@Observable
final class SteelWeekOffer {
    enum Reason: Sendable {
        case tired, short

        /// What the engine is told, in the athlete's voice.
        var focus: String {
            switch self {
            case .tired: String(localized: "Je suis fatigué cette semaine : allège les séances qui restent.")
            case .short: String(localized: "Je manque de temps cette semaine : raccourcis les séances qui restent.")
            }
        }

        var said: String {
            switch self {
            case .tired: String(localized: "Fatigué,")
            case .short: String(localized: "Pressé,")
            }
        }
    }

    struct Change: Equatable {
        var name: String?
        /// Nil when the session goes.
        var minutes: Int?
        var reason: String
        var isKept: Bool
    }

    let adjustment: PlanAdjustmentStore
    private(set) var reason: Reason?
    /// The engine has a question first, which the shipped sheet asks.
    @ObservationIgnored var onQuestion: () -> Void = {}
    @ObservationIgnored var onApplied: () -> Void = {}
    @ObservationIgnored private var minutesBefore: [String: Int] = [:]

    init(adjustment: PlanAdjustmentStore) {
        self.adjustment = adjustment
    }

    /// The minutes each session lasts today, to say what the offer spares.
    func know(_ sessions: [SteelSession]) {
        minutesBefore = Dictionary(sessions.compactMap { session in
            session.plannedId.flatMap { id in session.minutes.map { (id, $0) } }
        }, uniquingKeysWith: { first, _ in first })
    }

    func ask(_ reason: Reason) {
        adjustment.reset()
        adjustment.focus = reason.focus
        self.reason = reason
        Task {
            await adjustment.start()
            if case .asking = adjustment.phase {
                self.reason = nil
                onQuestion()
            }
        }
    }

    /// The same thing asked again, after a failure or once Pro is taken.
    func askAgain() {
        if let reason { ask(reason) }
    }

    /// The coach reads the week.
    var isReading: Bool { reason != nil && adjustment.isAnalyzing }

    /// It could not answer: the week's own question is one touch away, never lost under the refusal.
    var isStuck: Bool {
        guard reason != nil else { return false }
        if case .failed = adjustment.phase { return true }
        return adjustment.needsPro
    }

    /// Something waits for a yes: the bar makes room for it.
    var isWaiting: Bool {
        guard reason != nil else { return false }
        return switch adjustment.phase {
        case .ready, .applying: true
        default: false
        }
    }

    var isApplying: Bool { if case .applying = adjustment.phase { true } else { false } }
    var keptCount: Int { ready?.selected.count ?? 0 }

    var lead: String? {
        guard let reason else { return nil }
        if adjustment.needsPro { return String(localized: "Ton plan s’adapte avec") }
        return switch adjustment.phase {
        case .analyzing: String(localized: "Je regarde ta semaine")
        case .failed: String(localized: "Je n’y arrive pas,")
        case .ready, .applying: reason.said
        case .idle, .asking: nil
        }
    }

    var ask: SteelWeekSentence.Ask? { isStuck ? adjustment.needsPro ? .pro : .again : nil }

    var word: String? {
        if let ask { return ask == .pro ? "SharpIt Pro." : String(localized: "réessayer ?") }
        guard let ready else { return nil }
        if ready.result.changes.isEmpty { return String(localized: "rien à changer.") }
        let spared = Self.spared(in: ready.result.changes, kept: ready.selected, before: minutesBefore)
        if ready.selected.isEmpty { return String(localized: "rien ne change.") }
        return spared > 0
            ? String(localized: "\(SteelWords.duration(spared)) de moins.")
            : String(localized: "\(ready.selected.count) changements.")
    }

    func change(for sessionId: String) -> Change? {
        guard reason != nil, let ready, let index = ready.result.changes.firstIndex(where: { $0.sessionId == sessionId }) else { return nil }
        let change = ready.result.changes[index]
        return Change(
            name: change.title, minutes: change.action == .remove ? nil : change.durationMin.map { Int($0.rounded()) } ?? minutesBefore[sessionId],
            reason: change.reason,
            isKept: ready.selected.contains(index)
        )
    }

    func toggle(_ sessionId: String) {
        guard let index = ready?.result.changes.firstIndex(where: { $0.sessionId == sessionId }) else { return }
        adjustment.toggle(index)
    }

    func toggle(at index: Int) { adjustment.toggle(index) }

    /// What the offer changes beyond the rows on screen — a session added, or one of next week's —
    /// so that nothing is ever applied unseen.
    func others(than shown: Set<String>) -> [(index: Int, change: V1AdaptChange, isKept: Bool)] {
        guard reason != nil, let ready else { return [] }
        return ready.result.changes.enumerated()
            .filter { _, change in change.sessionId.map { !shown.contains($0) } ?? true }
            .map { ($0.offset, $0.element, ready.selected.contains($0.offset)) }
    }

    func cancel() {
        guard reason != nil else { return }
        reason = nil
        adjustment.reset()
    }

    func apply() async {
        guard keptCount > 0 else { return cancel() }
        if await adjustment.apply() != nil {
            reason = nil
            onApplied()
        } else if let failure = adjustment.applyError {
            SharpitWriteFailures.shared.report(failure)
        }
    }

    private var ready: (result: V1AdaptPlanResult, selected: Set<Int>)? {
        switch adjustment.phase {
        case .ready(let result, let selected), .applying(let result, let selected): (result, selected)
        default: nil
        }
    }

    /// Minutes the kept changes take off the week.
    static func spared(in changes: [V1AdaptChange], kept: Set<Int>, before: [String: Int]) -> Int {
        kept.reduce(0) { total, index in
            guard changes.indices.contains(index), let id = changes[index].sessionId, let was = before[id] else { return total }
            let now = changes[index].action == .remove ? 0 : changes[index].durationMin.map { Int($0.rounded()) } ?? was
            return total + was - now
        }
    }
}
