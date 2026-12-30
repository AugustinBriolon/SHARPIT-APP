import SwiftUI

/// Aiming at something is completing a sentence: a race with its day, its place and its time, or a
/// figure to reach before a day.
struct SteelGoalFormPage: View {
    let store: SteelSeasonStore
    /// The goal corrected; nil for a new one.
    let goal: V1Goal?

    @State private var original: GoalDraft
    @State private var draft: GoalDraft
    @State private var asking: Word?
    /// Once the athlete picks a role, it no longer follows the day and the distance.
    @State private var hasPickedRole: Bool
    @State private var figure: Figure = .time(metres: 10_000)
    @State private var isSending = false
    @State private var rival: V1Goal?
    @Environment(\.dismiss) private var dismiss

    private enum Word { case day, place, time, name, value, start, unit }

    /// What a figure measures. A distance is a time to beat; a duration, a power to hold; else its own words.
    enum Figure: Equatable {
        case time(metres: Int)
        case power(seconds: Int)
        case own
    }

    init(store: SteelSeasonStore, goal: V1Goal?, kind: GoalKind = .race) {
        self.store = store
        self.goal = goal
        var draft = goal.map { GoalDraft(goal: $0) } ?? .new()
        if goal == nil {
            draft.kind = kind
            (draft.discipline, draft.formatKey, draft.raceFormat) = (.triathlon, "TRI_M", "Triathlon M")
            draft.priority = GoalSeason.suggestedPriority(date: draft.targetDate, format: draft.raceFormat, among: store.goals.goals)
        }
        _draft = State(initialValue: draft)
        _original = State(initialValue: draft)
        _hasPickedRole = State(initialValue: goal != nil)
        if goal != nil { _figure = State(initialValue: .own) }
    }

