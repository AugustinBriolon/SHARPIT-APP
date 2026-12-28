import SwiftUI

nonisolated enum SessionRoutinesReadout {
    /// Whether a session has anything to show in its routines drawer.
    static func hasMoves(_ routines: V1SessionRoutines?) -> Bool {
        guard let routines else { return false }
        return !routines.warmup.moves.isEmpty || !routines.cooldown.moves.isEmpty
    }
}
