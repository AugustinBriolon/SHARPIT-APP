import SwiftUI

/// How a strength exercise reads: « 4 × 12 », « 2 × 1 min », then what it is done with.
enum SteelLiftWords {
    /// The coach often writes the movement twice, « Oiseau avec élastique (Band Pull-Apart) »: once is
    /// enough to read. The exercise keeps its whole name for the server.
    static func name(_ whole: String) -> String { ExerciseMediaCatalog.nameCandidates(whole).first ?? whole }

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

    /// The exercise the page opens on.
    static func main(of exercises: [StrengthExerciseDraft]) -> UUID? {
        exercises.filter(\.isNamed).enumerated().max { (weight($0.element), -$0.offset) < (weight($1.element), -$1.offset) }?.element.id
    }
}

/// The exercises of a session to come: one large, repeating its movement, the others in a list. A row
/// touched takes its place.
struct SteelLiftPlan: View {
    let exercises: [StrengthExerciseDraft]
    @Binding var picked: UUID?
    let doors: Namespace.ID
    let open: (StrengthExerciseDraft) -> Void

    private var shown: StrengthExerciseDraft? { exercises.first { $0.id == picked } ?? exercises.first }

    var body: some View {
        if let shown {
            VStack(alignment: .leading, spacing: 0) {
                if let key = ExerciseMotionLibrary.key(catalogId: shown.exerciseCatalogId, name: shown.name) {
                    SteelExerciseFigure(key: key).frame(height: 290)
                        .padding(.horizontal, -24)
                }
                Button { open(shown) } label: { title(shown) }
                    .buttonStyle(.plain)
                    .matchedTransitionSource(id: shown.id, in: doors)
                    .accessibilityHint("Comment faire, ton évolution, les muscles")
                    .padding(.top, 6)
                VStack(spacing: 2) {
                    ForEach(exercises.filter { $0.id != shown.id }) { exercise in
                        Button { withAnimation(.smooth(duration: 0.4)) { picked = exercise.id } } label: {
                            SteelLiftRow(name: exercise.name, catalogId: exercise.exerciseCatalogId, note: SteelLiftWords.load(exercise)) {
                                SteelItemValue(text: SteelLiftWords.dose(exercise))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 20)
            }
        }
    }

    private func title(_ exercise: StrengthExerciseDraft) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(SteelLiftWords.name(exercise.name)).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.9).fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).opacity(0.6)
                Spacer(minLength: 8)
                Text(SteelLiftWords.dose(exercise)).font(SteelType.font(26, relativeTo: .title2)).tracking(-0.9).fixedSize()
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let cue = exercise.notes { Text(cue).fixedSize(horizontal: false, vertical: true) }
                Spacer(minLength: 0)
                if let load = SteelLiftWords.load(exercise) { Text(load).fixedSize() }
            }
            .font(SteelType.note)
            .opacity(0.8)
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
        .contentTransition(.opacity)
        .accessibilityElement(children: .combine)
    }
}

/// An exercise on one line, its picture before it.
struct SteelLiftRow<Trailing: View>: View {
    let name: String
    var catalogId: String?
    var note: String?
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
        HStack(spacing: 14) {
            SteelStill(name: name, catalogId: catalogId)
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(SteelLiftWords.name(name)).font(SteelType.row).tracking(-0.4).lineLimit(2)
                    if let note { Text(note).font(SteelType.font(14, relativeTo: .subheadline)).opacity(0.78) }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing.layoutPriority(1)
            }
        }
        .frame(minHeight: 80)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