    var body: some View {
        SteelLeaf(small: goal == nil ? String(localized: "Nouvel objectif") : String(localized: "Ton objectif")) {
            Group {
                switch draft.kind {
                case .race: race
                case .metric: metric
                case .habit: habit
                }
            }
            .padding(.top, SharpitSpacing.md)
            if let error = store.goals.errorMessage, isSending == false, goal == nil { Text(error).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
        } action: {
            Button("Garder") {
                rival = asksAboutRival ? draft.principalConflict(among: store.goals.goals, excluding: goal?.id) : nil
                if rival == nil { save() }
            }
            .buttonStyle(.steelTempered)
            .disabled(isSending || !isReady)
        }
        .alert("Déjà un grand objectif cette saison", isPresented: Binding(get: { rival != nil }, set: { if !$0 { rival = nil } }), presenting: rival) { other in
            Button("Passer \(other.title) en course étape") {
                store.goals.setPriority(.b, of: other)
                save()
            }
            Button("Garder les deux") { save() }
            Button("Annuler", role: .cancel) {}
        } message: { other in
            Text("\(other.title) est à moins de six mois. Le plan ne peut vraiment préparer qu’une des deux.")
        }
    }

    private var asksAboutRival: Bool {
        goal == nil || original.priority != draft.priority || original.kind != draft.kind || !Calendar.current.isDate(original.targetDate, inSameDayAs: draft.targetDate)
    }

    // MARK: - A race

    private var race: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelWordFlow {
                words(String(localized: "Je vise"))
                menu(draft.selectedFormat.map(Self.name) ?? String(localized: "quelle course ?"), formats)
                words(String(localized: "le"))
                day
                words(SteelWords.at)
                place
                words(String(localized: "en"))
                time
            }
            if let distances = draft.selectedFormat?.distances { SteelFacts(facts: Self.facts(distances)).padding(.top, SharpitSpacing.xl) }
            SteelAsk(lead: String(localized: "C’est"), word: SteelGoalWords.role(draft.priority.role), choices: SteelGoalWords.roles(chosen: draft.priority.role) { role in
                withAnimation(.snappy) { (draft.priority, hasPickedRole) = (role.priority, true) }
            })
            .padding(.top, SharpitSpacing.xl)
            Text(draft.priority.role.consequence).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
            SteelWordFlow {
                SteelSentence(String(localized: "Elle s’appelle"), size: 22)
                text(draft.title.isEmpty ? (draft.location.isEmpty ? draft.selectedFormat?.label ?? "" : draft.location) : draft.title, .name, size: 22, prompt: String(localized: "Le nom de la course"), $draft.title)
            }
            .padding(.top, SharpitSpacing.lg)
            if goal == nil { others.padding(.top, SharpitSpacing.xl) }
        }
        .onChange(of: draft.targetDate) { suggestRole() }
        .onChange(of: draft.formatKey) {
            draft.raceFormat = draft.selectedFormat?.label ?? draft.raceFormat
            suggestRole()
        }
    }

    private var others: some View {
        HStack(spacing: 10) {
            SteelSoftButton(draft.kind == .race ? String(localized: "Viser un chiffre") : String(localized: "Viser une course")) {
                withAnimation(.smooth) { draft.kind = draft.kind == .race ? .metric : .race }
            }
            if draft.kind == .race {
                SteelSoftButton(String(localized: "Garder la forme")) { withAnimation(.smooth) { draft.kind = .habit } }
            }
        }
    }

    private func suggestRole() {
        guard !hasPickedRole else { return }
        draft.priority = GoalSeason.suggestedPriority(date: draft.targetDate, format: draft.raceFormat, among: store.goals.goals)
    }

    private var formats: [SteelChoice] {
        RaceDiscipline.allCases.map { discipline in
            SteelChoice(title: discipline.label, isChosen: draft.discipline == discipline, children: RaceFormatCatalog.formats(for: discipline).map { format in
                SteelChoice(title: format.label, effect: Self.facts(format.distances).map(\.value).joined(separator: ", "), isChosen: draft.formatKey == format.key) {
                    withAnimation(.snappy) { (draft.discipline, draft.formatKey) = (discipline, format.key) }
                }
            })
        }
    }

    /// « un triathlon M », « 1,5 km à la nage ».
    static func name(_ format: RaceFormatEntry) -> String {
        switch format.key {
        case "RUN_CUSTOM": String(localized: "une course à pied")
        case "BIKE_CUSTOM": String(localized: "une cyclosportive")
        case "SWIM_CUSTOM": String(localized: "une course à la nage")
        default: format.discipline == .swim ? String(localized: "\(format.shortLabel) à la nage") : String(localized: "un \(format.label.lowercasedFirst)")
        }
    }

    static func facts(_ distances: RaceDistances) -> [(value: String, name: String)] {
        [
            distances.swimM.map { (SteelSeasonWords.kilometres($0), V1ActivityType.swim.label.lowercasedFirst) },
            distances.bikeM.map { (SteelSeasonWords.kilometres($0), V1ActivityType.bike.label.lowercasedFirst) },
            distances.runM.map { (SteelSeasonWords.kilometres($0 + (distances.run2M ?? 0)), V1ActivityType.run.label.lowercasedFirst) },
        ].compactMap(\.self)
    }

    /// From a very fast finish to a very slow one: the rule goes no further.
    static func minutes(for distances: RaceDistances?) -> ClosedRange<Int> {
        let swim = Double(distances?.swimM ?? 0) / 100, bike = Double(distances?.bikeM ?? 0) / 1_000
        let run = Double((distances?.runM ?? 0) + (distances?.run2M ?? 0)) / 1_000
        let fast = swim * 1 + bike * 1.25 + run * 2.6, slow = swim * 3.5 + bike * 4 + run * 10
        return max(5, Int(fast))...max(30, Int(slow))
    }

    /// The rule counts minutes, or fives of them once a race lasts the day.
    private var steps: (range: ClosedRange<Int>, unit: SteelRuleScale.Unit, size: Int) {
        let range = Self.minutes(for: draft.selectedFormat?.distances)
        return range.upperBound > 240 ? (range.lowerBound / 5...range.upperBound / 5, .fiveMinutes, 5) : (range, .minutes, 1)
    }

    private var target: Int? { RaceTime.targetSeconds(from: draft.targetPerformance).map { Int(($0 / 60).rounded()) } }

    private var time: some View {
        let steps = steps
        return glass(target.map { SteelWords.longDuration($0) + "." } ?? String(localized: "quel temps ?"), .time) {
            // Opened with no aim, the rule stands in the middle, and that is already an answer.
            if target == nil { aim(at: (steps.range.lowerBound * 3 + steps.range.upperBound * 2) / 5 * steps.size) }
        }
        .steelPopover(isPresented: isAsking(.time), width: 330) {
            VStack(spacing: 0) {
                SteelRule(
                    name: String(localized: "Ton temps"), value: Binding(get: { (target ?? 60) / steps.size }, set: { aim(at: $0 * steps.size) }),
                    scale: SteelRuleScale(range: steps.range, unit: steps.unit)
                )
                Button("Sans chrono") {
                    asking = nil
                    withAnimation(.snappy) { draft.targetPerformance = "" }
                }
                .font(SteelType.label).padding(.bottom, 16)
            }
        }
    }

    /// Written as the server reads it: « 5h15 », « 45 min ».
    private func aim(at minutes: Int) {
        draft.targetPerformance = minutes < 60 ? "\(minutes) min" : "\(minutes / 60)h\(String(format: "%02d", minutes % 60))"
    }

    // MARK: - A figure

    private var metric: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelWordFlow {
                words(String(localized: "Je vise"))
                if goal == nil { menu(figureName, figures) }
                if figure == .own {
                    text(draft.title.isEmpty ? String(localized: "quoi ?") : draft.title, .name, size: 30, prompt: String(localized: "FTP, poids, pompes…"), $draft.title)
                    words(String(localized: "de"))
                    text(draft.currentValueText.isEmpty ? "?" : draft.currentValueText, .start, size: 30, prompt: String(localized: "Aujourd’hui"), $draft.currentValueText, keyboard: .decimalPad)
                    words(SteelWords.at)
                    text(draft.targetValueText.isEmpty ? "?" : draft.targetValueText, .value, size: 30, prompt: String(localized: "Ton but"), $draft.targetValueText, keyboard: .decimalPad)
                    text(draft.unit.isEmpty ? String(localized: "unité") : draft.unit, .unit, size: 30, prompt: "W, kg, km…", $draft.unit)
                } else {
                    words(isTimed ? String(localized: "en") : SteelWords.at)
                    glass(value, .value).steelRule(String(localized: "Ton but"), value: goalSteps, in: figureRange, unit: figureUnit, isPresented: isAsking(.value))
                }
                if draft.hasTargetDate {
                    words(String(localized: "avant le"))
                    day
                } else {
                    GlassWord(String(localized: "sans date."), size: 30) { withAnimation(.snappy) { draft.hasTargetDate = true } }
                }
            }
            let facts = figureFacts
            if !facts.isEmpty { SteelFacts(facts: facts).padding(.top, SharpitSpacing.xl) }
            if goal == nil { others.padding(.top, SharpitSpacing.xl) }
        }
        .onAppear { if goal == nil, figureSteps == nil { settle(on: figure) } }
    }

    @State private var figureSteps: Int?

    private var isTimed: Bool { if case .time = figure { true } else { false } }

    private var figureName: String {
        switch figure {
        case .time(let metres): best(metres)?.label ?? SteelSeasonWords.kilometres(metres)
        case .power(let seconds): String(localized: "\(power(seconds)?.label ?? "") à vélo")
        case .own: String(localized: "autre chose :")
        }
    }

    private func best(_ metres: Int) -> V1RunBest? { store.records.records?.runBests.first { $0.meters == metres } }
    private func power(_ seconds: Int) -> V1PowerCurvePoint? { store.records.records?.powerCurve.first { $0.seconds == seconds } }

    private static let distances: [(metres: Int, label: String)] = [(5_000, "5 km"), (10_000, "10 km"), (21_097, "Semi"), (42_195, "Marathon")]

    private var figures: [SteelChoice] {
        let known = store.records.records?.runBests.map { (metres: $0.meters, label: $0.label) } ?? []
        let runs = (known.isEmpty ? Self.distances : known).map { run in
            SteelChoice(title: run.label, effect: best(run.metres)?.entries.first.map { String(localized: "Ton record : \($0.displayValue)") }, isChosen: figure == .time(metres: run.metres)) { settle(on: .time(metres: run.metres)) }
        }
        let watts = (store.records.records?.powerCurve ?? []).map { point in
            SteelChoice(title: point.label, effect: String(localized: "Ton record : \(RecordsReadout.watts(point.watts))"), isChosen: figure == .power(seconds: point.seconds)) { settle(on: .power(seconds: point.seconds)) }
        }
        return [SteelChoice(title: V1ActivityType.run.label, effect: String(localized: "Un temps"), children: runs)]
            + (watts.isEmpty ? [] : [SteelChoice(title: V1ActivityType.bike.label, effect: String(localized: "Une puissance"), children: watts)])
            + [SteelChoice(title: String(localized: "Autre chose"), effect: String(localized: "Avec tes mots")) { settle(on: .own) }]
    }

    /// A little past the athlete's best: something to reach, not a number out of nowhere.
    private func settle(on next: Figure) {
        withAnimation(.snappy) {
            figure = next
            switch next {
            case .time(let metres):
                let seconds = best(metres)?.entries.first?.value ?? Double(metres) / 1_000 * 330
                figureSteps = Int((seconds * 0.97 / Double(figureStep)).rounded())
            case .power(let seconds): figureSteps = Int(((power(seconds)?.watts ?? 200) * 1.05).rounded())
            case .own: figureSteps = nil
            }
        }
    }

    /// Seconds in a step of the rule: five under the hour, a minute past it.
    private var figureStep: Int { if case .time(let metres) = figure, metres > 15_000 { 60 } else { 5 } }
    private var figureUnit: SteelRuleScale.Unit { isTimed ? (figureStep == 60 ? .minutes : .fiveSeconds) : .one }
    private var figureRange: ClosedRange<Int> {
        guard case .time(let metres) = figure else { return 50...1_500 }
        return Int(Double(metres) / 1_000 * 150) / figureStep...Int(Double(metres) / 1_000 * 600) / figureStep
    }

    private var goalSteps: Binding<Int> { Binding(get: { figureSteps ?? figureRange.lowerBound }, set: { figureSteps = $0 }) }

    private var value: String {
        let steps = goalSteps.wrappedValue
        return isTimed ? SteelSeasonWords.time(Double(steps * figureStep)) : "\(steps) W"
    }

    private var figureFacts: [(value: String, name: String)] {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: draft.targetDate).day ?? 0
        var facts: [(value: String, name: String)] = []
        switch figure {
        case .time(let metres):
            if let record = best(metres)?.entries.first {
                facts = [(record.displayValue, String(localized: "ton record")), (SteelSeasonWords.gap(record.value - Double(goalSteps.wrappedValue * figureStep)), String(localized: "à gagner"))]
            }
        case .power(let seconds):
            if let record = power(seconds) { facts = [(RecordsReadout.watts(record.watts), String(localized: "ton record")), (RecordsReadout.watts(Double(goalSteps.wrappedValue) - record.watts), String(localized: "à gagner"))] }
        case .own: break
        }
        return facts + (days > 0 && draft.hasTargetDate ? [(String(localized: "\(days) jours"), String(localized: "devant toi"))] : [])
    }

    // MARK: - Keep fit

    private var habit: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelSentence(String(localized: "Je veux garder la forme.")).frame(minHeight: 44)
            Text("Pas de date, pas de chiffre : tes semaines visent la régularité.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
            if goal == nil { others.padding(.top, SharpitSpacing.xl) }
        }
    }

    // MARK: - Words

    private func words(_ text: String) -> SteelSentence { SteelSentence(text, size: 30) }
    private func menu(_ text: String, _ choices: [SteelChoice]) -> GlassMenu { GlassMenu(text, size: 30, choices: choices) }
    private func isAsking(_ word: Word) -> Binding<Bool> { Binding(get: { asking == word }, set: { if !$0, asking == word { asking = nil } }) }

    private func glass(_ text: String, _ word: Word, size: CGFloat = 30, before: @escaping () -> Void = {}) -> GlassWord {
        GlassWord(text, size: size) {
            before()
            asking = word
        }
    }

    private var day: some View {
        glass(SteelSeasonWords.day(draft.targetDate) + (draft.kind == .race ? "" : "."), .day).steelPopover(isPresented: isAsking(.day), width: 340) {
            DatePicker("Le jour", selection: $draft.targetDate, in: Date.now..., displayedComponents: .date).datePickerStyle(.graphical).labelsHidden().padding(12)
                .environment(\.locale, AppLanguage.locale)
            // A race has its day; a figure may wait for none.
            if draft.kind == .metric {
                Button("Sans date") {
                    asking = nil
                    withAnimation(.snappy) { draft.hasTargetDate = false }
                }
                .font(SteelType.label).padding(.bottom, 16)
            }
        }
    }

    private var place: some View {
        text(draft.location.isEmpty ? String(localized: "quelle ville ?") : draft.location + ",", .place, size: 30, prompt: String(localized: "La ville"), $draft.location)
    }

    private func text(_ shown: String, _ word: Word, size: CGFloat, prompt: String, _ written: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        glass(shown, word, size: size).steelPopover(isPresented: isAsking(word)) { SteelTextPanel(prompt: prompt, text: written, keyboard: keyboard) }
    }

    // MARK: - Keeping

    private var isReady: Bool {
        if goal != nil { return draft.missingRequirement == nil && draft != original }
        return switch draft.kind {
        case .race: draft.missingRequirement == nil
        case .metric: figure == .own ? draft.missingRequirement == nil && !draft.targetValueText.isEmpty : figureSteps != nil
        case .habit: true
        }
    }

    private func save() {
        if let goal {
            store.goals.update(goal, with: draft, from: original)
            return dismiss()
        }
        isSending = true
        Task {
            defer { isSending = false }
            if await store.goals.create(creation) { dismiss() }
        }
    }

    private var creation: CreateGoalInput {
        var draft = draft
        // A race is known by its town before its distance.
        if draft.kind == .race, draft.title.isEmpty { draft.title = draft.location }
        // « Pas de date », says its page.
        if draft.kind == .habit { (draft.title, draft.hasTargetDate) = (GoalKind.habit.label, false) }
        guard draft.kind == .metric else { return draft.creation }
        var record: Double?
        switch figure {
        case .time(let metres):
            record = best(metres)?.entries.first?.value
            draft.title = String(localized: "\(figureName) en \(value)")
            draft.unit = "min"
        case .power(let seconds):
            record = power(seconds)?.watts
            draft.title = "\(figureName), \(value)"
            draft.unit = "W"
        case .own: record = GoalDraft.parse(draft.currentValueText)
        }
        var input = draft.creation
        if figure != .own {
            let size = isTimed ? 60.0 : 1
            input.targetValue = Double(goalSteps.wrappedValue * (isTimed ? figureStep : 1)) / size
            input.currentValue = record.map { $0 / size }
        }
        // The way is measured from today's mark: without it, a time to beat would read as already done.
        input.startValue = input.currentValue
        return input
    }
}
