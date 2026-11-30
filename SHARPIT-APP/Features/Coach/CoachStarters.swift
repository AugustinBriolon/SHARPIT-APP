import SwiftUI

/// Three questions a screen offers the coach, worded from the day it shows (Bevel parity lot 6).
nonisolated enum CoachStarters {
    static func sleep(debt7Min: Double?, targetDeltaMin: Double?, regularityMin: Double?) -> [String] {
        let night: String
        if let debt7Min, debt7Min >= 60 {
            night = String(localized: "Comment rattraper ma dette de sommeil cette semaine ?")
        } else if let targetDeltaMin, targetDeltaMin <= -30 {
            night = String(localized: "J'ai peu dormi : je garde la séance de demain ?")
        } else {
            night = String(localized: "Ma nuit était bonne : je peux pousser demain ?")
        }
        let rhythm = (regularityMin ?? 0) > 45
            ? String(localized: "Mes horaires de coucher bougent : ça pèse sur ma récup ?")
            : String(localized: "À quelle heure me coucher ce soir ?")
        return [night, rhythm, String(localized: "Qu'est-ce qui améliorerait le plus mon sommeil ?")]
    }

    static func effort(acwr: Double, tsb: Double?, isOverreaching: Bool) -> [String] {
        let load: String
        if isOverreaching || acwr > 1.3 {
            load = String(localized: "Ma charge monte vite : faut-il lever le pied ?")
        } else if acwr < 0.8 {
            load = String(localized: "Ma charge baisse : je peux en remettre ?")
        } else {
            load = String(localized: "Ma charge est-elle bien dosée en ce moment ?")
        }
        let form: String
        if let tsb, tsb < -20 {
            form = String(localized: "Dans combien de jours serai-je frais ?")
        } else if let tsb, tsb > 10 {
            form = String(localized: "Je suis frais : sur quelle séance en profiter ?")
        } else {
            form = String(localized: "Que dit ma forme du jour ?")
        }
        return [load, form, String(localized: "Quel type d'effort me manque le plus ?")]
    }

    static func plan(hasRace: Bool) -> [String] {
        [
            String(localized: "Pourquoi ma semaine est construite comme ça ?"),
            String(localized: "Si je rate une séance, que faut-il déplacer ?"),
            hasRace
                ? String(localized: "Suis-je sur la bonne trajectoire pour ma course ?")
                : String(localized: "Où en suis-je par rapport à mon objectif ?"),
        ]
    }

    static func sante(biologicalAgeYears: Double?, chronologicalYears: Double?, hasBloodTest: Bool) -> [String] {
        let age: String
        if let biologicalAgeYears, let chronologicalYears {
            age = biologicalAgeYears > chronologicalYears
                ? String(localized: "Comment faire baisser mon âge biologique ?")
                : String(localized: "Qu'est-ce qui garde mon âge biologique bas ?")
        } else {
            age = String(localized: "Comment améliorer ma VO₂max ?")
        }
        let blood = hasBloodTest
            ? String(localized: "Que disent mes dernières analyses pour mon entraînement ?")
            : String(localized: "Quels marqueurs sanguins faire vérifier ?")
        return [age, blood, String(localized: "Ma fréquence cardiaque au repos évolue-t-elle bien ?")]
    }
}

/// « Demander au coach »: each line opens Coach on the screen's subject and sends the question.
struct CoachStarterList: View {
    @Environment(ShellRouter.self) private var router: ShellRouter?
    let questions: [String]
    let context: CoachDiscussContext

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Demander au coach")
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            ForEach(Array(questions.enumerated()), id: \.element) { index, question in
                if index > 0 { CliniqueDivider().padding(.leading, 34) }
                Button { router?.discussWithCoach(about: context, asking: question) } label: {
                    HStack(spacing: SharpitSpacing.sm) {
                        Image(systemName: "bubble.left")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(SharpitColor.slate)
                            .frame(width: 22)
                            .accessibilityHidden(true)
                        Text(question)
                            .font(SharpitTypography.body)
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget + 4, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityHint(Text("Pose cette question au coach"))
            }
        }
    }
}
