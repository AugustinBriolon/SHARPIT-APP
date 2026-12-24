import SwiftUI

/// Adding a session is completing a sentence, whether it is to come or already done.
struct SteelNewSessionPage: View {
    let desk: SteelSessionDesk
    /// What the week already asks, in minutes, by the week a day falls in; nil when it is not read.
    let weekMinutes: (Date) -> Int?
    let onAdded: () -> Void
    /// Follows a strength session at once; nil where nothing can be written.
    let start: ((GuidedStrengthSession) -> Void)?

    @State private var isDone: Bool
    @State private var planned: PlannedSessionDraft
    @State private var done: ActivityDraft
    @State private var asking: Word?
    @State private var note = ""
    @State private var writesNote = false
    @State private var isSending = false
    @State private var failure: String?
    @State private var isChoosing = false
    @State private var isPickingDay = false
    @Environment(\.dismiss) private var dismiss

    /// The words answered on a rule or a stepper; the others open a menu.
    private enum Word { case hour, length, distance }

    init(
        desk: SteelSessionDesk, day: Date, isDone: Bool = false, weekMinutes: @escaping (Date) -> Int?,
        onAdded: @escaping () -> Void, start: ((GuidedStrengthSession) -> Void)?
    ) {
        self.desk = desk
        self.weekMinutes = weekMinutes
        self.onAdded = onAdded
        self.start = start
        _isDone = State(initialValue: isDone)
        var draft = PlannedSessionDraft.new(on: max(day, Calendar.current.startOfDay(for: .now)))
        draft.startTime = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: draft.day)
        _planned = State(initialValue: draft)
        // An hour ago, on a quarter: nobody remembers a minute.
        let start = Date.now.addingTimeInterval(-3_600).timeIntervalSinceReferenceDate
        _done = State(initialValue: ActivityDraft(date: Date(timeIntervalSinceReferenceDate: (start / 900).rounded(.down) * 900)))
    }

    var body: some View {
        SteelLeaf(small: isDone ? String(localized: "Une séance déjà faite") : String(localized: "Ajouter une séance")) {
            Group { if isDone { pastSentence } else { plannedSentence } }.padding(.top, 14)
            if isDone { pastFigures } else { plannedFigures }
            if let failure { Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, 20) }
        } action: {
            Button(isDone ? String(localized: "Ajouter") : String(localized: "Garder"), action: send)
                .buttonStyle(.steelTempered)
                .disabled(isSending || (isDone ? done.missingRequirement != nil : planned.isStrength && planned.missingRequirement() != nil))
        }
        .steelSheet(isPresented: $isChoosing) {
            SteelLiftEditPage(exercises: exercises, small: String(localized: "Tes exercices"), tokenProvider: desk.tokenProvider) { chosen in
                if isDone { done.exercises = chosen } else { planned.exercises = chosen }
            }
        }
    }

    // MARK: - To come

    private var plannedSentence: some View {
        SteelWordFlow {
            words(String(localized: "Je veux"))
            menu(Self.verb(planned.sport), sports)
            day(planned.day)
            if planned.startTime != nil { words(SteelWords.at) }
            glass(planned.startTime.flatMap(hour(of:)).map(SteelWords.clock) ?? String(localized: "Sans heure").lowercasedFirst, .hour)
            words(String(localized: "pendant"))
            glass(SteelWords.longDuration(planned.durationMin ?? 45) + (planned.isStrength ? "." : ","), .length)
            if !planned.isStrength { menu(Self.word(planned.intensity) + ".", intensities) }
        }
    }

    @ViewBuilder
    private var plannedFigures: some View {
        VStack(alignment: .leading, spacing: 0) {
            let minutes = planned.durationMin ?? 45
            if planned.isStrength {
                chosen
            } else if let start = planned.startTime.flatMap(hour(of:)) {
                SteelLine(shape: Self.outline(minutes: minutes, effort: SteelSessionReading.effort(of: planned.intensity?.rawValue)), height: 80).padding(.top, 40)
                HStack { Text(SteelWords.clock(start)); Spacer(); Text(SteelWords.clock(start + Double(minutes) / 60)) }
                    .font(SteelType.caption).foregroundStyle(SharpitColor.slate).contentTransition(.numericText()).padding(.top, 8)
            }
            if let week = weekMinutes(planned.day) {
                SteelItem(String(localized: "Ta semaine passe à"), SteelWords.duration(week + minutes)).padding(.top, 22)
            }
            Toggle(isOn: $planned.isKey) { Text("Séance clé").font(SteelType.row).tracking(-0.4) }.toggleStyle(.steel).frame(minHeight: 48)
            SteelSoftButton(String(localized: "Je l’ai déjà faite"), symbol: "checkmark") {
                done.sport = planned.sport
                done.durationMin = planned.durationMin
                done.exercises = planned.exercises
                withAnimation(.smooth(duration: 0.4)) { isDone = true }
            }
            .padding(.top, 20)
        }
    }

    // MARK: - Done

    private var pastSentence: some View {
        SteelWordFlow {
            words(String(localized: "J’ai"))
            menu(Self.pastVerb(done.sport), sports)
            day(done.date)
            words(SteelWords.at)
            glass(hour(of: done.date).map(SteelWords.clock) ?? "—", .hour)
            words(String(localized: "pendant"))
            glass(SteelWords.longDuration(done.durationMin ?? 45) + (done.measuresDistance ? "," : "."), .length)
            if done.measuresDistance { glass(distance.map { $0 + "." } ?? String(localized: "combien ?"), .distance) }
            words(String(localized: "C’était"))
            menu(done.rpe.map { SteelEffortWord(rpe: Double($0)).name.lowercasedFirst + "." } ?? String(localized: "comment ?"), efforts)
        }
    }

    @ViewBuilder
    private var pastFigures: some View {
        VStack(alignment: .leading, spacing: 0) {
            if done.sport == .strength {
                chosen
            } else if let pace = done.paceSeconds {
                SteelFacts(facts: [(SteelMeasureWords.clock(pace), done.sport == .swim ? String(localized: "aux 100 m") : String(localized: "au kilomètre"))]).padding(.top, 34)
            } else if let speed = done.speedText {
                SteelFacts(facts: [(speed, String(localized: "de moyenne"))]).padding(.top, 34)
            }
            if writesNote {
                TextField("Ce que tu veux en garder", text: $note, axis: .vertical)
                    .font(SteelType.label).lineLimit(3...8).padding(18).steelTile(in: .rect(cornerRadius: 26)).padding(.top, 26)
            } else {
                SteelSoftButton(String(localized: "Note"), symbol: "plus") { withAnimation(.snappy) { writesNote = true } }.padding(.top, 26)
            }
            if let missing = done.missingRequirement { Text(missing).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, 18) }
        }
    }

    private var distance: String? {
        guard let value = SteelMeasureWords.number(done.distanceText), value > 0 else { return nil }
        return "\(done.distanceText) \(done.distanceUnit)"
    }

    /// A pool length in the water, a hundred metres on foot, a kilometre on a bike.
    private func stretch(by direction: Int) {
        let step = done.sport == .swim ? 50.0 : done.sport == .bike ? 1 : 0.1
        let usual = done.sport == .swim ? 1_500.0 : done.sport == .bike ? 30 : 8
        let now = SteelMeasureWords.number(done.distanceText)
        let next = now.map { max(step, $0 + Double(direction) * step) } ?? usual
        withAnimation(.snappy(duration: 0.16)) {
            done.distanceText = next.formatted(.number.grouping(.never).precision(.fractionLength(done.sport == .swim ? 0...0 : 0...1)).locale(AppLanguage.locale))
        }
    }

    // MARK: - Strength

    private var exercises: [StrengthExerciseDraft] { isDone ? done.exercises : planned.exercises }

    /// The exercises picked, or the way to pick them; a session to come can also begin at once.
    private var chosen: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(exercises.filter(\.isNamed)) { exercise in
                SteelLiftRow(name: exercise.name, catalogId: exercise.exerciseCatalogId, note: SteelLiftWords.load(exercise)) { SteelItemValue(text: SteelLiftWords.dose(exercise)) }
            }
            HStack(spacing: 10) {
                SteelSoftButton(exercises.isEmpty ? String(localized: "Choisir les exercices") : String(localized: "Les changer"), symbol: exercises.isEmpty ? "plus" : nil) { isChoosing = true }
                if !isDone, let start { SteelSoftButton(String(localized: "Commencer")) { start(session) } }
            }
            .padding(.top, 14)
        }
        .padding(.top, 26)
    }

    /// Empty, it opens on the choice of a first exercise.
    private var session: GuidedStrengthSession {
        GuidedStrengthSession.make(title: V1ActivityType.strength.label, plannedSessionId: nil, prescription: StrengthExerciseDraft.prescription(exercises))
            ?? .logging(title: V1ActivityType.strength.label, exercises: [])
    }

    // MARK: - Words

    private func words(_ text: String) -> SteelSentence { SteelSentence(text, size: 30) }

    private func menu(_ text: String, _ choices: [SteelChoice]) -> GlassMenu { GlassMenu(text, size: 30, choices: choices) }

    @ViewBuilder
    private func glass(_ text: String, _ word: Word) -> some View {
        let isAsked = Binding(get: { asking == word }, set: { if !$0, asking == word { asking = nil } })
        let glass = GlassWord(text, size: 30) { asking = word }
        switch word {
        case .length: glass.steelRule(String(localized: "Durée"), value: minutes, in: 5...300, isPresented: isAsked)
        case .hour: glass.steelPopover(isPresented: isAsked, width: 230) { hourPanel }
        case .distance:
            glass.steelPopover(isPresented: isAsked, width: 230) {
                SteelStepper(name: String(localized: "Distance"), value: distance ?? "—", step: stretch).frame(maxWidth: .infinity).padding(.vertical, 14)
            }
        }
    }

    /// The seven days nearest, and past them the system's calendar.
    private func day(_ day: Date) -> some View {
        let today = Calendar.current.startOfDay(for: .now)
        return menu(Self.dayName(day), days).steelPopover(isPresented: $isPickingDay, width: 340) {
            DatePicker("Le jour", selection: Binding(get: { day }, set: { pick($0) }), in: isDone ? Date.distantPast...Date.now : today...Date.distantFuture, displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden().environment(\.locale, AppLanguage.locale).padding(12)
        }
    }

    private func pick(_ day: Date) {
        if isDone { set(hour: hour(of: done.date) ?? 18, on: day) } else { planned.day = Calendar.current.startOfDay(for: day) }
    }

    private func choice(_ title: String, isChosen: Bool, _ change: @escaping () -> Void) -> SteelChoice {
        SteelChoice(title: title, isChosen: isChosen) {
            withAnimation(.snappy) {
                change()
            }
        }
    }

    private var minutes: Binding<Int> {
        Binding(
            get: { (isDone ? done.durationMin : planned.durationMin) ?? 45 },
            set: { if isDone { done.durationMin = $0 } else { planned.durationMin = $0 } }
        )
    }

    private var sports: [SteelChoice] {
        PlannedSessionDraft.sports.map { sport in
            choice(sport.label, isChosen: (isDone ? done.sport : planned.sport) == sport) {
                if isDone { done.sport = sport; done.distanceText = "" } else { planned.changeSport(to: sport, from: nil) }
            }
        }
    }

    private var days: [SteelChoice] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: isDone ? -$0 : $0, to: today) }.map { day in
            choice(Self.dayName(day).capitalizedStart, isChosen: calendar.isDate(day, inSameDayAs: isDone ? done.date : planned.day)) {
                pick(day)
            }
        } + [SteelChoice(title: String(localized: "Un autre jour"), symbol: "calendar") { isPickingDay = true }]
    }

    private var intensities: [SteelChoice] {
        PlannedSessionIntensity.allCases.map { intensity in
            choice(Self.word(intensity).capitalizedStart, isChosen: planned.intensity == intensity) { planned.intensity = intensity }
        }
    }

    private var efforts: [SteelChoice] {
        SteelEffortWord.allCases.map { word in
            choice(word.name, isChosen: done.rpe.map { SteelEffortWord(rpe: Double($0)) } == word) { done.rpe = word.rawValue }
        }
    }

    private var hourPanel: some View {
        let shown = isDone ? hour(of: done.date) : planned.startTime.flatMap(hour(of:))
        return VStack(spacing: 0) {
            SteelStepper(name: String(localized: "l’heure"), value: shown.map(SteelWords.clock) ?? "—") { quarters in
                let next = min(23.75, max(4, ((shown ?? 18) * 4).rounded() / 4 + Double(quarters) * 0.25))
                withAnimation(.snappy(duration: 0.16)) { set(hour: next, on: isDone ? done.date : planned.day) }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            if !isDone, shown != nil {
                Button("Sans heure") {
                    asking = nil
                    withAnimation(.snappy) { planned.startTime = nil }
                }
                .font(SteelType.label).padding(.bottom, 16)
            }
        }
    }

    private func hour(of date: Date) -> Double? {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return parts.hour.map { Double($0) + Double(parts.minute ?? 0) / 60 }
    }

    private func set(hour: Double, on day: Date) {
        let minutes = Int((hour * 60).rounded())
        guard let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) else { return }
        if isDone { done.date = min(date, .now) } else { planned.startTime = date }
    }

    static func dayName(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return String(localized: "Aujourd’hui").lowercasedFirst }
        if calendar.isDateInTomorrow(day) { return String(localized: "Demain").lowercasedFirst }
        if calendar.isDateInYesterday(day) { return String(localized: "Hier").lowercasedFirst }
        let away = calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: calendar.startOfDay(for: day)).day ?? 0
        // Past the week, « mardi » alone would name another day.
        if abs(away) > 6 { return "\(String(localized: "le")) \(SteelSeasonWords.day(day))" }
        return day.formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale))
    }

    private static func verb(_ sport: V1ActivityType) -> String {
        switch sport {
        case .run: String(localized: "courir")
        case .bike: String(localized: "rouler")
        case .swim: String(localized: "nager")
        case .hike: String(localized: "randonner")
        case .strength: String(localized: "faire du renfo")
        default: String(localized: "bouger")
        }
    }

    private static func pastVerb(_ sport: V1ActivityType) -> String {
        switch sport {
        case .run: String(localized: "couru")
        case .bike: String(localized: "roulé")
        case .swim: String(localized: "nagé")
        case .hike: String(localized: "randonné")
        case .strength: String(localized: "fait du renfo")
        default: String(localized: "bougé")
        }
    }

    static func word(_ intensity: PlannedSessionIntensity?) -> String {
        switch intensity {
        case .recovery: String(localized: "tout doux")
        case .endurance, nil: String(localized: "tranquille")
        case .tempo: String(localized: "au tempo")
        case .threshold: String(localized: "au seuil")
        case .vo2max: String(localized: "très vite")
        case .race: String(localized: "comme en course")
        }
    }

    /// The way up, the session, the way down, as the coach lays out a session given by its length alone.
    static func outline(minutes: Int, effort: Double) -> [SteelSession.Stretch] {
        let edge = min(10, Double(minutes) * 0.2)
        return [
            .init(seconds: edge * 60, effort: 0.38), .init(seconds: (Double(minutes) - edge * 1.5) * 60, effort: effort),
            .init(seconds: edge * 30, effort: 0.32),
        ]
    }

    // MARK: - Sending

    private func send() {
        isSending = true
        failure = nil
        Task {
            defer { isSending = false }
            do {
                if isDone {
                    guard let mutator = desk.activities as? any ActivityMutating else { return }
                    var draft = done
                    draft.notes = note
                    let fields = draft.creation()
                    _ = try await SharpitRetry.run { try await mutator.createActivity(fields, token: try await desk.tokenProvider()) }
                    await desk.activities.invalidateActivities()
                } else {
                    var draft = planned
                    // The server asks for the session in words; from them and the intensity it writes the steps.
                    if !draft.isStrength { draft.description = "\(SteelWords.longDuration(draft.durationMin ?? 45)), \(Self.word(draft.intensity))" }
                    try await desk.editor.create(draft)
                }
                onAdded()
                dismiss()
            } catch let SharpitAPIError.message(reason) {
                failure = reason
            } catch {
                failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "La séance"))
            }
        }
    }
}
