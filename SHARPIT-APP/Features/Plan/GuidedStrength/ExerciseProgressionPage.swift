import Charts
import SwiftUI

/// « Progression » of one exercise, pushed from its card in the guided session: its picture and
/// name over `ExerciseProgressionContent`.
struct ExerciseProgressionPage: View {
    let name: String
    let tokenProvider: () async throws -> String
    var preloaded: [V1ExerciseSession]?

    /// `preloaded` skips the read: the Debug screen demo, which has no server.
    init(name: String, tokenProvider: @escaping () async throws -> String, preloaded: [V1ExerciseSession]? = nil) {
        self.name = name
        self.tokenProvider = tokenProvider
        self.preloaded = preloaded
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                if let motion = ExerciseMotionLibrary.motion(name: name) {
                    ExerciseMannequinView(motion: motion)
                        .frame(maxWidth: .infinity)
                        .frame(height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: SharpitRadius.panel, style: .continuous))
                }
                Text(name)
                    .font(SharpitTypography.system(size: 28, weight: .semibold, relativeTo: .title))
                    .tracking(-0.5)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                ExerciseProgressionContent(name: name, tokenProvider: tokenProvider, preloaded: preloaded)
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.vertical, SharpitSpacing.md)
        }
        .navigationTitle("Évolution")
    }
}

/// The days an exercise was done: the best load (or the longest hold) of each as a line, then
/// every day's sets, newest first. Read from the sets already logged
/// (`/api/v1/strength-exercises/progression`, under each of the exercise's spellings). Laid in a
/// page that scrolls: its own page, or the « Historique » of the exercise's sheet.
struct ExerciseProgressionContent: View {
    let name: String
    let tokenProvider: () async throws -> String

    @State private var phase: Phase
    private var preloaded: [V1ExerciseSession]?

    init(name: String, tokenProvider: @escaping () async throws -> String, preloaded: [V1ExerciseSession]? = nil) {
        self.name = name
        self.tokenProvider = tokenProvider
        // What was read before shows at once; the server is asked again behind it.
        let known = preloaded ?? StrengthLibraryStore.shared.cachedProgression(of: name)
        _phase = State(initialValue: known.map(Phase.loaded) ?? .loading)
        self.preloaded = preloaded
    }

    enum Phase: Equatable {
        case loading
        case loaded([V1ExerciseSession])
        case failed(String)
    }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 160)
            case let .failed(message):
                SharpitStateMessage.failed(message) { Task { await load() } }
                    .embedded()
            case let .loaded(sessions):
                content(sessions)
            }
        }
        .task {
            guard preloaded == nil else { return }
            await load()
        }
    }

    private func content(_ sessions: [V1ExerciseSession]) -> some View {
        let points = ExerciseProgressionReadout.points(sessions)
        return VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            if let first = points.first {
                VStack(alignment: .leading, spacing: 4) {
                    Text(first.measure.title)
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                        .accessibilityAddTraits(.isHeader)
                    if let change = ExerciseProgressionReadout.change(points) {
                        Text(change)
                            .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                    } else if let only = points.last {
                        Text(ExerciseProgressionReadout.figure(only))
                            .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
            }
            if points.count >= 2 {
                chart(points)
            }
            let records = ExerciseProgressionReadout.records(sessions)
            if !records.isEmpty {
                Text("Records")
                    .font(SharpitTypography.sectionTitle)
                    .tracking(SharpitTypography.sectionTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                    .padding(.top, SharpitSpacing.xs)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 0) {
                    CliniqueDivider()
                    ForEach(records) { record in
                        recordRow(record)
                        CliniqueDivider()
                    }
                }
            }
            if !sessions.isEmpty {
                Text("Séances")
                    .font(SharpitTypography.sectionTitle)
                    .tracking(SharpitTypography.sectionTitleTracking)
                    .foregroundStyle(SharpitColor.foreground)
                    .padding(.top, SharpitSpacing.xs)
                    .accessibilityAddTraits(.isHeader)
            }
            if sessions.isEmpty {
                Text("Aucune série enregistrée sur cet exercice.")
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    CliniqueDivider()
                    ForEach(sessions.reversed()) { session in
                        sessionRow(session)
                        CliniqueDivider()
                    }
                }
            }
        }
    }

    private func chart(_ points: [ExerciseProgressionReadout.Point]) -> some View {
        Chart(points) { point in
            LineMark(x: .value("Jour", point.date), y: .value(point.measure.title, point.value))
                .foregroundStyle(SharpitChartStyle.line)
                .lineStyle(StrokeStyle(lineWidth: SharpitChartStyle.lineWidth, lineCap: .round, lineJoin: .round))
            PointMark(x: .value("Jour", point.date), y: .value(point.measure.title, point.value))
                .symbol { SharpitChartPoint() }
        }
        // A load read from zero flattens every change; the points keep clear of the edges.
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXScale(range: .plotDimension(padding: 12))
        .sharpitChartAxes()
        .frame(height: 180)
        .accessibilityLabel(ExerciseProgressionReadout.change(points) ?? String(localized: "Évolution"))
    }

    /// « Charge max · 🏆 80 kg × 5 · 12 nov. », then the 2nd and 3rd best under it.
    private func recordRow(_ record: ExerciseProgressionReadout.Record) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                Text(record.title)
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                Spacer(minLength: SharpitSpacing.sm)
                if let top = record.entries.first {
                    Text("🏆 \(top.figure)")
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                        .foregroundStyle(SharpitColor.foreground)
                }
            }
            Text(record.entries.enumerated().map { index, entry in
                index == 0
                    ? ExerciseProgressionReadout.day(entry.date)
                    : String(localized: "\(index + 1)ᵉ \(entry.figure) · \(ExerciseProgressionReadout.day(entry.date))")
            }.joined(separator: "   "))
                .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote, digits: true))
                .foregroundStyle(SharpitColor.slate)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func sessionRow(_ session: V1ExerciseSession) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
            Text(ExerciseProgressionReadout.day(session.date))
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
                .foregroundStyle(SharpitColor.slate)
                .frame(width: 72, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(ExerciseProgressionReadout.lines(session).enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
                        .foregroundStyle(SharpitColor.foreground)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        do {
            let fresh = try await StrengthLibraryStore.shared.progression(of: name, tokenProvider: tokenProvider)
            if phase != .loaded(fresh) { phase = .loaded(fresh) }
        } catch is CancellationError {
            return
        } catch {
            // Days already on screen stay; only a page with nothing yet says it failed.
            if case .loaded = phase { return }
            phase = .failed(SharpitErrorGuidance.message(for: error, subject: String(localized: "La progression")))
        }
    }
}

