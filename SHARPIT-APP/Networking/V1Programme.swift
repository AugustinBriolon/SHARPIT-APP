import Foundation

/// The exercise programme behind a zone, as the web writes it (SHARPIT ADR-232): what can be hoped for,
/// when to see someone, and what to do now. The app lays it out; it decides none of it.
nonisolated struct V1Programme: Decodable, Equatable, Hashable, Identifiable, Sendable {
    struct Exercise: Decodable, Equatable, Hashable, Sendable {
        let name: String
        let cue: String
        /// Nil for a movement the app has no picture of: never looked for by name, a near name is another move.
        let catalogId: String?
        let sets: Int
        let reps: Int?
        let seconds: Int?
        let perSide: Bool
    }

    struct Phase: Decodable, Equatable, Hashable, Identifiable, Sendable {
        let key: String
        let title: String
        let goal: String
        let nextWhen: String
        let perWeek: Int
        let exercises: [Exercise]

        var id: String { key }
    }

    struct Training: Decodable, Equatable, Hashable, Sendable {
        let run, bike, swim, strength: String
    }

    struct Source: Decodable, Equatable, Hashable, Sendable {
        let title: String
        let url: String
    }

    /// The next phase, open but waiting for the athlete to say they can do what it takes (SHARPIT ADR-238).
    struct NextPhase: Decodable, Equatable, Hashable, Sendable {
        let key: String
        let title: String
    }

    /// Why someone must be seen: a suspected fracture, a pain too strong, or weeks that changed nothing.
    enum SeeSomeone: String, Sendable {
        case referral
        case tooSore = "too-sore"
        case notWorking = "not-working"
    }

    let id: String
    let name: String
    let nature: String
    let verdict: String
    let selfCheck: String?
    let urgent: [String]
    let consult: [String]
    let startedAt: String?
    let phaseKey: String
    let toConfirm: NextPhase?
    /// Empty when someone must be seen first.
    let phases: [Phase]
    private let seeSomeone: String?
    let training: Training
    let sources: [Source]

    var mustSee: SeeSomeone? { seeSomeone.flatMap(SeeSomeone.init(rawValue:)) }
    var phase: Phase? { phases.first { $0.key == phaseKey } ?? phases.first }
}

/// What a pain written in the athlete's words says (SHARPIT ADR-231).
nonisolated struct V1PainReading: Decodable, Equatable, Sendable {
    /// `clear`, `vague` (something hurts, not where) or `unknown`.
    let status: String
    let bodyPart: String?
    let side: String?
    let category: String?
    /// The same words, their spelling put right; nil when nothing changed.
    let corrected: String?
}
