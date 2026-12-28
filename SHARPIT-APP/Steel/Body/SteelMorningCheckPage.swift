import SwiftUI

/// What the next-morning push opens (web ADR-181): the zone that hurt after yesterday's session, set on the
/// rule from last evening's reading, then what the night changes.
struct SteelMorningCheckPage: View {
    let check: MorningZoneCheck
    var client: any PostSessionCheckInServing = PostSessionCheckInClient()
    let tokenProvider: () async throws -> String
    /// « Alléger la suite »: what the coach is told.
    let adapt: (String) -> Void

    private struct Answer: Equatable {
        let outcome: MorningZoneOutcome
        let adaptFocus: String?
    }

    @State private var level: Int
    @State private var answer: Answer?
    @State private var isSaving = false
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    init(
        check: MorningZoneCheck, client: any PostSessionCheckInServing = PostSessionCheckInClient(),
        tokenProvider: @escaping () async throws -> String, adapt: @escaping (String) -> Void
    ) {
        self.check = check
        self.client = client
        self.tokenProvider = tokenProvider
        self.adapt = adapt
        _level = State(initialValue: check.eveningSeverity)
    }

    var body: some View {
        SteelLeaf(small: MorningZoneReadout.subtitle(check)) {
            if let answer {
                SteelSentence(answer.outcome.sentence, size: 26).padding(.top, 8)
                SteelFacts(facts: [
                    (String(localized: "\(level) sur 10"), String(localized: "ce matin")), (String(localized: "\(check.eveningSeverity) sur 10"), String(localized: "hier soir")),
                ])
                .padding(.top, 26)
            } else {
                SteelSentence("\(MorningZoneReadout.title(check)) : \(String(localized: "\(level) sur 10")).", size: 26).padding(.top, 8).contentTransition(.numericText())
                Text(MorningZoneReadout.overnight(evening: check.eveningSeverity, morning: level == check.eveningSeverity ? nil : level))
                    .font(SteelType.label).foregroundStyle(SharpitColor.slate).contentTransition(.numericText()).padding(.top, 8)
                SteelRule(name: String(localized: "Ta douleur, de 0 à 10"), value: $level, scale: SteelRuleScale(range: 0...10)).padding(.top, 14)
                if let failure { Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, 14) }
            }
        } action: {
            if let answer {
                if let focus = answer.adaptFocus {
                    Button("Alléger la suite") { adapt(focus) }.buttonStyle(.steelTempered)
                } else {
                    Button("C’est noté") { dismiss() }.buttonStyle(.steelCold)
                }
            } else {
                // The figure stands in the button: left where last evening put it, it is still an answer.
                Button("Noter \(level) sur 10", action: save).buttonStyle(.steelTempered).disabled(isSaving)
            }
        }
    }

    private func save() {
        (isSaving, failure) = (true, nil)
        Task {
            defer { isSaving = false }
            do {
                let status = try await SharpitRetry.run { try await client.answerMorning(check, severity: level, token: try await tokenProvider()) }
                withAnimation(.smooth(duration: 0.4)) { answer = Answer(outcome: MorningZoneOutcome(overnight: status.overnight), adaptFocus: status.adaptFocus) }
            } catch {
                failure = String(localized: "L'enregistrement a échoué. Réessaie.")
            }
        }
    }
}
