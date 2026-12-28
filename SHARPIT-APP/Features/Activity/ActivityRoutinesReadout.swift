import SwiftUI

nonisolated enum ActivityRoutinesReadout {
    /// The routines of the plan session an activity is linked to; nil when none was written.
    static func routines(of sessionId: String, in sessions: [V1PlannedSessionItem]) -> V1SessionRoutines? {
        sessions.first { $0.id == sessionId }?.breakdown?.routines
    }

    /// « Fait · Sauté »: what was said of each routine that has moves, the warm-up first;
    /// « À dire » while nothing was said of any.
    static func line(_ routines: V1SessionRoutines, said: [V1RoutinePart: V1RoutineStatus]) -> String {
        let parts: [(V1RoutinePart, V1SessionRoutine)] = [(.warmup, routines.warmup), (.cooldown, routines.cooldown)]
        let answers = parts.filter { !$0.1.moves.isEmpty }.map { said[$0.0]?.label }
        guard answers.contains(where: { $0 != nil }) else { return String(localized: "À dire") }
        return answers.map { $0 ?? "—" }.joined(separator: " · ")
    }
}
