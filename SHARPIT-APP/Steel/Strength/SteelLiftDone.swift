import SwiftUI

/// What was lifted, exercise by exercise, beside what it is compared to.
struct SteelLiftReport: Equatable {
    struct Line: Identifiable, Hashable {
        var name: String
        var catalogId: String?
        var done: String
        var reference: String?
        var id: String { name }
    }

    var lines: [Line]
    /// Asked, never done.
    var missed: [Line]
    var sets: Int
    var kilograms: Double

    init(_ sets: [V1ActivityStrengthSet], asked: [StrengthExerciseDraft] = [], last: [V1ActivityStrengthSet] = []) {
        let done = Self.grouped(sets)
        let asks = Dictionary(asked.filter(\.isNamed).map { (StrengthExerciseKey.of($0.name), $0) }, uniquingKeysWith: { first, _ in first })
        let before = Dictionary(Self.grouped(last).map { (StrengthExerciseKey.of($0.name), $0.blocks) }, uniquingKeysWith: { first, _ in first })
        lines = done.map { exercise in
            let key = StrengthExerciseKey.of(exercise.name)
            let reference = asks[key].map { String(localized: "prévu \(SteelLiftWords.dose($0))") } ?? before[key].map { String(localized: "contre \(Self.said($0))") }
            return Line(name: exercise.name, catalogId: exercise.blocks.lazy.compactMap(\.exerciseCatalogId).first, done: Self.said(exercise.blocks), reference: reference)
        }
        let names = Set(done.map { StrengthExerciseKey.of($0.name) })
        missed = asked.filter { $0.isNamed && !names.contains(StrengthExerciseKey.of($0.name)) }.map {
            Line(name: $0.name, catalogId: $0.exerciseCatalogId, done: String(localized: "pas fait"), reference: String(localized: "prévu \(SteelLiftWords.dose($0))"))
        }
        let work = sets.filter { StrengthSetKind(server: $0.kind) != .warmup }
        self.sets = work.reduce(0) { $0 + $1.sets }
        kilograms = work.reduce(0) { $0 + Double($1.sets * $1.reps) * ($1.weightKg ?? 0) }
    }

    private static func said(_ blocks: [V1ActivityStrengthSet]) -> String {
        blocks.map { SteelLiftWords.done(sets: $0.sets, reps: $0.reps, seconds: $0.durationSec, kilograms: $0.weightKg) }.joined(separator: "\n")
    }

    private static func grouped(_ sets: [V1ActivityStrengthSet]) -> [(name: String, blocks: [V1ActivityStrengthSet])] {
        var order: [String] = []
        var blocks: [String: [V1ActivityStrengthSet]] = [:]
        for set in sets {
            let name = set.exercise.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            if blocks[name] == nil { order.append(name) }
            blocks[name, default: []].append(set)
        }
        return order.map { ($0, blocks[$0] ?? []) }
    }
}

/// The exercises done, each opening its own page.
struct SteelLiftLines: View {
    let report: SteelLiftReport
    /// What was lifted, to tell a best load ever.
    let sets: [V1ActivityStrengthSet]
    let tokenProvider: () async throws -> String
    @State private var looked: SteelLiftReport.Line?

    private var records: Set<String> {
        ActivityWinsReadout.strengthRecords(sets) { name in
            StrengthLibraryStore.shared.history(of: name).flatMap { known in known.best.weightKg.map { ($0, known.sessions) } }
        }
    }

    var body: some View {
        let records = records
        VStack(spacing: 0) {
            ForEach(report.lines + report.missed) { line in
                if line.id != (report.lines + report.missed).first?.id { CliniqueDivider() }
                Button { looked = line } label: {
                    SteelLiftRow(name: line.name, catalogId: line.catalogId, size: 46) {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(line.done).font(SteelType.font(16, weight: .medium)).tracking(-0.3).monospacedDigit().multilineTextAlignment(.trailing)
                            if let reference = line.reference { Text(reference).font(SteelType.caption).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.trailing) }
                            if records.contains(line.name) {
                                HStack(spacing: 4) {
                                    Image(systemName: "trophy.fill").foregroundStyle(SteelInk.gold.color)
                                    Text("Record")
                                }
                                .font(SteelType.caption)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .task { await StrengthLibraryStore.shared.load(tokenProvider: tokenProvider) }
        .task { await SteelMill.warm() }
        .steelPush(item: $looked) { line in
            SteelExercisePage(name: line.name, catalogId: line.catalogId, tokenProvider: tokenProvider)
        }
    }
}
