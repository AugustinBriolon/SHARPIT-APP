import SwiftUI

/// The sports as balls of steel: touched, they take their temper.
struct SteelFirstSports: View {
    let store: OnboardingStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelQuestion(title: String(localized: "Tu fais quoi ?"), note: String(localized: "Touche ceux que tu pratiques."))
            SteelSportGrid(chosen: Set(store.sports), sports: Self.offered(chosen: store.sports)) { sport in store.toggleSport(sport) }.padding(.top, SharpitSpacing.xl)
        }
    }
}

extension SteelFirstSports {
    /// A hike is planned on top of a week, not a sport to build one on: it is added later, in « Toi ».
    nonisolated static func offered(chosen: [String]) -> [String] {
        ["run", "bike", "swim", "triathlon", "strength", "mobility", "stretching"] + (chosen.contains("hike") ? ["hike"] : [])
    }
}

/// Sports to turn on and off, each a ball of glass that takes its hue once chosen.
struct SteelSportGrid: View {
    let chosen: Set<String>
    var sports = PracticedSportCatalog.all.map(\.id)
    var columns = 3
    var diameter: CGFloat = 82
    let touch: (String) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 2 : columns), spacing: 24) {
            ForEach(PracticedSportCatalog.all.filter { sports.contains($0.id) }) { sport in
                let isOn = chosen.contains(sport.id)
                Button { withAnimation(.snappy) { touch(sport.id) } } label: {
                    VStack(spacing: 8) {
                        Image(systemName: SteelSports.symbol(sport.id))
                            .font(.system(size: diameter * 0.42, weight: .semibold))
                            .foregroundStyle(isOn ? .white : SharpitColor.foreground)
                            .frame(width: diameter, height: diameter)
                            .sharpitGlassControl(in: Circle(), tint: isOn ? SteelSports.ink(sport.id).color : nil, fallback: SharpitColor.tile)
                        Text(SteelSports.name(sport.id)).font(SteelType.font(columns > 3 ? 13 : 16, weight: isOn ? .medium : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(sport.label)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

/// A sentence carried by the ball of what it is about, its words in that colour.
struct SteelSaid<Words: View>: View {
    let symbol: String
    let ink: SteelInk
    @ViewBuilder let words: Words

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            SteelKnob(symbol: symbol, tint: ink.color, diameter: 46)
            SteelWordFlow { words }
        }
    }
}

/// What the athlete does today in each sport, said as they would to a coach.
struct SteelFirstLevel: View {
    let store: OnboardingStore

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            SteelQuestion(title: String(localized: "Où en es-tu ?"))
            ForEach(store.practiceSports, id: \.self) { SteelLevelSentence(store: store, sport: $0) }
        }
    }
}

private struct SteelLevelSentence: View {
    let store: OnboardingStore
    let sport: String
    @State private var asking: PracticeField?

    private var said: OnboardingPractice { store.practice[sport] ?? OnboardingPractice() }

    var body: some View {
        SteelSaid(symbol: SteelSports.symbol(sport), ink: SteelSports.ink(sport)) {
            SteelSentence(SteelLevelWords.verb(sport), size: 22)
            rule(.span, said.span.map { SteelLevelWords.span($0) + "," } ?? String(localized: "depuis quand ?"), step: 92)
            rule(.week, said.sessionsPerWeek.map(SteelLevelWords.week) ?? String(localized: "combien de fois"), step: 46)
            SteelSentence(String(localized: "par semaine,"), size: 22)
            SteelSentence(SteelLevelWords.hold(sport), size: 22)
            rule(.length, said.continuousMin.map { SteelLevelWords.length($0) + "." } ?? String(localized: "combien de temps ?"), step: 92)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(SteelSports.name(sport))
    }

    private var ink: Color { SteelSports.ink(sport).color }

    private func rule(_ field: PracticeField, _ words: String, step: CGFloat) -> some View {
        let names = OnboardingPractice.options(field, sport: sport).map { $0.replacingOccurrences(of: "\n", with: " ") }
        return GlassWord(words, size: 22) {
            // Opened with no answer, the rule stands where most athletes are, and that is one.
            if !said.isAnswered(field, sport: sport) { set(field, 3) }
            asking = field
        }
        // On the word alone: the rule under it stays in the plate's own colours.
        .foregroundStyle(ink)
        .steelRule(
            OnboardingPractice.question(field, sport: sport),
            value: Binding(get: { said.index(of: field, sport: sport) ?? 0 }, set: { set(field, $0) }),
            in: 0...(names.count - 1), unit: .named(names), step: step,
            isPresented: Binding(get: { asking == field }, set: { if !$0, asking == field { asking = nil } })
        )
    }

    private func set(_ field: PracticeField, _ index: Int) {
        withAnimation(.snappy) { store.setPractice(sport) { $0.set(field, index: index, sport: sport) } }
    }
}

/// What the athlete aims at. The three ways stand side by side, the chosen one lit, and what it asks comes
/// under it: nothing changes place when another is touched.
struct SteelFirstAim: View {
    @Bindable var store: OnboardingStore
    @State private var asking: Word?
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Word { case day, place }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelQuestion(title: String(localized: "Tu vises quoi ?"))
            HStack(alignment: .top, spacing: 0) {
                ForEach(kinds) { kind in
                    SteelAimBall(name: Self.name(kind), symbol: kind.symbolName, ink: Self.ink(kind), isChosen: store.intention.kind == kind) { store.intention.kind = kind }
                }
            }
            .padding(.top, SharpitSpacing.xl)
            Group {
                switch store.intention.kind {
                case .race: race
                case .metric: figure
                case .habit: Text("Pas de date, pas de chiffre : le plan vise la régularité, et monte doucement.").font(SteelType.row).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, SharpitSpacing.xl)
            .transition(.opacity)
        }
    }

    private var kinds: [OnboardingIntentionKind] { OnboardingIntentionKind.allCases.filter { !($0 == .race && store.isStrengthOnly) } }

    private static func name(_ kind: OnboardingIntentionKind) -> String {
        switch kind {
        case .race: String(localized: "Une course")
        case .metric: String(localized: "Un record")
        case .habit: String(localized: "La forme")
        }
    }

    private static func ink(_ kind: OnboardingIntentionKind) -> SteelInk {
        switch kind {
        case .race: .indigo
        case .metric: .copper
        case .habit: .moss
        }
    }

    private func isAsking(_ word: Word) -> Binding<Bool> { Binding(get: { asking == word }, set: { if !$0, asking == word { asking = nil } }) }

    // MARK: - A race

    private var race: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelWordFlow {
                SteelSentence(String(localized: "Je prépare"), size: 26)
                GlassMenu(store.intention.selectedFormat.map { SteelGoalFormPage.name($0) } ?? String(localized: "quelle course ?"), size: 26, choices: formats)
                SteelSentence(SteelWords.at, size: 26)
                GlassWord(store.intention.raceLocation.isEmpty ? String(localized: "quelle ville ?") : store.intention.raceLocation, size: 26) { asking = .place }
                    .steelPopover(isPresented: isAsking(.place)) { SteelTextPanel(prompt: String(localized: "La ville"), text: $store.intention.raceLocation) }
                SteelSentence(String(localized: "le"), size: 26)
                GlassWord(isDated ? SteelSeasonWords.day(store.intention.raceDate) + "." : String(localized: "quel jour ?"), size: 26) {
                    // The calendar opens on a day: that one is the answer until another is touched.
                    if !isDated { withAnimation(.snappy) { store.intention.isRaceDateSaid = true } }
                    asking = .day
                }
                    .steelPopover(isPresented: isAsking(.day), width: 340) {
                        DatePicker("Le jour", selection: day, in: Date.now..., displayedComponents: .date).datePickerStyle(.graphical).labelsHidden().padding(12)
                            .environment(\.locale, AppLanguage.locale)
                    }
            }
            // The time left is said once there is a day to count to, and as what it leaves room for.
            if isDated {
                VStack(alignment: .leading, spacing: 2) {
                    SteelSentence(Self.left(weeks: weeks), size: 34).contentTransition(.numericText())
                    Text(OnboardingIntentionDraft.preparationVerdict(weeks: weeks)).font(SteelType.label).foregroundStyle(SharpitColor.slate)
                }
                .padding(.top, SharpitSpacing.xl)
            }
            if let distances = store.intention.selectedFormat?.distances {
                SteelFacts(facts: SteelGoalFormPage.facts(distances)).padding(.top, SharpitSpacing.lg)
            }
        }
    }

    private var isDated: Bool { store.intention.isRaceDateSaid == true }

    private var day: Binding<Date> {
        Binding(get: { store.intention.raceDate }, set: { date in
            withAnimation(.snappy) { (store.intention.raceDate, store.intention.isRaceDateSaid) = (date, true) }
            asking = nil
        })
    }

    private var weeks: Int { max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: store.intention.raceDate).day ?? 0) / 7 }

    static func left(weeks: Int) -> String {
        switch weeks {
        case 0: String(localized: "C’est cette semaine.")
        case 1: String(localized: "1 semaine pour la préparer.")
        default: String(localized: "\(weeks) semaines pour la préparer.")
        }
    }

    /// The athlete's own sports first in the menu, nothing taken away.
    private var formats: [SteelChoice] {
        RaceDiscipline.allCases.map { discipline in
            SteelChoice(title: discipline.label, isChosen: store.intention.discipline == discipline, children: RaceFormatCatalog.formats(for: discipline).map { format in
                SteelChoice(title: format.label, effect: SteelGoalFormPage.facts(format.distances).map(\.value).joined(separator: ", "), isChosen: store.intention.formatKey == format.key) {
                    withAnimation(.snappy) { (store.intention.discipline, store.intention.formatKey) = (discipline, format.key) }
                }
            })
        }
    }

    // MARK: - A figure

    /// Every figure in sight, then the one chosen: what it is, its value, and the rule that sets it.
    private var figure: some View {
        let preset = store.intention.metricPreset
        return VStack(alignment: .leading, spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 20) {
                ForEach(OnboardingMetricPreset.offered(for: Set(store.sports))) { option in
                    SteelAimBall(name: option.shortTitle, symbol: option.symbol, ink: SteelSports.ink(option.sport), isChosen: option == preset, diameter: 58) {
                        store.intention.choose(option)
                        if store.intention.metricValue == nil { store.intention.metricValue = option.resting }
                    }
                }
            }
            if let preset {
                let value = store.intention.metricValue ?? preset.resting
                VStack(alignment: .leading, spacing: 0) {
                    SteelSentence(preset.words(value), size: 48).contentTransition(.numericText())
                    Text(preset.meaning).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                    SteelRule(
                        name: preset.title, value: Binding(get: { value }, set: { store.intention.metricValue = $0 }),
                        scale: SteelRuleScale(range: preset.range, step: 15, unit: preset.isTime ? .pace : .one)
                    )
                    .padding(.top, SharpitSpacing.sm)
                }
                .padding(.top, SharpitSpacing.xl)
                .id(preset.id)
                .transition(.opacity)
            }
        }
    }
}

