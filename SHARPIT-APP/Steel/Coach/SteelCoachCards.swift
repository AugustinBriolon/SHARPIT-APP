import SwiftUI

/// The figures the coach read, laid in its answer as the pages they come from show them.
struct SteelCard: View {
    let card: CoachDataCard
    let open: SteelOpener

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch card {
            case .dayScores(let day): scores(day)
            case .sleepVsReadiness(_, let points): nights(points)
            case .targetBand(_, let band, _): target(band)
            case .nutritionDay(let day): eaten(day)
            case .trainingLoad(let load): form(load)
            case .weekAhead(let days): week(days)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func figure(_ value: String, _ words: String) -> some View {
        SteelWordFlow(gap: 10) {
            SteelSentence(value, size: 34)
            Text(words).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).frame(minHeight: 44, alignment: .bottom)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func scores(_ day: CoachDataCard.DayScores) -> some View {
        let facts: [(value: String, name: String)] = [
            day.readiness.map { (CoachDataCardFormat.score($0), String(localized: "de forme")) },
            day.energyBank.map { (CoachDataCardFormat.score($0.value), String(localized: "d’énergie")) },
            day.stress.map { (CoachDataCardFormat.score($0), String(localized: "de stress")) },
        ].compactMap(\.self)
        if !facts.isEmpty { SteelFacts(facts: facts) }
        if let band = day.targetBand { target(band).padding(.top, facts.isEmpty ? 0 : 20) }
    }

    private func target(_ band: CoachDataCard.Band) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Effort du jour, de \(CoachDataCardFormat.score(band.low)) à \(CoachDataCardFormat.score(band.high))").font(SteelType.label)
            SteelScale(value: nil, range: band.low...max(band.low, band.high), ends: 0...21, ink: .copper)
            if let status = CoachDataCardFormat.status(band.status) { Text("Tu es \(status).").font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
        }
    }

    @ViewBuilder
    private func nights(_ points: [CoachDataCard.SleepPoint]) -> some View {
        let shown = Array(points.suffix(7))
        if let last = shown.last?.sleepMinutes { figure(CoachDataCardFormat.sleep(last), String(localized: "la nuit dernière")) }
        SteelBars(values: shown.map(\.sleepMinutes), names: shown.map { Self.initial($0.trainingDayId) }, ink: .sky, shown: shown.indices.last, height: 84).padding(.top, SharpitSpacing.sm)
            .accessibilityHidden(false).accessibilityElement(children: .ignore).accessibilityLabel(Self.said(shown))
        let forms = shown.compactMap(\.readiness)
        if forms.count > 2 {
            SteelCurve(values: forms, ink: .moss).frame(height: 64).padding(.top, SharpitSpacing.md)
            SteelEnds(from: String(localized: "ta forme"), to: CoachDataCardFormat.score(forms[forms.count - 1])).padding(.top, SharpitSpacing.xxs)
        }
    }

    private func eaten(_ day: CoachDataCard.NutritionDay) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            figure(SteelFoodWords.kcal(day.calories.consumed), day.calories.goal.map { String(localized: "kcal sur \(SteelFoodWords.kcal($0))") } ?? String(localized: "kcal"))
            SteelMacroTrack(macros: SteelMacros(kcal: day.calories.consumed, carbs: day.carbohydrates.consumed, protein: day.protein.consumed, fat: day.fat.consumed))
        }
    }

    @ViewBuilder
    private func form(_ load: CoachDataCard.TrainingLoad) -> some View {
        if load.calibrating {
            SteelSentence(String(localized: "J’apprends encore ta charge."), size: 19)
        } else {
            figure(Self.signed(load.form), String(localized: "de fraîcheur"))
            if load.formSeries.count > 2 { SteelCurve(values: load.formSeries, ink: .plum).frame(height: 84).padding(.top, SharpitSpacing.sm) }
            SteelFacts(facts: [(CoachDataCardFormat.score(load.fitness), String(localized: "ton jour habituel")), (CoachDataCardFormat.score(load.fatigue), String(localized: "cette semaine"))]).padding(.top, SharpitSpacing.md)
        }
    }

    private func week(_ days: [CoachDataCard.WeekDay]) -> some View {
        ForEach(days, id: \.trainingDayId) { day in
            let name = TrainingDayId.date(day.trainingDayId).map { SteelWords.moment($0, hour: nil) } ?? day.trainingDayId
            if day.sessions.isEmpty {
                SteelItem(String(localized: "Repos"), note: name, mark: SteelEngraving(mark: .symbol("moon.fill"), size: 24))
            } else {
                ForEach(Array(day.sessions.enumerated()), id: \.offset) { _, session in
                    let sport = V1ActivityType(rawValue: session.type) ?? .other
                    SteelItem(
                        SteelSessionReading.titled(session.title, sport: sport).name, session.durationMin.map { SteelWords.duration(Int($0)) } ?? "", note: session.completed ? String(localized: "\(name), faite") : name,
                        mark: SteelEngraving(mark: .symbol(sport.steelSymbol), ink: sport.steelInk, isLit: true, size: 28)
                    )
                }
            }
        }
    }

    static func signed(_ value: Double) -> String {
        guard let whole = Int(exactly: value.rounded()) else { return "—" }
        return whole > 0 ? "+\(whole)" : whole < 0 ? "−\(-whole)" : "0"
    }

    private static func initial(_ id: String) -> String {
        TrainingDayId.date(id).map { $0.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: "") } ?? ""
    }

    private static func said(_ points: [CoachDataCard.SleepPoint]) -> String {
        points.map { "\(initial($0.trainingDayId)) \($0.sleepMinutes.map(CoachDataCardFormat.sleep) ?? "—")" }.joined(separator: ", ")
    }
}

