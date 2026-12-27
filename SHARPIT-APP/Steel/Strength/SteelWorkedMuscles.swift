import SwiftUI

/// What a session asks of each muscle, before it or after it.
struct SteelMuscleLoad: Equatable, Identifiable {
    let muscle: Muscle
    /// 1 for the one asked the most.
    let share: Double
    /// The exercises that work it; none for a sport.
    var exercises: [String] = []

    var id: Muscle { muscle }
    /// The same colours as the page of the muscles: the more is asked, the more tired it ends.
    var percent: Int { Int((80 - 60 * share).rounded()) }

    /// One exercise's part in a session.
    struct Part {
        var name: String
        var catalogId: String?
        var sets: Int
    }

    /// Under a fifth of the hardest, a muscle only helps.
    private static let floor = 0.2

    static func of(_ parts: [Part]) -> [SteelMuscleLoad] {
        let works = parts.map { (work: SteelMuscles.work(name: $0.name, catalogId: $0.catalogId), sets: $0.sets) }
        return ranked(SteelMuscles.shares(of: works)) { muscle in
            var names: [String] = []
            // What is made for the muscle is said before what only calls on it.
            for isTarget in [true, false] {
                for (part, work) in zip(parts, works) where isTarget ? work.work.target == muscle : work.work.others.contains(muscle) {
                    let name = SteelLiftWords.name(part.name)
                    if !names.contains(name) { names.append(name) }
                }
            }
            return names
        }
    }

    static func of(_ exercises: [StrengthExerciseDraft]) -> [SteelMuscleLoad] {
        of(exercises.filter(\.isNamed).map { Part(name: $0.name, catalogId: $0.exerciseCatalogId, sets: $0.sets) })
    }

    static func of(_ sets: [V1ActivityStrengthSet]) -> [SteelMuscleLoad] {
        of(sets.filter { StrengthSetKind(server: $0.kind) != .warmup }.map { Part(name: $0.exercise, catalogId: $0.exerciseCatalogId, sets: $0.sets) })
    }

    /// Nothing for a sport nobody can tell the muscles of.
    static func of(_ sport: V1ActivityType) -> [SteelMuscleLoad] { ranked(SteelMuscles.shares(of: sport)) { _ in [] } }

    private static func ranked(_ shares: [Muscle: Double], exercises: (Muscle) -> [String]) -> [SteelMuscleLoad] {
        shares.filter { $0.value >= floor }
            .sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
            .map { SteelMuscleLoad(muscle: $0.key, share: $0.value, exercises: exercises($0.key)) }
    }
}

/// The muscles of a session side by side, hardest first, each on its own sign. In a strength session, the
/// one touched says which exercises work it.
struct SteelWorkedMuscles: View {
    let loads: [SteelMuscleLoad]
    @State private var chosen: Muscle?

    private var canAsk: Bool { loads.contains { !$0.exercises.isEmpty } }
    private var shown: SteelMuscleLoad? { loads.first { $0.muscle == chosen } ?? loads.first }

    var body: some View {
        if !loads.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SteelHead(title: String(localized: "Tes muscles"))
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(loads) { load in
                            if canAsk {
                                Button { withAnimation(.snappy(duration: 0.28)) { chosen = load.muscle } } label: { tile(load, isChosen: load == shown) }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(load == shown ? .isSelected : [])
                            } else {
                                tile(load, isChosen: false)
                            }
                        }
                    }
                    .padding(.vertical, 3)
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, 24, for: .scrollContent)
                .padding(.horizontal, -24)
                if let words {
                    Text(words).font(SteelType.note).foregroundStyle(SharpitColor.slate).lineSpacing(1.5)
                        .fixedSize(horizontal: false, vertical: true).contentTransition(.opacity)
                }
            }
        }
    }

    /// « Squat gobelet, pont fessier » under the muscle touched, « Surtout tes mollets et tes cuisses. » for a sport.
    private var words: String? {
        guard canAsk else { return SteelMuscles.said(loads) }
        return shown.map { load in
            load.exercises.enumerated().map { $0 == 0 ? $1 : $1.lowercasedFirst }.joined(separator: ", ")
        }
    }

    private func tile(_ load: SteelMuscleLoad, isChosen: Bool) -> some View {
        VStack(spacing: 8) {
            SteelMuscleSign(muscle: load.muscle, percent: load.percent, side: 64)
                .padding(4)
                .overlay { Circle().strokeBorder(SharpitColor.foreground, lineWidth: 2).opacity(isChosen ? 1 : 0) }
            Text(ExerciseAnatomy.muscle(load.muscle.rawValue))
                .font(SteelType.font(13, weight: isChosen ? .semibold : .regular, relativeTo: .footnote))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(width: 80)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
