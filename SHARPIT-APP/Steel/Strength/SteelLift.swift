import SwiftUI

/// How a strength exercise reads: « 4 × 12 », « 2 × 1 min », then what it is done with.
enum SteelLiftWords {
    /// The coach often writes the movement twice, « Oiseau avec élastique (Band Pull-Apart) »: once is
    /// enough to read. The exercise keeps its whole name for the server.
    static func name(_ whole: String) -> String { ExerciseMediaCatalog.nameCandidates(whole).first ?? whole }

    /// « 6 exercices ».
    static func count(_ exercises: Int) -> String {
        exercises == 1 ? String(localized: "1 exercice") : String(localized: "\(exercises) exercices")
    }

    /// Sets alike told once: « 3 × 12 à 20 kg, 1 × 10 à 22,5 kg ».
    static func done(_ sets: [GuidedStrengthSetTarget]) -> String {
        var runs: [[GuidedStrengthSetTarget]] = []
        for set in sets {
            if let last = runs.last?.last, last.isHold == set.isHold, last.loggedReps == set.loggedReps, last.loggedWeightKg == set.loggedWeightKg, last.loggedDurationSec == set.loggedDurationSec {
                runs[runs.count - 1].append(set)
            } else {
                runs.append([set])
            }
        }
        return runs.map { run in
            done(sets: run.count, reps: run[0].isHold ? 0 : run[0].loggedReps, seconds: run[0].isHold ? run[0].loggedDurationSec : nil, kilograms: run[0].isHold ? nil : run[0].loggedWeightKg)
        }
        .joined(separator: ", ")
    }

    static func dose(sets: Int, reps: Int, seconds: Int?) -> String {
        if let seconds, seconds > 0, reps <= 1 { return "\(sets)\u{A0}×\u{A0}\(PlannedSessionFormat.durationSeconds(seconds).replacingOccurrences(of: " ", with: "\u{A0}"))" }
        return "\(sets)\u{A0}×\u{A0}\(reps)"
    }

    /// « 3 × 12 à 20 kg ».
    static func done(sets: Int, reps: Int, seconds: Int?, kilograms: Double?) -> String {
        let dose = dose(sets: sets, reps: reps, seconds: seconds)
        guard let kilograms, kilograms > 0 else { return dose }
        return String(localized: "\(dose) à \(GuidedStrengthSetTarget.kilograms(kilograms))")
    }

    static func dose(_ exercise: StrengthExerciseDraft) -> String { dose(sets: exercise.sets, reps: exercise.reps, seconds: exercise.durationSec) }

    static func load(_ exercise: StrengthExerciseDraft) -> String? {
        let kilograms = exercise.weightKg.flatMap { $0 > 0 ? GuidedStrengthSetTarget.kilograms($0) : nil }
        let words = [kilograms, exercise.perSide ? String(localized: "par côté") : nil].compactMap(\.self)
        return words.isEmpty ? nil : words.joined(separator: ", ")
    }
}

/// Shorter versions of a strength session, timed on what its own sets and rests take.
enum SteelLiftReading {
    /// A repetition takes about three seconds; a set, its rest.
    static func seconds(of exercise: StrengthExerciseDraft) -> Double {
        let work = (exercise.durationSec ?? 0) > 0 && exercise.reps <= 1 ? Double(exercise.durationSec ?? 0) : Double(exercise.reps) * 3
        return Double(exercise.sets) * (work * (exercise.perSide ? 2 : 1) + Double(exercise.restSec.flatMap { $0 > 0 ? $0 : nil } ?? GuidedRestPolicy.defaultSec))
    }

    struct Version {
        var draft: PlannedSessionDraft
        var minutes: Int
        var effect: String
    }

    static func shorter(_ draft: PlannedSessionDraft) -> [Version] {
        guard let was = draft.durationMin, was >= 20 else { return [] }
        let whole = draft.exercises.filter(\.isNamed)
        let before = whole.reduce(0) { $0 + seconds(of: $1) }
        guard before > 0 else { return [] }
        func version(_ exercises: [StrengthExerciseDraft], _ effect: String) -> Version? {
            let share = exercises.reduce(0) { $0 + seconds(of: $1) } / before
            let minutes = Int((Double(was) * share / 5).rounded()) * 5
            guard minutes >= 10, minutes < was else { return nil }
            var next = draft
            (next.exercises, next.durationMin) = (exercises, minutes)
            return Version(draft: next, minutes: minutes, effect: effect)
        }
        var versions: [Version] = []
        if whole.contains(where: { $0.sets > 1 }) {
            let lighter = whole.map { exercise in
                var exercise = exercise
                exercise.sets = max(1, exercise.sets - 1)
                return exercise
            }
            versions += [version(lighter, String(localized: "Une série de moins partout"))].compactMap(\.self)
        }
        let count = min(4, (whole.count + 1) / 2)
        if whole.count > 2 {
            let kept = Set(whole.sorted { weight($0) > weight($1) }.prefix(count).map(\.id))
            versions += [version(whole.filter { kept.contains($0.id) }, String(localized: "Les \(count) principaux"))].compactMap(\.self)
        }
        // Two versions of one length are one choice.
        return versions.enumerated().filter { at, version in !versions[..<at].contains { $0.minutes == version.minutes } }.map(\.element)
    }

    /// What matters most in it: what is loaded, then what is done the most.
    private static func weight(_ exercise: StrengthExerciseDraft) -> Double {
        (exercise.weightKg ?? 0) * 10 + (exercise.reps > 1 ? 10 : 0) + Double(exercise.sets)
    }
}

/// The exercises of a session to come, in the order they are done. Each opens its own page.
struct SteelLiftPlan: View {
    let exercises: [StrengthExerciseDraft]
    let open: (StrengthExerciseDraft) -> Void

    var body: some View {
        VStack(spacing: 2) {
            ForEach(exercises) { exercise in
                Button { open(exercise) } label: {
                    SteelLiftRow(name: exercise.name, catalogId: exercise.exerciseCatalogId, note: note(exercise)) {
                        SteelItemValue(text: SteelLiftWords.dose(exercise))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Comment faire, ton évolution, les muscles")
            }
        }
        .task { await SteelMill.warm() }
    }

    /// « 22,5 kg, descends en 3 secondes. »
    private func note(_ exercise: StrengthExerciseDraft) -> String? {
        let load = SteelLiftWords.load(exercise)
        let words = [load, load == nil ? exercise.notes : exercise.notes?.lowercasedFirst].compactMap(\.self).filter { !$0.isEmpty }
        return words.isEmpty ? nil : words.joined(separator: ", ")
    }
}

/// An exercise on one line, its picture before it.
struct SteelLiftRow<Trailing: View>: View {
    let name: String
    var catalogId: String?
    var note: String?
    var size: CGFloat = 64
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
        HStack(spacing: 14) {
            ExerciseThumbView(catalogId: catalogId, name: name, size: size)
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(SteelLiftWords.name(name)).font(SteelType.row).tracking(-0.4).lineLimit(2)
                    if let note { Text(note).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate) }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing.layoutPriority(1)
            }
        }
        .frame(minHeight: size + 16)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
