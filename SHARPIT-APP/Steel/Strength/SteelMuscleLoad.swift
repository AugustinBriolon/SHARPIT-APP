import SwiftUI

/// What a session asks of each muscle, before it or after it.
struct SteelMuscleLoad: Equatable, Identifiable {
    let muscle: Muscle
    /// 1 for the one asked the most.
    let share: Double

    var id: Muscle { muscle }
    /// The same colours as the page of the muscles: the more is asked, the more tired it ends.
    var percent: Int { Int((80 - 60 * share).rounded()) }

    /// A muscle's part of the whole session, out of a hundred.
    struct Portion: Equatable, Identifiable {
        let muscle: Muscle
        let percent: Int
        /// 1 for the one asked the most.
        let share: Double
        var id: Muscle { muscle }
        /// The place on the freshness colours that draws it: yellow for a little, red for the most.
        var freshness: Int { Self.freshness(share) }

        static func freshness(_ share: Double) -> Int { Int((84.5 - 49.5 * share * share).rounded()) }
    }

    static func portions(of loads: [SteelMuscleLoad]) -> [Portion] {
        let whole = loads.reduce(0) { $0 + $1.share }
        return whole > 0 ? loads.map { Portion(muscle: $0.muscle, percent: Int(($0.share / whole * 100).rounded()), share: $0.share) } : []
    }

    /// One exercise's part in a session.
    struct Part {
        var name: String
        var catalogId: String?
        var sets: Int
    }

    /// Under a fifth of the hardest, a muscle only helps.
    private static let floor = 0.2

    static func of(_ parts: [Part]) -> [SteelMuscleLoad] {
        ranked(SteelMuscles.shares(of: parts.map { (work: SteelMuscles.work(name: $0.name, catalogId: $0.catalogId), sets: $0.sets) }))
    }

    static func of(_ exercises: [StrengthExerciseDraft]) -> [SteelMuscleLoad] {
        of(exercises.filter(\.isNamed).map { Part(name: $0.name, catalogId: $0.exerciseCatalogId, sets: $0.sets) })
    }

    static func of(_ sets: [V1ActivityStrengthSet]) -> [SteelMuscleLoad] {
        of(sets.filter { StrengthSetKind(server: $0.kind) != .warmup }.map { Part(name: $0.exercise, catalogId: $0.exerciseCatalogId, sets: $0.sets) })
    }

    /// Nothing for a sport nobody can tell the muscles of.
    static func of(_ sport: V1ActivityType) -> [SteelMuscleLoad] { ranked(SteelMuscles.shares(of: sport)) }

    /// A chain of sports; by their minutes when a load is missing, or one leg would count for nothing.
    static func of(_ legs: [(sport: V1ActivityType, load: Double?, minutes: Double)]) -> [SteelMuscleLoad] {
        let hasLoads = legs.allSatisfy { ($0.load ?? 0) > 0 }
        return ranked(SteelMuscles.shares(of: legs.map { (sport: $0.sport, load: hasLoads ? $0.load ?? 0 : $0.minutes) }))
    }

    private static func ranked(_ shares: [Muscle: Double]) -> [SteelMuscleLoad] {
        shares.filter { $0.value >= floor }
            .sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
            .map { SteelMuscleLoad(muscle: $0.key, share: $0.value) }
    }
}
