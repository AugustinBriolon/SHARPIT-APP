import SwiftUI

/// One exercise: how it is done, how the athlete has come along, what it works.
struct SteelExercisePage: View {
    let name: String
    var catalogId: String?
    let back: String
    /// What a session to come asks of it.
    var next: StrengthExerciseDraft?
    let tokenProvider: () async throws -> String

    @State private var view: Face
    @State private var isWriting = false
    @State private var days: [V1ExerciseSession]?
    @State private var failure: String?
    @Namespace private var doors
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
        name: String, catalogId: String? = nil, back: String, next: StrengthExerciseDraft? = nil, tokenProvider: @escaping () async throws -> String,
        view: Face = .how, days: [V1ExerciseSession]? = nil
    ) {
        self.name = name
        self.catalogId = catalogId
        self.back = back
        self.next = next
        self.tokenProvider = tokenProvider
        _view = State(initialValue: view)
        _days = State(initialValue: days)
    }

    var body: some View {
        SteelLeaf(small: about, back: back) {
            SteelSentence(SteelLiftWords.name(name), size: 30).padding(.top, 4)
            Picker("Voir", selection: $view.animation(.smooth(duration: 0.3))) {
                ForEach(Face.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .controlSize(.large)
            .padding(.top, 14)
            switch view {
            case .how: how
            case .progress: progress
            case .muscles: muscles
            }
        }
        .task { await read() }
        .fullScreenCover(isPresented: $isWriting) {
            SteelNotePage(name: name, key: key, tokenProvider: tokenProvider).navigationTransition(.zoom(sourceID: "note", in: doors))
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
    private func figure(_ heat: SteelMill.Heat? = nil, height: CGFloat = 320) -> some View {
        if let key { SteelExerciseFigure(key: key, heat: heat).frame(height: height).padding(.horizontal, -24) }
    }

    // MARK: - How

    /// The figure, the movement in a few lines; what surrounds it opens on demand.
    private var how: some View {
        let text = ExerciseHowToLibrary.howTo(catalogId: catalogId, name: name)
        return VStack(alignment: .leading, spacing: 0) {
            figure(height: 290)
            if let text {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(text.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Text(verbatim: "\(index + 1)").font(SteelType.font(17, weight: .medium)).monospacedDigit().opacity(0.6)
                            Text(step).font(SteelType.label).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 10)
            }
            VStack(alignment: .leading, spacing: 0) {
                film
                if let text {
                    SteelFoldedItem(name: String(localized: "Position de départ")) { Text(text.setup) }
                    SteelFoldedItem(name: String(localized: "Respiration")) { Text(text.breathing) }
                    SteelFoldedItem(name: String(localized: "À éviter")) {
                        VStack(alignment: .leading, spacing: 8) { ForEach(text.mistakes, id: \.self) { Text($0) } }
                    }
                }
                noteLine
            }
            .padding(.top, 22)
        }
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
        .matchedTransitionSource(id: "note", in: doors)
    }

    // MARK: - Progress

    @ViewBuilder
    private var progress: some View {
        let points = ExerciseProgressionReadout.points(days ?? [])
        VStack(alignment: .leading, spacing: 0) {
            if let days, !days.isEmpty {
                SteelFacts(facts: facts(days, points)).padding(.top, 22)
                if points.count > 1 {
                    SteelEvolution(points: points, next: points[0].measure == .estimatedMax ? asked : nil).frame(height: 150).padding(.top, 24)
                    HStack { Text(Self.day(points[0].date)); Spacer(); Text(Self.day(points[points.count - 1].date)) }.font(SteelType.caption).opacity(0.78).padding(.top, 6)
                }
                SteelHead(title: String(localized: "Tes séances")).padding(.top, 28)
                ForEach(days.reversed().prefix(20)) { day in
                    SteelItem(APIDate.day(day.date).map(Self.day) ?? day.date, day.workBlocks.map(Self.said).joined(separator: "\n"))
                }
            } else if let failure {
                Text(failure).font(SteelType.label).opacity(0.82).padding(.top, 26)
            } else if days == nil {
                SteelSentence(String(localized: "Je cherche tes séances"), size: 22).opacity(0.82).padding(.top, 26)
            } else {
                Text("Tu ne l’as pas encore fait. Ta première séance s’affichera ici.").font(SteelType.label).lineSpacing(2).opacity(0.82).padding(.top, 26)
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
        if let best = points.max(by: { $0.value < $1.value }) {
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

    private static func day(_ date: Date) -> String { date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale)) }

    private func read() async {
        days = days ?? StrengthLibraryStore.shared.cachedProgression(of: name)
        do {
            days = try await StrengthLibraryStore.shared.progression(of: name, tokenProvider: tokenProvider)
        } catch is CancellationError {
        } catch {
            if days == nil { failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "La progression")) }
        }
    }

    // MARK: - Muscles

    private var muscles: some View {
        let work = SteelMuscles.work(name: name, catalogId: catalogId)
        var heat: [SteelMuscles.Part: Double] = [:]
        for part in work.others.flatMap(SteelMuscles.parts) { heat[part] = 0.58 }
        for part in work.target.map(SteelMuscles.parts) ?? [] { heat[part] = 0.88 }
        return VStack(alignment: .leading, spacing: 0) {
            figure(.levels(heat), height: 340)
            if let target = work.target { SteelItem(ExerciseAnatomy.muscle(target.rawValue), String(localized: "surtout")) }
            ForEach(work.others, id: \.self) { SteelItem(ExerciseAnatomy.muscle($0.rawValue), String(localized: "aussi")) }
            if !work.isKnown { Text("Je ne sais pas encore quels muscles il travaille.").font(SteelType.label).opacity(0.82).padding(.top, 20) }
            if let details = ExerciseMediaCatalog.details(catalogId: catalogId, name: name) {
                SteelItem(String(localized: "Matériel"), details.equipment.lowercasedFirst).padding(.top, 14)
            }
        }
    }
}

/// One figure a day over time, filled downwards, the load to come as a dotted line.
private struct SteelEvolution: View {
    let points: [ExerciseProgressionReadout.Point]
    let next: Double?

    var body: some View {
        let ink = SteelInk.plum.color
        Canvas { context, size in
            guard let first = points.first, let last = points.last, last.date > first.date else { return }
            let values = points.map(\.value) + [next].compactMap(\.self)
            let low = values.min() ?? 0, high = values.max() ?? 1, span = max(high - low, high * 0.08, 0.1)
            func height(_ value: Double) -> Double { 6 + (size.height * 0.8 - 6) * (1 - (value - low) / span) }
            let spots = points.map { point in
                CGPoint(x: 4 + (size.width - 10) * point.date.timeIntervalSince(first.date) / last.date.timeIntervalSince(first.date), y: height(point.value))
            }
            var line = Path()
            line.move(to: spots[0])
            for (from, to) in zip(spots, spots.dropFirst()) {
                let middle = (from.x + to.x) / 2
                line.addCurve(to: to, control1: CGPoint(x: middle, y: from.y), control2: CGPoint(x: middle, y: to.y))
            }
            var veil = line
            veil.addLine(to: CGPoint(x: spots[spots.count - 1].x, y: size.height))
            veil.addLine(to: CGPoint(x: spots[0].x, y: size.height))
            veil.closeSubpath()
            context.fill(veil, with: .linearGradient(Gradient(colors: [ink.opacity(0.26), ink.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            if let next {
                var aim = Path()
                aim.move(to: CGPoint(x: 0, y: height(next)))
                aim.addLine(to: CGPoint(x: size.width, y: height(next)))
                context.stroke(aim, with: .color(.primary.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
            }
            let end = spots[spots.count - 1]
            let bead = Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8))
            context.fill(bead, with: .color(.white))
            context.stroke(bead, with: .color(.primary), lineWidth: 2)
        }
        .accessibilityElement()
        .accessibilityLabel(points.first?.measure.title ?? "")
        .accessibilityValue(ExerciseProgressionReadout.change(points) ?? "")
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
        SteelLeaf(small: String(localized: "\(SteelLiftWords.name(name)), ta note"), back: String(localized: "L’exercice")) {
            TextField("Ton repère", text: $text, axis: .vertical)
                .font(SteelType.font(30, relativeTo: .title)).tracking(-1.2).lineLimit(1...10).focused($isWriting).padding(.top, 16)
            Text("Un réglage, une gêne à surveiller : elle revient à chaque séance.").font(SteelType.label).lineSpacing(2).opacity(0.82).fixedSize(horizontal: false, vertical: true).padding(.top, 20)
            if let failure { Text(failure).font(SteelType.label).padding(.top, 14) }
            if let key {
                SteelExerciseFigure(key: key, hold: ExerciseMotionLibrary.file.motions[key]?.still ?? 0.5).frame(height: 260).padding(.horizontal, -24).padding(.top, 20)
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
