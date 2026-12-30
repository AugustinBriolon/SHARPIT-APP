import SwiftUI

/// A place to spare, touched on the body, and what the body asks to know besides.
struct SteelFirstBody: View {
    let store: OnboardingStore
    /// The place the sentence speaks of: the last one touched.
    @State private var speaking: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelQuestion(title: String(localized: "Un endroit à ménager ?"))
            SteelBodyFigure(marks: marks, touched: touch, offered: OnboardingInjuryDraft.bodyParts).frame(height: 330)
            if let injury { sentence(injury).padding(.top, SharpitSpacing.xs) } else { Text("Touche là où ça fait mal").font(SteelType.label).foregroundStyle(SharpitColor.slate).frame(maxWidth: .infinity) }
            others.padding(.top, SharpitSpacing.md)
            SteelHealthGrounds(grounds: store.healthGrounds, sex: store.identity.sex, save: store.saveHealthGround, remove: store.removeHealthGround).padding(.top, SharpitSpacing.md)
        }
    }

    private var injury: OnboardingInjuryDraft? { store.injuries.first { $0.bodyPart == speaking } ?? store.injuries.last }

    private var marks: [SteelBodyMark] {
        store.injuries.flatMap { SteelBodySpot.marks(part: $0.bodyPart, side: $0.side?.rawValue ?? "NA", level: SteelBodyMark.level(ofPain: $0.asksForState ? $0.pain ?? 4 : 2)) }
    }

    private func touch(_ spot: SteelBodySpot) {
        let side = OnboardingInjuryDraft.Side(rawValue: spot.side)
        var next = store.injuries.first { $0.bodyPart == spot.part } ?? OnboardingInjuryDraft(bodyPart: spot.part)
        next.side = OnboardingInjuryDraft.sideAfterTouch(declared: next.side, touched: side)
        if next.kind == nil { (next.kind, next.pain) = (.pain, 4) }
        keep(next)
        withAnimation(.snappy) { speaking = spot.part }
    }

    private func keep(_ injury: OnboardingInjuryDraft) { withAnimation(.snappy) { store.saveInjury(injury) } }

    // MARK: - The sentence

    private func sentence(_ injury: OnboardingInjuryDraft) -> some View {
        SteelWordFlow {
            SteelSentence(String(localized: "C’est"), size: 19)
            GlassMenu(Self.kinds.first { $0.kind == injury.kind }?.said ?? "", size: 19, choices: Self.kinds.map { option in
                SteelChoice(title: option.said.capitalizedStart, effect: option.kind.detail, isChosen: option.kind == injury.kind) {
                    var next = injury
                    next.kind = option.kind
                    if next.asksForState, next.pain == nil { next.pain = 4 }
                    keep(next)
                }
            } + [SteelChoice(title: String(localized: "Retirer"), isDestructive: true) { withAnimation(.snappy) { store.removeInjury(injury.bodyPart) } }])
            SteelSentence(SteelBodyWords.place(injury.bodyPart, side: injury.side?.rawValue ?? "NA") + (injury.asksForState ? "," : "."), size: 19)
            if injury.asksForState {
                GlassMenu(injury.onset.map { Self.since($0) + "," } ?? String(localized: "depuis quand ?"), size: 19, choices: OnboardingInjuryDraft.Onset.allCases.map { onset in
                    SteelChoice(title: onset.label, isChosen: injury.onset == onset) {
                        var next = injury
                        next.onset = onset
                        keep(next)
                    }
                })
                SteelPainWord(severity: injury.pain ?? 4, size: 19) { pain in
                    var next = injury
                    next.pain = pain
                    keep(next)
                }
                GlassMenu(injury.impact.flatMap { value in ZoneImpact.all.first { $0.value == value }?.label }.map { $0 + "." } ?? String(localized: "Ça te gêne ?"), size: 19, choices: ZoneImpact.all.map { impact in
                    SteelChoice(title: impact.label, effect: impact.detail, isChosen: injury.impact == impact.value) {
                        var next = injury
                        next.impact = impact.value
                        keep(next)
                    }
                })
            }
        }
    }

    private static let kinds: [(kind: OnboardingInjuryDraft.Kind, said: String)] = [
        (.pain, String(localized: "une douleur")), (.injury, String(localized: "une blessure")), (.fragile, String(localized: "une ancienne blessure")),
    ]

    private static func since(_ onset: OnboardingInjuryDraft.Onset) -> String {
        switch onset {
        case .recent: String(localized: "depuis moins de 2 semaines")
        case .weeks: String(localized: "depuis 2 semaines à 3 mois")
        case .persistent: String(localized: "depuis plus de 3 mois")
        }
    }

    @ViewBuilder
    private var others: some View {
        if injury?.warrantsCare == true {
            Text("Si ça ne s'améliore pas en quelques jours, consulte un professionnel de santé.").font(SteelType.label).fixedSize(horizontal: false, vertical: true)
        }
        ForEach(store.injuries.filter { $0.bodyPart != injury?.bodyPart }) { other in
            Button { withAnimation(.snappy) { speaking = other.bodyPart } } label: { SteelItem(other.title, other.asksForState ? other.pain.map { "\($0)" } ?? "" : "") }.buttonStyle(.plain)
        }
    }
}