/// A session drawn as its blocks, over the one it replaces when there is one, both on the longer one's time.
struct SteelOverLines: View {
    let shape: [SteelSession.Stretch]
    var before: [SteelSession.Stretch]?
    var height: CGFloat = 72

    var body: some View {
        let now = shape.reduce(0) { $0 + $1.seconds }, was = before?.reduce(0) { $0 + $1.seconds } ?? 0
        let whole = max(now, was, 1)
        GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                if let before { SteelBlocks(stretches: before.map { ($0.seconds, $0.effort, 0.12) }, isDark: false, ink: SharpitColor.foreground).frame(width: proxy.size.width * was / whole) }
                SteelLine(shape: shape, height: height).frame(width: proxy.size.width * now / whole)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A change to the plan the coach asks for. Nothing is written before the athlete says yes.
struct SteelProposed: View {
    let proposal: CoachProposal
    /// The proposal as the server wrote it: the steps it draws.
    let part: JSONValue?
    let planned: (String) -> V1PlannedSessionItem?
    let answer: ((Bool, String?) -> Void)?
    let open: SteelOpener
    @State private var isDeleting = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if case .awaiting = proposal.status { asking } else { settled }
    }

    private var before: V1PlannedSessionItem? { part?["input"]?["id"]?.string.flatMap(planned) }
    private var sport: V1ActivityType? { part?["input"]?["type"]?.string.flatMap(V1ActivityType.init(rawValue:)) ?? before?.activityType }

    /// The sign already says the sport.
    private var name: String { sport.map { SteelSessionReading.titled(proposal.headline, sport: $0).name } ?? proposal.headline }

    // MARK: - Asking

    private var asking: some View {
        let (steps, minutes) = SteelCoachReading.prescription(in: part)
        let shape = SteelCoachReading.shape(of: steps, minutes: minutes, effort: SteelSessionReading.effort(of:))
        let old = before.flatMap { SteelLegReading.shape(of: SteelLegReading.legs(of: $0)) }
        let was = before?.durationMin, now = minutes.map { Int($0) }
        return VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: proposal.proposal, trailing: proposal.date?.capitalizedStart)
            HStack(alignment: .top, spacing: 10) {
                if let sport { SteelEngraving(mark: .symbol(sport.steelSymbol), ink: sport.steelInk, isLit: true, size: 24).frame(width: 28, height: 34) }
                SteelSentence(name, size: 19).frame(minHeight: 34)
            }
            .padding(.top, SharpitSpacing.xs)
            if let shape { SteelOverLines(shape: shape, before: old).padding(.top, SharpitSpacing.md) }
            if let length = length(was: was, now: now) { SteelEnds(from: hour ?? "", to: length).accessibilityHidden(false).padding(.top, SharpitSpacing.xs) } else if let line = proposal.intentLine {
                Text(SteelCoachReading.plain(line)).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xs)
            }
            if !proposal.steps.isEmpty {
                SteelFoldedItem(name: String(localized: "Le détail")) {
                    VStack(alignment: .leading, spacing: 6) { ForEach(Array(proposal.steps.enumerated()), id: \.offset) { Text(SteelCoachReading.plain($1)) } }
                }
                .padding(.top, SharpitSpacing.xs)
            }
            if proposal.isDelete { Text("Elle quitte ton plan pour de bon.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs) }
            buttons(was: was).padding(.top, SharpitSpacing.md)
            if !proposal.isDelete {
                Button("Propose-moi autre chose") { answer?(false, CoachUIParts.reviseReason) }.font(SteelType.label).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect)
            }
        }
        .confirmationDialog("Supprimer « \(name) » ?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Supprimer la séance", role: .destructive) { answer?(true, nil) }
            Button("Annuler", role: .cancel) {}
        }
    }

    private var hour: String? {
        SteelSessionReading.clock(part?["input"]?["startTime"]?.string ?? before?.startTime).map(SteelWords.clock)
    }

    private func length(was: Int?, now: Int?) -> String? {
        guard let now else { return nil }
        guard let was, was != now else { return SteelWords.duration(now) }
        return String(localized: "\(SteelWords.duration(now)) au lieu de \(SteelWords.duration(was))")
    }

    private func buttons(was: Int?) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button(proposal.isDelete ? String(localized: "Supprimer") : String(localized: "Accepter")) { if proposal.isDelete { isDeleting = true } else { answer?(true, nil) } }
                .buttonStyle(.steelTempered)
            Button(proposal.isDelete ? String(localized: "La garder") : before != nil ? was.map { String(localized: "Garder \($0)") } ?? String(localized: "Garder") : String(localized: "Non merci")) { answer?(false, nil) }
                .buttonStyle(.steelCold).frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 144)
        }
        .disabled(answer == nil)
    }

    // MARK: - Settled

    @ViewBuilder
    private var settled: some View {
        if proposal.status == .applied, !proposal.isDelete, let day = proposal.day {
            Button { open(.plan(day)) } label: { line }.buttonStyle(.plain).accessibilityHint("Ouvre ta semaine")
        } else {
            line
        }
    }

    private var line: some View {
        let told: (String, String, SteelInk, Bool) = switch proposal.status {
        case .applied: (proposal.doneLabel, "checkmark.circle.fill", .moss, true)
        case .refused: (String(localized: "Refusée, rien n’a changé"), "xmark.circle.fill", .copper, false)
        case .failed(let why): (why, "exclamationmark.circle.fill", .copper, true)
        case .accepted: (String(localized: "Je m’en occupe"), "clock.fill", .copper, false)
        case .drafting, .awaiting: (String(localized: "Je la prépare"), "clock.fill", .copper, false)
        }
        return SteelItem(name, note: told.0, mark: SteelEngraving(mark: .symbol(told.1), ink: told.2, isLit: told.3, size: 26))
    }
}

