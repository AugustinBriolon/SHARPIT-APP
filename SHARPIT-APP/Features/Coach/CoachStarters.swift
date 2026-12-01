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

/// « Demander au coach »: a card in the coach's violet — its wash, its glyph — whose lines read
/// as the follow-ups under an answer do (same arrow, same voice), so the athlete recognises the
/// coach before reading. Each line opens Coach on the screen's subject and sends the question.
struct CoachStarterList: View {
    @Environment(ShellRouter.self) private var router: ShellRouter?
    let questions: [String]
    let context: CoachDiscussContext

    private static let shape = RoundedRectangle(cornerRadius: SharpitTokens.cardShapeRadius, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "bubble.left.and.text.bubble.right.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SharpitColor.pillarCoach)
                    .frame(width: 32, height: 32)
                    .background(SharpitColor.pillarCoach.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)
                Text("Demander au coach")
                    .font(SharpitTypography.cardTitle)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.bottom, SharpitSpacing.xs)
            ForEach(questions, id: \.self) { question in
                CliniqueDivider()
                Button { router?.discussWithCoach(about: context, asking: question) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SharpitColor.pillarCoach)
                            .accessibilityHidden(true)
                        Text(question)
                            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                            .foregroundStyle(SharpitColor.foreground)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityHint(Text("Pose cette question au coach"))
            }
        }
        .padding(.horizontal, SharpitSpacing.md)
        .padding(.top, SharpitSpacing.md)
        .padding(.bottom, SharpitSpacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [SharpitColor.washCoach, SharpitColor.card], startPoint: .top, endPoint: .bottom),
            in: Self.shape
        )
        .overlay(Self.shape.strokeBorder(SharpitColor.divider, lineWidth: 1))
    }
}
