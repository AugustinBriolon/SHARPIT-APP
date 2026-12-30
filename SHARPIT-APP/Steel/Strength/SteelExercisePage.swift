import SwiftUI

/// One exercise: how it is done, how the athlete has come along, what it works.
struct SteelExercisePage: View {
    let name: String
    var catalogId: String?
    /// What a session to come asks of it.
    var next: StrengthExerciseDraft?
    let tokenProvider: () async throws -> String

    @State private var view: Face
    @State private var isWriting = false
    @State private var days: [V1ExerciseSession]?
    @State private var failure: String?
    @Environment(\.openURL) private var openURL

    enum Face: CaseIterable {
        case how, progress, muscles

        var name: String {
            switch self {
            case .how: String(localized: "Le geste")
            case .progress: String(localized: "Évolution")
            case .muscles: String(localized: "Muscles")
            }
        }
    }

    /// `days` are known already in a demo, which has no server to ask.
    init(
        name: String, catalogId: String? = nil, next: StrengthExerciseDraft? = nil, tokenProvider: @escaping () async throws -> String,
        view: Face = .how, days: [V1ExerciseSession]? = nil
    ) {
        self.name = name
        self.catalogId = catalogId
        self.next = next
        self.tokenProvider = tokenProvider
        _view = State(initialValue: view)
        _days = State(initialValue: days)
    }