/// One way among a few, as the sports are: a ball that takes its colour once chosen.
private struct SteelAimBall: View {
    let name: String
    let symbol: String
    let ink: SteelInk
    let isChosen: Bool
    var diameter: CGFloat = 74
    let choose: () -> Void

    var body: some View {
        Button { withAnimation(.snappy) { choose() } } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: diameter * 0.4, weight: .semibold))
                    .foregroundStyle(isChosen ? .white : SharpitColor.foreground)
                    .frame(width: diameter, height: diameter)
                    .sharpitGlassControl(in: Circle(), tint: isChosen ? ink.color : nil, fallback: SharpitColor.tile)
                Text(name).font(SteelType.font(diameter > 60 ? 16 : 14, weight: isChosen ? .medium : .regular)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// Who they are: a name, a sex and an age in a sentence, the height on an upright rail, the weight on a flat one.
struct SteelFirstYou: View {
    @Binding var draft: OnboardingIdentityDraft
    @State private var isNaming = false
    @State private var isAging = false
    /// Where the rails rest before a finger moves them: not an answer.
    @State private var height = 172
    @State private var weight = 70

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelWordFlow {
                SteelSentence(String(localized: "Je m’appelle"), size: 26)
                GlassWord(draft.trimmedFirstName.isEmpty ? String(localized: "ton prénom ?") : draft.trimmedFirstName + ",", size: 26) { isNaming = true }
                    .steelPopover(isPresented: $isNaming) { SteelTextPanel(prompt: String(localized: "Ton prénom"), text: $draft.firstName) }
                SteelSentence(String(localized: "je suis"), size: 26)
                GlassMenu(Self.words(draft.sex), size: 26, choices: [AthleteSex.female, .male, .other].map { sex in
                    SteelChoice(title: Self.words(sex).trimmingCharacters(in: [","]).capitalizedStart, isChosen: draft.sex == sex) { withAnimation(.snappy) { draft.sex = sex } }
                })
                GlassWord(draft.birthDate.map { String(localized: "\(SteelAge.age(born: $0)) ans.") } ?? String(localized: "quel âge ?"), size: 26) {
                    if draft.birthDate == nil { draft.birthDate = SteelAge.birth(atAge: 35) }
                    isAging = true
                }
                .steelRule(String(localized: "Ton âge"), value: age, in: SteelAge.range, isPresented: $isAging)
            }
            SteelHeightRail(value: Binding(get: { draft.heightCm ?? height }, set: { draft.heightCm = $0 }), isSaid: draft.heightCm != nil).padding(.top, SharpitSpacing.lg)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    SteelSentence("\(draft.weightKg ?? weight) kg", size: 48).contentTransition(.numericText())
                    Text("ton poids").font(SteelType.label).foregroundStyle(SharpitColor.slate)
                }
                .opacity(draft.weightKg == nil ? 0.45 : 1)
                .accessibilityHidden(true)
                SteelSlider(
                    name: String(localized: "Ton poids"), value: Binding(get: { draft.weightKg ?? weight }, set: { draft.weightKg = $0 }),
                    range: SteelMeasures.weight, spoken: String(localized: "\(draft.weightKg ?? weight) kilos")
                )
            }
            .padding(.top, SharpitSpacing.lg)
        }
        .onAppear {
            if let known = draft.heightCm { height = known }
            if let known = draft.weightKg { weight = known }
        }
    }

    private var age: Binding<Int> {
        Binding(get: { draft.birthDate.map { SteelAge.age(born: $0) } ?? 35 }, set: { if $0 != draft.birthDate.map({ SteelAge.age(born: $0) }) { draft.birthDate = SteelAge.birth(atAge: $0) } })
    }

    static func words(_ sex: AthleteSex?) -> String {
        switch sex {
        case .female: String(localized: "une femme,")
        case .male: String(localized: "un homme,")
        case .other: String(localized: "autre,")
        case nil: String(localized: "homme, femme ?")
        }
    }
}