/// How an exercise's days read on its « Évolution ».
///
/// One figure a day, chosen once for the exercise (the athlete's call, 2026-11-28): the best load
/// alone drew a day of 80 kg × 5 above a day of 70 kg × 10 that was the stronger one, and the curve
/// read as noise. A loaded exercise is drawn by its estimated one-rep max — Epley, load × (1 + reps
/// / 30), the day's best set — which puts heavy-and-few and lighter-and-more on one scale. An
/// exercise never loaded is drawn by its best set's repetitions, a hold by its longest hold. The
/// sets themselves stay listed under the curve, as done.
enum ExerciseProgressionReadout {
    enum Measure: Equatable {
        case estimatedMax
        case reps
        case hold

        /// The curve's name, over it.
        var title: String {
            switch self {
            case .estimatedMax: String(localized: "1 RM estimé")
            case .reps: String(localized: "Meilleure série")
            case .hold: String(localized: "Maintien le plus long")
            }
        }
    }

    struct Point: Identifiable, Equatable {
        let date: Date
        let value: Double
        let measure: Measure
        var id: Date { date }
        var isHold: Bool { measure == .hold }
    }

    /// What an exercise is drawn by: its one-rep max once any set was loaded, else its reps, else
    /// its holds.
    static func measure(_ sessions: [V1ExerciseSession]) -> Measure {
        let blocks = sessions.flatMap(\.blocks).filter { !$0.isWarmup }
        if blocks.contains(where: { ($0.weightKg ?? 0) > 0 && $0.reps > 0 }) { return .estimatedMax }
        if blocks.contains(where: { $0.reps > 1 && ($0.durationSec ?? 0) <= 0 }) { return .reps }
        return .hold
    }

    /// Epley's estimate; a single repetition is its own maximum.
    static func estimatedMax(kg: Double, reps: Int) -> Double {
        reps <= 1 ? kg : kg * (1 + Double(reps) / 30)
    }

