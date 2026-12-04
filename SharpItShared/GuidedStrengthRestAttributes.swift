import ActivityKit
import Foundation

/// Live Activity for a guided strength session (active set + timed rest).
///
/// `nonisolated`: ActivityKit updates off the main actor; default main-actor isolation
/// would trap the conformance in `@concurrent` contexts.
nonisolated struct GuidedStrengthRestAttributes: ActivityAttributes {
    var sessionTitle: String
    var startedAt: Date

    nonisolated enum Kind: String, Codable, Hashable, Sendable {
        case active
        case resting
        /// Saved or finished: the summary stays on the lock screen a while.
        case finished
    }

    /// Where the athlete stands: the exercise and the set in hand, counted from one.
    nonisolated struct Position: Codable, Hashable, Sendable {
        var exercise: Int
        var exerciseCount: Int
        var set: Int
        var setCount: Int
        /// Sets of this exercise already ticked.
        var setsDone: Int
    }

    /// The finished session, read back on the lock screen.
    nonisolated struct Summary: Codable, Hashable, Sendable {
        /// « 52 min »
        var duration: String
        var sets: Int
        var volumeKg: Double
    }

    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var kind: Kind
        /// Absolute end of the rest — drives `Text(timerInterval:)` while counting.
        var endsAt: Date?
        /// Frozen seconds while paused (`endsAt` is nil).
        var remainingWhenPaused: Int
        var isPaused: Bool
        var nextExercise: String
        var nextSetLine: String
        /// When the rest began, so the surfaces can draw its progress; optional so a state
        /// written by an older build still decodes.
        var restStartedAt: Date?
        /// The set in hand — or, resting, the next one. New fields are optional for the same reason.
        var position: Position?
        /// « 8 × 60 kg »: the set in hand, or the next while resting.
        var load: String?
        /// « 8 × 60 kg »: the set just ticked, while resting.
        var lastSet: String?
        /// The whole session is paused (not only its rest).
        var sessionPaused: Bool?
        var summary: Summary?

        init(
            kind: Kind = .active,
            endsAt: Date? = nil,
            remainingWhenPaused: Int = 0,
            isPaused: Bool = false,
            nextExercise: String = "",
            nextSetLine: String = "",
            restStartedAt: Date? = nil,
            position: Position? = nil,
            load: String? = nil,
            lastSet: String? = nil,
            sessionPaused: Bool = false,
            summary: Summary? = nil
        ) {
            self.position = position
            self.load = load
            self.lastSet = lastSet
            self.sessionPaused = sessionPaused
            self.summary = summary
            self.kind = kind
            self.endsAt = endsAt
            self.restStartedAt = restStartedAt
            self.remainingWhenPaused = remainingWhenPaused
            self.isPaused = isPaused
            self.nextExercise = nextExercise
            self.nextSetLine = nextSetLine
        }
    }

    init(sessionTitle: String, startedAt: Date) {
        self.sessionTitle = sessionTitle
        self.startedAt = startedAt
    }
}

/// French copy on the guided-strength Live Activity surfaces.
nonisolated enum GuidedStrengthRestLiveActivityCopy {
    static let restTitle = String(localized: "Repos")
    static let activeTitle = String(localized: "Séance")

    static func subtitle(nextExercise: String, nextSetLine: String) -> String {
        let name = nextExercise.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = nextSetLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return line.isEmpty ? String(localized: "Séance en cours") : line }
        if line.isEmpty { return name }
        return "\(name) · \(line)"
    }

    static func eyebrow(kind: GuidedStrengthRestAttributes.Kind) -> String {
        kind == .resting ? restTitle : activeTitle
    }

    static func pausedLabel(seconds: Int) -> String {
        let total = max(seconds, 0)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Whether a guided-strength Live Activity may start — pure, so the rules are tested.
nonisolated enum GuidedStrengthRestLiveActivityGate {
    static func shouldStart(
        preferenceEnabled: Bool,
        activitiesEnabled: Bool
    ) -> Bool {
        preferenceEnabled && activitiesEnabled
    }
}

/// How the guided-session activity names where the athlete stands — pure, so it is tested.
nonisolated enum GuidedStrengthLivePositionCopy {
    /// « Exercice 3/6 · série 2/4 »
    static func line(_ position: GuidedStrengthRestAttributes.Position) -> String {
        String(localized: "Exercice \(position.exercise)/\(position.exerciseCount) · série \(position.set)/\(position.setCount)")
    }

    /// « 2/4 »
    static func setFraction(_ position: GuidedStrengthRestAttributes.Position) -> String {
        "\(position.set)/\(position.setCount)"
    }

    /// « Ensuite · série 3/4 », or « Ensuite » when the position is not known.
    static func nextLabel(_ position: GuidedStrengthRestAttributes.Position?) -> String {
        guard let position else { return String(localized: "Ensuite") }
        return String(localized: "Ensuite · série \(position.set)/\(position.setCount)")
    }

    /// « Ensuite · série 3/4 · 8 × 60 kg »
    static func nextLine(position: GuidedStrengthRestAttributes.Position?, load: String?) -> String {
        [nextLabel(position), load].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
    }

    /// « 52 min · 12,4 t · 18 séries »
    static func summaryLine(_ summary: GuidedStrengthRestAttributes.Summary) -> String {
        let sets = summary.sets == 1 ? String(localized: "1 série") : String(localized: "\(summary.sets) séries")
        return [summary.duration, tonnes(summary.volumeKg), sets].joined(separator: " · ")
    }

    /// The volume lifted: « 850 kg » under a tonne, « 12,4 t » above.
    static func tonnes(_ kg: Double, locale: Locale = .current) -> String {
        guard kg.isFinite, kg > 0 else { return "0 kg" }
        if kg < 1_000 { return "\(Int(kg.rounded())) kg" }
        let tonnes = (kg / 100).rounded() / 10
        return tonnes.formatted(.number.precision(.fractionLength(0...1)).locale(locale)) + " t"
    }
}
