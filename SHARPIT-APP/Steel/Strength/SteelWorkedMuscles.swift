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
        var id: Muscle { muscle }
    }

    static func portions(of loads: [SteelMuscleLoad]) -> [Portion] {
        let whole = loads.reduce(0) { $0 + $1.share }
        return whole > 0 ? loads.map { Portion(muscle: $0.muscle, percent: Int(($0.share / whole * 100).rounded())) } : []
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

    private static func ranked(_ shares: [Muscle: Double]) -> [SteelMuscleLoad] {
        shares.filter { $0.value >= floor }
            .sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
            .map { SteelMuscleLoad(muscle: $0.key, share: $0.value) }
    }
}

/// The muscles of a session side by side, hardest first, each on its own sign: to be read, not touched.
struct SteelWorkedMuscles: View {
    let loads: [SteelMuscleLoad]

    var body: some View {
        if !loads.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SteelHead(title: String(localized: "Tes muscles"))
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 8) { ForEach(loads) { tile($0) } }
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, 24, for: .scrollContent)
                .padding(.horizontal, -24)
            }
        }
    }

    private func tile(_ load: SteelMuscleLoad) -> some View {
        VStack(spacing: 8) {
            SteelMuscleSign(muscle: load.muscle, percent: load.percent, side: 64)
            Text(ExerciseAnatomy.muscle(load.muscle.rawValue)).font(SteelType.font(13, relativeTo: .footnote))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(width: 80)
        .accessibilityElement(children: .combine)
    }
}
