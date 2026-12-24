import SwiftUI

/// A place to spare, touched on the body, and what the body asks to know besides.
struct SteelFirstBody: View {
    let store: OnboardingStore
    /// The place the sentence speaks of: the last one touched.
    @State private var speaking: String?
    @State private var detailing = false
    @State private var details = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelQuestion(title: String(localized: "Un endroit à ménager ?"))
            SteelBodyFigure(heat: .marks(marks), touched: touch, offered: OnboardingInjuryDraft.bodyParts).frame(height: 330)
            if let injury { sentence(injury).padding(.top, 6) } else { Text("Touche là où ça fait mal").font(SteelType.label).foregroundStyle(SharpitColor.slate).frame(maxWidth: .infinity) }
            others.padding(.top, 14)
            grounds.padding(.top, 14)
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
            SteelSentence(String(localized: "C’est"), size: 24)
            GlassMenu(Self.kinds.first { $0.kind == injury.kind }?.said ?? "", size: 24, choices: Self.kinds.map { option in
                SteelChoice(title: option.said.capitalizedStart, effect: option.kind.detail, isChosen: option.kind == injury.kind) {
                    var next = injury
                    next.kind = option.kind
                    if next.asksForState, next.pain == nil { next.pain = 4 }
                    keep(next)
                }
            } + [SteelChoice(title: String(localized: "Retirer"), isDestructive: true) { withAnimation(.snappy) { store.removeInjury(injury.bodyPart) } }])
            SteelSentence(SteelBodyWords.place(injury.bodyPart, side: injury.side?.rawValue ?? "NA") + (injury.asksForState ? "," : "."), size: 24)
            if injury.asksForState {
                GlassMenu(injury.onset.map { Self.since($0) + "," } ?? String(localized: "depuis quand ?"), size: 24, choices: OnboardingInjuryDraft.Onset.allCases.map { onset in
                    SteelChoice(title: onset.label, isChosen: injury.onset == onset) {
                        var next = injury
                        next.onset = onset
                        keep(next)
                    }
                })
                SteelPainWord(severity: injury.pain ?? 4, size: 24) { pain in
                    var next = injury
                    next.pain = pain
                    keep(next)
                }
                GlassMenu(injury.impact.flatMap { value in ZoneImpact.all.first { $0.value == value }?.label }.map { $0 + "." } ?? String(localized: "Ça te gêne ?"), size: 24, choices: ZoneImpact.all.map { impact in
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

    // MARK: - Health

    private var grounds: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(store.healthGrounds, id: \.key) { ground in
                if let entry = HealthGroundCatalog.entry(ground.key) {
                    SteelMenu(choices: stages(of: entry) + [SteelChoice(title: String(localized: "Retirer"), isDestructive: true) { withAnimation(.snappy) { store.removeHealthGround(ground.key) } }]) {
                        SteelItem(entry.label, note: ground.details ?? entry.stage(ground.stage)?.label, mark: .init(mark: .symbol(entry.symbolName), ink: .rose, isLit: true, size: 26))
                    }
                }
            }
            if store.healthGrounds.contains(where: HealthGroundCatalog.needsClearance) {
                Text("Demande l'avis de ton médecin avant les séances intenses. D'ici là, le coach reste sur une intensité modérée.")
                    .font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
            }
            SteelMenu(choices: HealthGroundCatalog.entries(for: store.identity.sex).map { entry in
                entry.asksDetails
                    ? SteelChoice(title: entry.label, effect: entry.question) {
                        details = store.healthGrounds.first { $0.key == entry.key }?.details ?? ""
                        detailing = true
                    }
                    : SteelChoice(title: entry.label, isChosen: store.healthGrounds.contains { $0.key == entry.key }, children: stages(of: entry))
            }) {
                SteelSoftLabel(title: String(localized: "Ma santé"), symbol: "heart").steelGlass()
            }
            .steelPopover(isPresented: $detailing) { SteelTextPanel(prompt: String(localized: "Précise en quelques mots"), text: $details, isLong: true) }
            .onChange(of: detailing) { _, isOpen in
                let said = details.trimmingCharacters(in: .whitespacesAndNewlines)
                if !isOpen, !said.isEmpty { withAnimation(.snappy) { store.saveHealthGround(HealthGroundInput(key: "other", stage: "declared", details: said)) } }
            }
        }
    }

    private func stages(of entry: HealthGroundCatalog.Entry) -> [SteelChoice] {
        guard !entry.asksDetails else { return [] }
        return entry.stages.map { stage in
            SteelChoice(title: stage.label, isChosen: store.healthGrounds.contains { $0.key == entry.key && $0.stage == stage.id }) {
                withAnimation(.snappy) { store.saveHealthGround(HealthGroundInput(key: entry.key, stage: stage.id)) }
            }
        }
    }
}