    var body: some View {
        SteelLeaf(small: about) {
            SteelSentence(SteelLiftWords.name(name), size: 30).padding(.top, SharpitSpacing.xxs)
            Picker("Voir", selection: $view.animation(.smooth(duration: 0.3))) {
                ForEach(Face.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .controlSize(.large)
            .padding(.top, SharpitSpacing.md)
            switch view {
            case .how: how
            case .progress: progress
            case .muscles: muscles
            }
        }
        .task { await read() }
        .steelSheet(isPresented: $isWriting) {
            SteelNotePage(name: name, key: key, tokenProvider: tokenProvider)
        }
    }

    /// « Quadriceps, kettlebell ».
    private var about: String {
        let muscle = SteelMuscles.work(name: name, catalogId: catalogId).target.map { ExerciseAnatomy.muscle($0.rawValue) }
        let gear = ExerciseMediaCatalog.details(catalogId: catalogId, name: name)?.equipment.lowercasedFirst
        return [muscle, gear].compactMap(\.self).joined(separator: ", ")
    }

    private var key: String? { ExerciseMotionLibrary.key(catalogId: catalogId, name: name) }

    @ViewBuilder
    private func figure(height: CGFloat = 320) -> some View {
        if let key { SteelExerciseFigure(key: key).frame(height: height).padding(.horizontal, -24) }
    }

    // MARK: - How

    /// The figure, what the session asks, then the movement from its first stance to its last mistake:
    /// nothing one needs under the bar waits behind a fold.
    private var how: some View {
        VStack(alignment: .leading, spacing: 0) {
            figure(height: 290)
            if key != nil {
                Label("Fais glisser pour tourner autour", systemImage: "arrow.left.and.right")
                    .font(SteelType.caption).foregroundStyle(SharpitColor.slate).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.xxs)
                    .accessibilityHidden(true)
            }
            if let next { ask(next).padding(.top, SharpitSpacing.lg) }
            if let text = ExerciseHowToLibrary.howTo(catalogId: catalogId, name: name) {
                SteelHead(title: String(localized: "Le mouvement")).padding(.top, SharpitSpacing.xl)
                SteelMoveSteps(steps: [text.setup] + text.steps).padding(.top, SharpitSpacing.md)
                aside(String(localized: "Respiration"), symbol: "wind", [text.breathing])
                aside(String(localized: "À éviter"), symbol: "xmark", text.mistakes)
            }
            VStack(alignment: .leading, spacing: 0) {
                film
                noteLine
                BodyCredit().padding(.top, SharpitSpacing.lg)
            }
            .padding(.top, SharpitSpacing.lg)
        }
    }

    /// « 4 × 12, 22,5 kg, 1 min 30 », and the coach's word on it.
    private func ask(_ next: StrengthExerciseDraft) -> some View {
        var facts = [(value: SteelLiftWords.dose(next), name: next.perSide ? String(localized: "par côté") : String(localized: "à faire"))]
        if let kilograms = next.weightKg, kilograms > 0 { facts.append((GuidedStrengthSetTarget.kilograms(kilograms), String(localized: "charge"))) }
        if let rest = next.restSec, rest > 0 { facts.append((PlannedSessionFormat.durationSeconds(rest), String(localized: "repos"))) }
        return VStack(alignment: .leading, spacing: 12) {
            SteelFacts(facts: facts)
            if let words = next.notes, !words.isEmpty { Text(words).font(SteelType.label).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func aside(_ title: String, symbol: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SteelHead(title: title)
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(SharpitColor.slate).frame(width: 26).accessibilityHidden(true)
                    Text(line).font(SteelType.label).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, SharpitSpacing.xl)
    }

    private var film: some View {
        Button { if let url = ExerciseGuideReadout.youTubeSearchURL(name) { openURL(url) } } label: {
            HStack(spacing: 12) {
                Image(.Provider.youTube).resizable().scaledToFit().frame(width: 34, height: 34).accessibilityHidden(true)
                SteelItem(name: String(localized: "Voir le geste filmé"), note: "YouTube") {
                    Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold)).opacity(0.6)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Ouvre une recherche YouTube")
    }

    private var noteLine: some View {
        let note = StrengthLibraryStore.shared.athleteNote(of: name)
        return Button { isWriting = true } label: {
            SteelItem(name: String(localized: "Ta note"), note: note ?? String(localized: "Un réglage, une gêne à surveiller")) {
                Image(systemName: "pencil").font(.system(size: 15, weight: .semibold)).opacity(0.6)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Progress

    @ViewBuilder
    private var progress: some View {
        let points = ExerciseProgressionReadout.points(days ?? [])
        VStack(alignment: .leading, spacing: 0) {
            if let days, !days.isEmpty {
                SteelFacts(facts: facts(days, points)).padding(.top, SharpitSpacing.lg)
                if points.count > 1 {
                    SteelEvolution(points: points, next: points[0].measure == .estimatedMax ? asked : nil) { date in
                        days.first { APIDate.day($0.date) == date }.map { $0.workBlocks.map(Self.said).joined(separator: ", ") }
                    }
                    .padding(.top, SharpitSpacing.xl)
                }
                SteelHead(title: String(localized: "Tes séances")).padding(.top, SharpitSpacing.xl)
                ForEach(days.reversed().prefix(20)) { day in
                    SteelItem(APIDate.day(day.date).map(SteelEvolution.day) ?? day.date, day.workBlocks.map(Self.said).joined(separator: "\n"))
                }
            } else if let failure {
                Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg)
            } else if days == nil {
                SteelSentence(String(localized: "Je cherche tes séances"), size: 22).opacity(0.82).padding(.top, SharpitSpacing.lg)
            } else {
                Text("Tu ne l’as pas encore fait. Ta première séance s’affichera ici.").font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg)
            }
        }
    }

    private func facts(_ days: [V1ExerciseSession], _ points: [ExerciseProgressionReadout.Point]) -> [(value: String, name: String)] {
        var facts: [(value: String, name: String)] = []
        if let last = days.last {
            if let kilograms = last.bestWeightKg, kilograms > 0 {
                facts.append((GuidedStrengthSetTarget.kilograms(kilograms), String(localized: "la dernière fois")))
            } else if let block = last.workBlocks.first {
                facts.append((Self.said(block), String(localized: "la dernière fois")))
            }
        }
        if let next = next?.weightKg, next > 0 { facts.append((GuidedStrengthSetTarget.kilograms(next), String(localized: "la prochaine"))) }
        // With a curve, each session's figure is read on it.
        if points.count == 1, let best = points.first {
            facts.append((ExerciseProgressionReadout.figure(best), best.measure == .estimatedMax ? String(localized: "max estimé") : String(localized: "ta meilleure")))
        }
        return facts
    }

    /// What it would take at its best, on the curve's own scale.
    private var asked: Double? {
        next.flatMap { next in next.weightKg.flatMap { $0 > 0 ? ExerciseProgressionReadout.estimatedMax(kg: $0, reps: next.reps) : nil } }
    }

    private static func said(_ block: V1ExerciseSession.Block) -> String {
        SteelLiftWords.done(sets: block.sets, reps: block.reps, seconds: block.durationSec, kilograms: block.weightKg)
    }

    private func read() async {
        days = days ?? StrengthLibraryStore.shared.cachedProgression(of: name)
        if days == nil { days = await SharpitLastAnswer.recalled { try await StrengthLibraryStore.shared.progression(of: name, tokenProvider: tokenProvider) } }
        do {
            days = try await SharpitLastAnswer.keeping { try await StrengthLibraryStore.shared.progression(of: name, tokenProvider: tokenProvider) }
        } catch is CancellationError {
        } catch {
            if days == nil { failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "La progression")) }
        }
    }

    // MARK: - Muscles

    private func row(_ muscle: Muscle, _ rank: String, level: Double) -> some View {
        HStack(spacing: 12) {
            SteelMuscleSign(muscle: muscle, percent: SteelMuscleLoad(muscle: muscle, share: level).percent)
            SteelItem(ExerciseAnatomy.muscle(muscle.rawValue), rank)
        }
    }

    private var muscles: some View {
        let work = SteelMuscles.work(name: name, catalogId: catalogId)
        var levels: [Muscle: Double] = [:]
        for muscle in work.others { levels[muscle] = 0.6 }
        if let target = work.target { levels[target] = 0.88 }
        return VStack(alignment: .leading, spacing: 0) {
            SteelBodyFigure(muscles: levels).frame(height: 380)
            if let target = work.target { row(target, String(localized: "surtout"), level: 1) }
            // As in a session: what is only called on counts for 0.4 of what is worked.
            ForEach(work.others, id: \.self) { row($0, String(localized: "aussi"), level: 0.4) }
            if !work.isKnown { Text("Je ne sais pas encore quels muscles il travaille.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
            if let details = ExerciseMediaCatalog.details(catalogId: catalogId, name: name) {
                SteelItem(String(localized: "Matériel"), details.equipment.lowercasedFirst).padding(.top, SharpitSpacing.md)
            }
        }
    }
}

/// The movement on one vertical line, stance first.
private struct SteelMoveSteps: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 14) {
                    Text(verbatim: "\(index + 1)").font(SteelType.fixed(13, weight: .semibold)).monospacedDigit()
                        .frame(width: 26, height: 26).background(SharpitColor.tile, in: .circle)
                    Text(step).font(SteelType.label).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
                        .padding(.bottom, index == steps.count - 1 ? 0 : 18)
                }
                .background(alignment: .topLeading) {
                    if index < steps.count - 1 { Rectangle().fill(SharpitColor.divider).frame(width: 2).padding(.leading, 12).padding(.top, 26) } // aligned: under the disc
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The note an exercise keeps from one session to the next.
struct SteelNotePage: View {
    let name: String
    let key: String?
    let tokenProvider: () async throws -> String

    @State private var text = ""
    @State private var isSaving = false
    @State private var failure: String?
    @FocusState private var isWriting: Bool
    @Environment(\.dismiss) private var dismiss

    private var kept: String { StrengthLibraryStore.shared.athleteNote(of: name) ?? "" }

    var body: some View {
        SteelLeaf(small: String(localized: "\(SteelLiftWords.name(name)), ta note")) {
            TextField("Ton repère", text: $text, axis: .vertical)
                .font(SteelType.font(30, relativeTo: .title)).tracking(-1.2).lineLimit(1...10).focused($isWriting).padding(.top, SharpitSpacing.md)
            Text("Un réglage, une gêne à surveiller : elle revient à chaque séance.").font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.lg)
            if let failure { Text(failure).font(SteelType.label).padding(.top, SharpitSpacing.md) }
            if let key {
                SteelExerciseFigure(key: key, hold: ExerciseMotionLibrary.file.motions[key]?.still ?? 0.5).frame(height: 260).padding(.horizontal, -24).padding(.top, SharpitSpacing.lg)
            }
        } action: {
            Button("Garder", action: save).buttonStyle(.steelTempered).disabled(isSaving || text.trimmingCharacters(in: .whitespacesAndNewlines) == kept)
        }
        .onAppear {
            text = kept
            isWriting = true
        }
    }

    private func save() {
        isSaving = true
        failure = nil
        Task {
            defer { isSaving = false }
            do {
                try await StrengthLibraryStore.shared.saveNote(name: name, note: text, tokenProvider: tokenProvider)
                dismiss()
            } catch {
                failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "La note"))
            }
        }
    }
}
