import Testing
@testable import Sharpit

@Test func sleepStartersFollowTheNight() {
    let indebted = CoachStarters.sleep(debt7Min: 90, targetDeltaMin: -45, regularityMin: 60)
    #expect(indebted == [
        "Comment rattraper ma dette de sommeil cette semaine ?",
        "Mes horaires de coucher bougent : ça pèse sur ma récup ?",
        "Qu'est-ce qui améliorerait le plus mon sommeil ?",
    ])
    let short = CoachStarters.sleep(debt7Min: 20, targetDeltaMin: -30, regularityMin: 20)
    #expect(short[0] == "J'ai peu dormi : je garde la séance de demain ?")
    #expect(short[1] == "À quelle heure me coucher ce soir ?")
    let unknown = CoachStarters.sleep(debt7Min: nil, targetDeltaMin: nil, regularityMin: nil)
    #expect(unknown[0] == "Ma nuit était bonne : je peux pousser demain ?")
    #expect(unknown.count == 3)
}

@Test func effortStartersFollowTheLoadAndTheForm() {
    let rising = CoachStarters.effort(acwr: 1.0, tsb: -25, isOverreaching: true)
    #expect(rising == [
        "Ma charge monte vite : faut-il lever le pied ?",
        "Dans combien de jours serai-je frais ?",
        "Quel type d'effort me manque le plus ?",
    ])
    #expect(CoachStarters.effort(acwr: 1.4, tsb: nil, isOverreaching: false)[0] == "Ma charge monte vite : faut-il lever le pied ?")
    let falling = CoachStarters.effort(acwr: 0.7, tsb: 12, isOverreaching: false)
    #expect(falling[0] == "Ma charge baisse : je peux en remettre ?")
    #expect(falling[1] == "Je suis frais : sur quelle séance en profiter ?")
    let steady = CoachStarters.effort(acwr: 1.0, tsb: nil, isOverreaching: false)
    #expect(steady[0] == "Ma charge est-elle bien dosée en ce moment ?")
    #expect(steady[1] == "Que dit ma forme du jour ?")
}

@Test func planStartersNameTheRaceWhenOneIsSet() {
    #expect(CoachStarters.plan(hasRace: true)[2] == "Suis-je sur la bonne trajectoire pour ma course ?")
    #expect(CoachStarters.plan(hasRace: false) == [
        "Pourquoi ma semaine est construite comme ça ?",
        "Si je rate une séance, que faut-il déplacer ?",
        "Où en suis-je par rapport à mon objectif ?",
    ])
}

@Test func santeStartersFollowTheBiologicalAgeAndTheBloodTests() {
    let older = CoachStarters.sante(biologicalAgeYears: 42, chronologicalYears: 38, hasBloodTest: true)
    #expect(older == [
        "Comment faire baisser mon âge biologique ?",
        "Que disent mes dernières analyses pour mon entraînement ?",
        "Ma fréquence cardiaque au repos évolue-t-elle bien ?",
    ])
    let younger = CoachStarters.sante(biologicalAgeYears: 33, chronologicalYears: 38, hasBloodTest: false)
    #expect(younger[0] == "Qu'est-ce qui garde mon âge biologique bas ?")
    #expect(younger[1] == "Quels marqueurs sanguins faire vérifier ?")
    #expect(CoachStarters.sante(biologicalAgeYears: nil, chronologicalYears: 38, hasBloodTest: false)[0] == "Comment améliorer ma VO₂max ?")
}

@MainActor
@Test func aStarterReachesCoachWithItsSubjectOnce() {
    let router = ShellRouter()
    let context = CoachDiscuss.describe(.planning(horizonDays: 7))

    router.discussWithCoach(about: context, asking: "Pourquoi ma semaine est construite comme ça ?")

    #expect(router.selectedTab == .coach)
    #expect(router.consumeCoachContext() == context)
    #expect(router.consumeCoachQuestion() == "Pourquoi ma semaine est construite comme ça ?")
    #expect(router.consumeCoachQuestion() == nil)
}
