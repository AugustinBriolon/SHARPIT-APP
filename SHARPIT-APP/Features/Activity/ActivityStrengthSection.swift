import SwiftUI

/// A strength session's exercises as they were done, in order: each with its blocks of sets,
/// read at a glance — « 4 × 8 · 60 kg », « 3 × 45 s », « 3 × 12 » without a load.
nonisolated struct StrengthExerciseReadout: Equatable, Identifiable, Sendable {
    let exercise: String
    /// One line per block of identical sets, in the order the server sent them.
    let lines: [String]
    /// Kilograms moved (sets × reps × load); nil when nothing carried a load.
    let volumeKg: Double?

    var id: String { exercise }

    static func exercises(from sets: [V1ActivityStrengthSet]) -> [StrengthExerciseReadout] {
        var order: [String] = []
        var blocks: [String: [V1ActivityStrengthSet]] = [:]
        for set in sets {
            let name = set.exercise.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            if blocks[name] == nil { order.append(name) }
            blocks[name, default: []].append(set)
        }
        return order.map { name in
            let rows = blocks[name] ?? []
            let loaded = rows.compactMap { row in row.weightKg.map { Double(row.sets * row.reps) * $0 } }
            return StrengthExerciseReadout(
                exercise: name,
                lines: rows.map(line),
                volumeKg: loaded.isEmpty ? nil : loaded.reduce(0, +)
            )
        }
    }

    static func line(_ set: V1ActivityStrengthSet) -> String {
        let effort = set.reps > 0 ? "\(set.reps)" : set.durationSec.map(seconds) ?? "–"
        let head = "\(set.sets) × \(effort)"
        guard let weight = set.weightKg, weight > 0 else { return head }
        return "\(head) · \(kilograms(weight))"
    }

    static func kilograms(_ value: Double) -> String {
        GuidedStrengthSetTarget.kilograms(value)
    }

    private static func seconds(_ value: Int) -> String {
        value >= 60 && value % 60 == 0 ? "\(value / 60) min" : "\(value) s"
    }
}

/// The session's exercises in the page's language (the athlete's call, 2026-11-29): a section head
/// with the count and the total volume, then a line per exercise — its picture leading (the
/// mannequin, or the sport's glyph where none exists), its name over its blocks of sets, its volume
/// trailing — between hairlines. No ordinal: the order reads down the page.
struct ActivityStrengthSection: View {
    let exercises: [StrengthExerciseReadout]
    /// The exercises that reached their best load ever this session: a gold « Record » under them.
    var records: Set<String> = []
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var totalVolume: Double? {
        let volumes = exercises.compactMap(\.volumeKg)
        return volumes.isEmpty ? nil : volumes.reduce(0, +)
    }

    private var summary: String {
        let count = exercises.count == 1 ? String(localized: "1 exercice") : String(localized: "\(exercises.count) exercices")
        guard let totalVolume else { return count }
        return "\(count) · \(GuidedStrengthSetTarget.volumeFigure(totalVolume)) kg"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ActivitySectionHeader(title: String(localized: "Exercices"), trailing: summary)
            VStack(spacing: 0) {
                ForEach(Array(exercises.enumerated()), id: \.element.id) { index, exercise in
                    if index > 0 { CliniqueDivider().padding(.leading, 68) }
                    row(exercise)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ exercise: StrengthExerciseReadout) -> some View {
        HStack(alignment: .center, spacing: 14) {
            picture(exercise)
            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.exercise)
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                Text(exercise.lines.joined(separator: " · "))
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .subheadline, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
                if records.contains(exercise.exercise) {
                    Text("🏆 Record")
                        .font(SharpitTypography.system(size: 12, weight: .semibold, relativeTo: .caption))
                        .foregroundStyle(SharpitColor.foreground)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 22)
                        .background(SharpitSportTone.hue(for: .bike).opacity(0.18), in: Capsule())
                        .padding(.top, 2)
                }
                if dynamicTypeSize.isAccessibilitySize, let volume = exercise.volumeKg {
                    volumeFigure(volume)
                }
            }
            Spacer(minLength: 8)
            if !dynamicTypeSize.isAccessibilitySize, let volume = exercise.volumeKg {
                volumeFigure(volume)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    /// The exercise's mannequin on its tile, or the strength glyph in the sport's hue in the same slot,
    /// so every name starts at the same x.
    @ViewBuilder
    private func picture(_ exercise: StrengthExerciseReadout) -> some View {
        if ExerciseMotionLibrary.motion(name: exercise.exercise) != nil
            || ExerciseMediaCatalog.resolveCatalogId(name: exercise.exercise) != nil {
            ExerciseThumbView(name: exercise.exercise, size: 54)
        } else {
            Image(systemName: V1ActivityType.strength.symbolName)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(SharpitSportTone.hue(for: .strength))
                .frame(width: 54, height: 54)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    /// « 600 kg »: the figure bold, its unit muted.
    private func volumeFigure(_ kilograms: Double) -> some View {
        (Text(GuidedStrengthSetTarget.volumeFigure(kilograms))
            .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
            .foregroundStyle(SharpitColor.foreground)
            + Text(" kg")
            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
            .foregroundStyle(SharpitColor.slate))
            .lineLimit(1)
    }
}
