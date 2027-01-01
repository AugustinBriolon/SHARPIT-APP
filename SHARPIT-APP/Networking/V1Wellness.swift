import Foundation

/// The 1–5 tiles every morning-wellness dimension is picked on.
nonisolated enum WellnessScore: Int, CaseIterable, Identifiable, Sendable {
    case one = 1
    case two
    case three
    case four
    case five

    var id: Int { rawValue }
}

/// One morning check-in, in the shape `/api/wellness-checkin` stores it.
///
/// Soreness is the odd one out: the athlete picks it on the same 1–5 tiles, but the
/// recovery extractors read a frozen 0–10 domain scale, so it is mapped on the way in
/// and back on the way out.
nonisolated struct V1WellnessEntry: Codable, Equatable, Sendable {
    var mood: Int
    var energyLevel: Int
    var perceivedSoreness: Int
    var stressLevel: Int
    var notes: String?

    var moodLabel: String? { WellnessScore(rawValue: mood).map { WellnessDimension.mood.label(for: $0) } }

    /// Each answer on its own 1–5 tiles.
    var picks: [WellnessDimension: WellnessScore] {
        var picks: [WellnessDimension: WellnessScore] = [.soreness: WellnessSoreness.ui(fromDomain: perceivedSoreness)]
        picks[.mood] = WellnessScore(rawValue: mood)
        picks[.energy] = WellnessScore(rawValue: energyLevel)
        picks[.stress] = WellnessScore(rawValue: stressLevel)
        return picks
    }
}

nonisolated struct V1WellnessCheckin: Decodable, Equatable, Sendable {
    let completed: Bool
    let entry: V1WellnessEntry?
}

/// GET `/api/v1/wellness-checkin/status` — whether today's morning ressenti exists.
/// Never carries scale values / notes.
nonisolated struct V1WellnessCheckinStatus: Decodable, Equatable, Sendable {
    let localDate: String
    let completed: Bool
}

/// Codes-only verdict slice returned on POST wellness (no scores / notes).
nonisolated struct V1WellnessVerdictSummary: Decodable, Equatable, Sendable {
    var overallVerdict: VerdictStateCode?
    var limitingFactorSystem: String?
    var limitingFactorCode: String?
    var limiter: String?
}

nonisolated struct V1WellnessSubmitResponse: Decodable, Equatable, Sendable {
    var trainingDayId: String?
    var completed: Bool?
    var alreadyCompleted: Bool?
    /// Additive. Null when no snapshot is available yet — client refetches Today.
    var verdict: V1WellnessVerdictSummary?
}

nonisolated enum WellnessSoreness {
    /// 1 → 0 … 5 → 10, linear, matching `mapSorenessUiToDomain` on the web.
    static func domain(fromUI score: WellnessScore) -> Int {
        Int((Double(score.rawValue - 1) * 10 / 4).rounded())
    }

    /// Clamps to 0–10 then snaps back onto the 1–5 tiles.
    static func ui(fromDomain score: Int) -> WellnessScore {
        let clamped = min(max(score, 0), 10)
        let snapped = Int((Double(clamped) * 4 / 10 + 1).rounded())
        return WellnessScore(rawValue: min(max(snapped, 1), 5)) ?? .three
    }
}

/// The dimensions of the check-in, in the order the web asks them.
nonisolated enum WellnessDimension: String, CaseIterable, Identifiable, Sendable {
    case mood
    case energy
    case soreness
    case stress

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mood: String(localized: "Humeur")
        case .energy: String(localized: "Énergie")
        case .soreness: String(localized: "Corps")
        case .stress: String(localized: "Stress")
        }
    }

    var hint: String {
        switch self {
        case .mood: String(localized: "Comment te sens-tu psychologiquement ?")
        case .energy: String(localized: "Ton niveau d'énergie au réveil.")
        case .soreness: String(localized: "Sensations musculaires et courbatures.")
        case .stress: String(localized: "Charge mentale, tension ou pression ressentie.")
        }
    }

    func label(for score: WellnessScore) -> String {
        Self.labels(for: self)[score.rawValue - 1]
    }

    /// The step's face (`docs/adr/0044`), read the way the question runs: a high stress is a bad face.
    func emoji(for score: WellnessScore) -> String {
        let faces: [String] = switch self {
        case .mood: ["😞", "😕", "😐", "🙂", "😄"]
        case .energy: ["🪫", "😴", "😐", "🙂", "⚡️"]
        case .soreness: ["😌", "🙂", "😐", "😣", "😫"]
        case .stress: ["😌", "🙂", "😐", "😟", "😫"]
        }
        return faces[score.rawValue - 1]
    }

    private static func labels(for dimension: WellnessDimension) -> [String] {
        switch dimension {
        case .mood: [String(localized: "Très bas"), String(localized: "Bas"), String(localized: "Correct"), String(localized: "Bien"), String(localized: "Top")]
        case .energy: [String(localized: "Épuisé"), String(localized: "Fatigué"), String(localized: "Moyen"), String(localized: "En forme"), String(localized: "Plein")]
        case .soreness: [String(localized: "Aucune"), String(localized: "Légère"), String(localized: "Modérée"), String(localized: "Forte"), String(localized: "Max")]
        case .stress: [String(localized: "Calme"), String(localized: "Léger"), String(localized: "Modéré"), String(localized: "Élevé"), String(localized: "Très haut")]
        }
    }
}