/// A height on an upright rail, its number riding with the slide.
struct SteelHeightRail: View {
    @Binding var value: Int
    let isSaid: Bool
    var tall: CGFloat = 290

    @State private var valueAtTouch: Int?
    private static let end: CGFloat = 31
    private static let knob: CGFloat = 44

    var body: some View {
        GeometryReader { proxy in
            let range = SteelMeasures.height
            let run = tall - 2 * Self.end
            let y = tall - Self.end - run * CGFloat(value - range.lowerBound) / CGFloat(range.count - 1)
            let x = proxy.size.width - Self.knob / 2
            SteelTrack(parts: [.init(amount: tall - y, color: SteelColor.fill)], total: tall, height: 34)
                .frame(width: tall).rotationEffect(.degrees(-90)).position(x: x, y: tall / 2)
            SteelHeightMarks(range: range, end: Self.end).frame(width: 110, height: tall).position(x: x - 34 - 55, y: tall / 2)
            SteelKnob(symbol: "chevron.up.chevron.down", diameter: Self.knob).position(x: x, y: y)
            VStack(alignment: .leading, spacing: 0) {
                SteelSentence(SteelMeasures.words(height: value), size: 48).contentTransition(.numericText()).fixedSize()
                Text("ta taille").font(SteelType.label).foregroundStyle(SharpitColor.slate)
            }
            .opacity(isSaid ? 1 : 0.45)
            .offset(y: min(tall - 86, max(0, y - 34)))
        }
        .frame(height: tall)
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 2)
            .onChanged { touch in
                if valueAtTouch == nil { SharpitHaptics.prepare() }
                let start = valueAtTouch ?? value
                valueAtTouch = start
                move(to: start - Int((touch.translation.height / (tall - 2 * Self.end) * CGFloat(SteelMeasures.height.count - 1)).rounded()))
            }
            .onEnded { _ in valueAtTouch = nil })
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement()
        .accessibilityLabel("Ta taille")
        .accessibilityValue(SteelMeasures.words(height: value))
        .accessibilityAdjustableAction { move(to: value + ($0 == .increment ? 1 : -1)) }
    }

    private func move(to wanted: Int) {
        let next = min(SteelMeasures.height.upperBound, max(SteelMeasures.height.lowerBound, wanted))
        guard next != value || !isSaid else { return }
        value = next
        SharpitHaptics.play(.notch(major: next.isMultiple(of: 10)))
    }
}

