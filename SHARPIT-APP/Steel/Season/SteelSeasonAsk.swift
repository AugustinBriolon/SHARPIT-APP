import SwiftUI

/// What the goals wait for, one question at a time: a race run with no session yet, then two races
/// fighting for one taper. What the week cannot hold stands at its race, on the season's line.
struct SteelSeasonAsk: View {
    let goals: GoalStore
    /// Where levels are changed, two races now too close come before a result awaited.
    var asksConflictFirst = false
    let openGoal: (String) -> Void

    var body: some View {
        let conflict = goals.seasonConflicts.first
        if let race = goals.racesAwaitingResult.first, conflict == nil || !asksConflictFirst {
            SteelWordFlow {
                SteelSentence(String(localized: "\(race.title) est passée,"), size: 19)
                GlassWord(String(localized: "ton résultat ?"), size: 19) { openGoal(race.id) }
            }
            .padding(.top, SharpitSpacing.md)
        } else if let conflict {
            SteelAsk(lead: String(localized: "Deux grands objectifs trop proches,"), word: String(localized: "lequel compte ?"), choices: [conflict.kept, conflict.demoted].map { goal in
                let other = goal.id == conflict.kept.id ? conflict.demoted : conflict.kept
                return SteelChoice(title: goal.title, effect: String(localized: "\(other.title) devient une course étape")) {
                    withAnimation(.smooth) { goals.setPriority(.b, of: other) }
                }
            }, size: 19)
            .padding(.top, SharpitSpacing.md)
        }
    }
}