/// A session the coach drew to be read: nothing of it is in the plan until the athlete asks.
struct SteelDrawnSession: View {
    let workout: CoachWorkout
    let add: (() -> Void)?

    var body: some View {
        let shape = SteelCoachReading.shape(of: workout.endurancePrescription, minutes: workout.durationMin) { SteelSessionReading.effort(of: $0 ?? workout.intensity) }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                SteelEngraving(mark: .symbol(workout.type.steelSymbol), ink: workout.type.steelInk, isLit: true, size: 24).frame(width: 28, height: 34)
                SteelSentence(workout.title, size: 19).frame(minHeight: 34)
            }
            Text(workout.purpose).font(SteelType.label).lineSpacing(3).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xs)
            if let shape { SteelLine(shape: shape, height: 72).padding(.top, SharpitSpacing.md) }
            if let minutes = workout.durationMin { SteelEnds(from: "", to: SteelWords.duration(Int(minutes))).accessibilityHidden(false).padding(.top, SharpitSpacing.xs) }
            steps.padding(.top, SharpitSpacing.xs)
            ForEach(workout.warnings, id: \.self) { warning in
                HStack(alignment: .top, spacing: 12) {
                    SteelEngraving(mark: .symbol("exclamationmark.triangle.fill"), ink: .copper, isLit: true, size: 22)
                    Text(warning).font(SteelType.label).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, SharpitSpacing.sm)
                .accessibilityElement(children: .combine)
            }
            if let add { SteelSoftButton(String(localized: "Ajouter au plan"), symbol: "plus", action: add).padding(.top, SharpitSpacing.md) }
        }
    }

    @ViewBuilder
    private var steps: some View {
        if let blocks = workout.endurancePrescription?.blocks {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                ForEach(Array(block.steps.enumerated()), id: \.offset) { index, step in
                    SteelItem((block.repeats > 1 && index == 0 ? "\(block.repeats) × " : "") + Self.name(step, isSet: block.repeats > 1 && index == 0), Self.dose(step), note: step.notes)
                }
            }
        }
        if let sets = workout.strengthPrescription?.sets {
            ForEach(Array(sets.enumerated()), id: \.offset) { _, set in
                SteelItem(set.exercise, note: SteelCoachReading.plain(CoachWorkoutFormat.exercise(set)))
            }
        }
    }

    private static func name(_ step: CoachWorkout.Step, isSet: Bool) -> String {
        let name = CoachWorkoutFormat.stepKind(step)
        return isSet ? name.lowercasedFirst : name
    }

    private static func dose(_ step: CoachWorkout.Step) -> String { step.minutes.map(CoachWorkoutFormat.duration) ?? step.meters.map(CoachWorkoutFormat.distance) ?? "" }
}