private struct SteelHeightMarks: View {
    let range: ClosedRange<Int>
    let end: CGFloat

    var body: some View {
        Canvas { context, size in
            for mark in range {
                let y = size.height - end - (size.height - 2 * end) * CGFloat(mark - range.lowerBound) / CGFloat(range.count - 1)
                let isTen = mark.isMultiple(of: 10), isFive = mark.isMultiple(of: 5)
                var line = Path()
                line.move(to: CGPoint(x: size.width, y: y))
                line.addLine(to: CGPoint(x: size.width - (isTen ? 24 : isFive ? 16 : 10), y: y))
                context.stroke(line, with: .color(SharpitColor.foreground.opacity(isTen ? 0.55 : 0.3)), lineWidth: isTen ? 1.6 : 1)
                if isTen {
                    context.draw(Text(verbatim: SteelMeasures.words(height: mark)).font(SteelType.fixed(13)).foregroundStyle(SharpitColor.foreground.opacity(0.74)), at: CGPoint(x: size.width - 32, y: y), anchor: .trailing)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// How often, and which days: the days are touched on the week's own rail.
struct SteelFirstDays: View {
    let store: OnboardingStore
    @State private var isCounting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelQuestion(title: String(localized: "Ta semaine ?"))
            SteelWordFlow {
                SteelSentence(String(localized: "Je peux"), size: 28)
                GlassWord(store.sessionsPerWeek == 1 ? String(localized: "1 séance") : String(localized: "\(store.sessionsPerWeek) séances"), size: 28) { isCounting = true }
                    .steelRule(
                        String(localized: "Séances par semaine"),
                        value: Binding(get: { max(1, store.sessionsPerWeek) }, set: { store.setSessionsPerWeek($0) }),
                        in: 1...7, unit: .named((0...7).map(String.init)), step: 46, isPresented: $isCounting
                    )
                SteelSentence(String(localized: "par semaine."), size: 28)
            }
            .padding(.top, SharpitSpacing.lg)
            SteelDaysRail(chosen: Set(store.availability.availableWeekdays)) { store.toggleWeekday($0) }.padding(.top, 46)
            Text("Touche les jours où tu peux.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg)
        }
        .onAppear { store.proposeWeekIfNeeded() }
    }
}

/// Seven places on the rail, Monday first; the server counts them from Sunday.
struct SteelDaysRail: View {
    let chosen: Set<Int>
    let touch: (Int) -> Void

    var body: some View {
        SteelSevenSeats(labels: Self.order.map { OnboardingWeekday.shortLabels[$0].lowercased() }) { place in
            let day = Self.order[place]
            Button { withAnimation(.snappy) { touch(day) } } label: {
                Color.clear.overlay {
                    SteelBall(tint: SteelColor.fill).padding(-SteelBall.margin).frame(width: 40, height: 40)
                        .scaleEffect(chosen.contains(day) ? 1 : 0.4).opacity(chosen.contains(day) ? 1 : 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(OnboardingWeekday.label(day))
            .accessibilityAddTraits(chosen.contains(day) ? .isSelected : [])
        }
    }

    static let order = [1, 2, 3, 4, 5, 6, 0]
}

/// The week's rail with nothing poured in it, seven places on it, and a name under each.
struct SteelSevenSeats<Seat: View>: View {
    let labels: [String]
    @ViewBuilder let seat: (Int) -> Seat

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                SteelTrack(total: 1)
                HStack(spacing: 0) { ForEach(0..<7, id: \.self) { seat($0).frame(maxWidth: .infinity, maxHeight: .infinity) } }
            }
            .frame(height: 52)
            HStack(spacing: 0) {
                ForEach(Array(labels.enumerated()), id: \.offset) { Text($0.element).font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity) }
            }
            .accessibilityHidden(true)
        }
    }
}
