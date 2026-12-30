import SwiftUI

/// What the server says of the plan today: sessions a trip does not leave room for, and the week it wrote
/// ahead. One question at a time, the trip first, on Jour once the morning is said and on Semaine.
struct SteelPlanNews: View {
    let fold: TodayFold?
    let open: SteelOpener

    static func isEmpty(_ fold: TodayFold?) -> Bool { fold?.travelConflict == nil && fold?.planHorizon == nil }

    var body: some View {
        Group {
            if let conflict = fold?.travelConflict {
                line(TravelConflictReadout.title(conflict) + ",", String(localized: "l’ajuster ?"), note: TravelConflictReadout.subtitle(conflict)) {
                    open(.adapter(PlanTripAdaptation.focus(for: conflict)))
                }
            } else if let horizon = fold?.planHorizon {
                line(String(localized: "Ta semaine est prête :"), PlanHorizonReadout.title(horizon), note: PlanHorizonReadout.subtitle(horizon)) { open(.generator) }
            }
        }
    }

    private func line(_ lead: String, _ word: String, note: String, act: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SteelWordFlow {
                SteelSentence(lead, size: 19)
                GlassWord(word, size: 16, action: act)
            }
            Text(note).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
        }
    }
}