    /// One point a day, in the exercise's measure; a day without it (unloaded, untimed) is left out.
    static func points(_ sessions: [V1ExerciseSession]) -> [Point] {
        let measure = measure(sessions)
        return sessions.compactMap { session in
            guard let date = APIDate.day(session.date) else { return nil }
            let value: Double? = switch measure {
            case .estimatedMax:
                session.workBlocks.compactMap { block in
                    guard let kg = block.weightKg, kg > 0, block.reps > 0 else { return nil }
                    return estimatedMax(kg: kg, reps: block.reps)
                }.max()
            case .reps:
                session.workBlocks.filter { ($0.durationSec ?? 0) <= 0 }.map { Double($0.reps) }.filter { $0 > 0 }.max()
            case .hold:
                session.bestDurationSec.flatMap { $0 > 0 ? Double($0) : nil }
            }
            return value.map { Point(date: date, value: $0, measure: measure) }
        }
    }

    /// « 62 kg → 70 kg depuis le 1 oct. », nil with fewer than two days to compare.
    static func change(_ points: [Point]) -> String? {
        guard let first = points.first, let last = points.last, points.count >= 2 else { return nil }
        let since = first.date.formatted(.dateTime.day().month(.abbreviated))
        return String(localized: "\(figure(first)) → \(figure(last)) depuis le \(since)")
    }

    static func figure(_ point: Point) -> String {
        switch point.measure {
        case .estimatedMax: GuidedStrengthSetTarget.kilograms(point.value.rounded())
        case .reps: String(localized: "\(Int(point.value)) rép.")
        case .hold: PlannedSessionFormat.durationSeconds(Int(point.value))
        }
    }

    /// One kind of record and its three best days, each day counted once by its best set.
    struct Record: Equatable, Identifiable {
        enum Kind: CaseIterable { case heaviest, estimatedMax, bestSet }
        struct Entry: Equatable {
            let date: String
            let value: Double
            let figure: String
        }

        let kind: Kind
        let entries: [Entry]
        var id: Kind { kind }

        var title: String {
            switch kind {
            case .heaviest: String(localized: "Charge max")
            case .estimatedMax: String(localized: "1 RM estimé")
            case .bestSet: String(localized: "Meilleure série")
            }
        }
    }

    static let recordDepth = 3

    /// The heaviest set, the best one-rep max and the biggest set (reps × kg), top three days each.
    /// Only for a loaded exercise: an unloaded one has its curve and nothing to rank by load.
    static func records(_ sessions: [V1ExerciseSession]) -> [Record] {
        guard measure(sessions) == .estimatedMax else { return [] }
        return Record.Kind.allCases.compactMap { kind in
            let best: [(date: String, value: Double, figure: String)] = sessions.compactMap { session in
                let candidates: [(Double, String)] = session.workBlocks.compactMap { block in
                    guard let kg = block.weightKg, kg > 0, block.reps > 0 else { return nil }
                    switch kind {
                    case .heaviest:
                        return (kg, String(localized: "\(GuidedStrengthSetTarget.kilograms(kg)) × \(block.reps)"))
                    case .estimatedMax:
                        let max = estimatedMax(kg: kg, reps: block.reps)
                        return (max, GuidedStrengthSetTarget.kilograms(max.rounded()))
                    case .bestSet:
                        let volume = kg * Double(block.reps)
                        return (volume, String(localized: "\(block.reps) × \(GuidedStrengthSetTarget.kilograms(kg))"))
                    }
                }
                return candidates.max { $0.0 < $1.0 }.map { (session.date, $0.0, $0.1) }
            }
            // Ties go to the earlier day: a record is set once, then equalled.
            let ranked = best.sorted { $0.value != $1.value ? $0.value > $1.value : $0.date < $1.date }
                .prefix(recordDepth)
                .map { Record.Entry(date: $0.date, value: $0.value, figure: $0.figure) }
            return ranked.isEmpty ? nil : Record(kind: kind, entries: ranked)
        }
    }

    /// « 8 nov. »
    static func day(_ text: String) -> String {
        APIDate.day(text)?.formatted(.dateTime.day().month(.abbreviated)) ?? text
    }

    /// Each block of sets as the history writes it: « 3 × 8 · 60 kg ».
    static func lines(_ session: V1ExerciseSession) -> [String] {
        session.blocks.map { block in
            let line = StrengthHistoryReadout.block(sets: block.sets, reps: block.reps, weightKg: block.weightKg, durationSec: block.durationSec)
            let kind = StrengthSetKind(server: block.kind)
            return kind == .working ? line : "\(line) · \(kind.label.lowercased())"
        }
    }
}

extension V1ExerciseSession {
    /// The day's blocks without its warm-ups: they set no best (SHARPIT ADR-163).
    var workBlocks: [Block] { blocks.filter { !$0.isWarmup } }
}
