import Foundation
import Testing
@testable import Sharpit

@Suite("What the habits change")
struct SteelEffectsTests {
    private func contrast(_ label: String, _ delta: Int, on outcome: V1JournalAnalysesDomain.Outcome = .recoveryScore, yes: Int = 20, no: Int = 20, companions: Int = 0, sure: Bool = false, lead: Bool = false) -> V1JournalContrast {
        V1JournalContrast(factorId: label, label: label, companions: companions, outcome: outcome, delta: delta, with: 60 + delta, without: 60, withDays: Array(repeating: 60, count: yes), withoutDays: Array(repeating: 60, count: no), isSure: sure, isLead: lead)
    }

    private func habits(_ contrasts: [V1JournalContrast], compared: Int = 19) -> V1JournalHabits { V1JournalHabits(compared: compared, contrasts: contrasts, flat: [], uncompared: []) }

    @Test func theServersAnswerIsReadWithAndWithoutItsHabits() throws {
        let old = #"{"minDays":7,"daysWithSignal":4}"#
        #expect(try JSONDecoder().decode(V1JournalAnalyses.self, from: Data(old.utf8)).habits == nil)
        let new = #"{"minDays":7,"daysWithSignal":90,"habits":{"compared":19,"contrasts":[{"factorId":"magnesium","label":"Magnésium et Zinc","companions":1,"outcome":"recoveryScore","delta":15,"with":68,"without":53,"withDays":[68,80],"withoutDays":[53],"isSure":false,"isLead":true}],"flat":[{"factorId":"shared_bed","label":"Lit partagé"}],"uncompared":[{"factorId":"alcohol","label":"Alcool","nYes":3,"nNo":52}]}}"#
        let read = try #require(try JSONDecoder().decode(V1JournalAnalyses.self, from: Data(new.utf8)).habits)
        #expect(read.contrasts.first?.isLead == true && read.flat.count == 1 && read.uncompared.first?.nNo == 52)
    }

    @Test func onlyWhatIsSureIsSaidAsAnEffect() {
        let pale = SteelEffectWords.head(habits([contrast("Sucre ajouté", 20), contrast("Magnésium", 15, lead: true)]))
        #expect(pale.lead == "Rien de sûr," && pale.word == "mais une piste." && pale.note.contains("19"))
        #expect(SteelEffectWords.head(habits([contrast("Sucre ajouté", 20)])).lead == "Rien ne ressort")
        let sure = SteelEffectWords.head(habits([contrast("Sucre ajouté", 20), contrast("Repas tardif", -14, sure: true)]))
        #expect(sure.lead == "Tu récupères mieux" && sure.word == "sans repas tardif.")
        // Fifty minutes of sleep say more than eleven points.
        #expect(SteelEffectWords.head(habits([contrast("Yoga", 11, sure: true), contrast("Mobilité", 50, on: .sleepMinutes, sure: true)])).lead == "Tu dors plus")
        #expect(SteelEffectWords.head(habits([], compared: 0)).note == "Il me faut des jours avec et des jours sans.")
    }

    @Test func whatKeepsAGapFromBeingSureIsSaid() {
        let said = SteelEffectWords.meaning(contrast("Magnésium et Zinc", 15, yes: 50, no: 9, companions: 1))
        #expect(said.contains("ensemble") && said.contains("9 matins sans"))
        #expect(SteelEffectWords.meaning(contrast("Électrolytes", 10, yes: 10, no: 47)).contains("10 matins avec"))
        #expect(SteelEffectWords.meaning(contrast("Repas tardif", -14, yes: 9, no: 47, sure: true)) == "Ta récupération est plus basse ces matins-là.")
    }

    @Test func aHabitNotComparedSaysWhatIsMissing() {
        func missing(_ yes: Int, _ no: Int) -> String { SteelEffectWords.missing(.init(factorId: "a", label: "a", nYes: yes, nNo: no)) }
        #expect(missing(73, 2) == "oui presque toujours, 2 jours sans")
        #expect(missing(73, 0) == "oui à chaque fois")
        #expect(missing(3, 52) == "3 fois seulement")
        #expect(missing(1, 52) == "une seule fois")
    }

    @Test func morningsPileWhereTheyMeet() {
        #expect(SteelEffectWords.piles([7, 7.4, 14, 30], step: 7) == [1: 2, 2: 1, 4: 1])
        #expect(SteelEffectWords.short(contrast("a", -8)) == "− 8")
    }
}
