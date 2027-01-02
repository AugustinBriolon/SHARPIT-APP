import SwiftUI

/// What every session is measured against: a pace, a power, a heart, set on the rule or measured by a test.
struct SteelThresholdsPage: View {
    let store: SteelMeStore
    /// A test went in the plan.
    let planned: () -> Void

    private enum Word { case run, easy, bike, swim, heart, top }

    @State private var asking: Word?
    @State private var result: V1ThresholdTestStatus.Result?

    var body: some View {
        let athlete = store.athlete
        SteelLeaf(small: small(athlete)) {
            head(athlete).padding(.top, SharpitSpacing.xs)
            offers
            VStack(spacing: 4) {
                row(.run, .run, athlete.runThresholdPaceSecPerKm.map { ProfileFieldFormat.pace($0) }, String(localized: "Course, au km"))
                    .steelRule(String(localized: "Ton allure sur une heure"), value: pace(.runThresholdPaceSecPerKm, athlete.runThresholdPaceSecPerKm, 300), in: 150...540, unit: .pace, isPresented: isAsking(.run))
                row(.easy, .run, athlete.runEasyPaceSecPerKm.map { ProfileFieldFormat.pace($0) } ?? athlete.runThresholdPaceSecPerKm.map { ProfileFieldFormat.pace(($0 * 1.15).rounded()) }, String(localized: "Course facile, au km"), isLit: false)
                    .steelRule(String(localized: "Ton allure facile"), value: pace(.runEasyPaceSecPerKm, athlete.runEasyPaceSecPerKm, Int((athlete.runThresholdPaceSecPerKm ?? 300) * 1.15)), in: 180...660, unit: .pace, isPresented: isAsking(.easy))
                row(.bike, .bike, athlete.ftpW.map { "\($0) W" }, String(localized: "Vélo, sur une heure"))
                    .steelRule(String(localized: "Ta puissance sur une heure"), value: whole(.ftpW, athlete.ftpW, 200), in: 60...500, isPresented: isAsking(.bike))
                row(.swim, .swim, athlete.swimCssSecPer100m.map { ProfileFieldFormat.pace($0) }, String(localized: "Natation, aux 100 m"))
                    .steelRule(String(localized: "Ton allure de nage"), value: pace(.swimCssSecPer100m, athlete.swimCssSecPer100m, 120), in: 55...240, unit: .pace, isPresented: isAsking(.swim))
            }
            .disabled(!store.isRead)
            .padding(.top, SharpitSpacing.md)
            SteelAsk(lead: String(localized: "Ton bassin fait"), word: athlete.defaultPoolLengthM.map { "\($0) m." } ?? String(localized: "combien ?"), choices: [25, 50].map { (length: Int) in
                SteelChoice(title: "\(length) m", isChosen: athlete.defaultPoolLengthM == length) { store.set { $0.set(.defaultPoolLengthM, int: length) } }
            }, size: 19)
            .padding(.top, SharpitSpacing.md)
            heart(athlete).padding(.top, SharpitSpacing.xl)
            tests
            measured(athlete)
            past
        }
        .steelPush(item: $result) { result in
            SteelTestPage(store: store, result: result)
        }
        .onDisappear { store.settle() }
        .task {
            async let history: Void = SharpitLastAnswer.load(store.profile) { await store.profile.loadHistory() }
            async let preview: Void = SharpitLastAnswer.load(store.suggestions) { await store.suggestions.loadPreview() }
            async let tests: Void = store.tests.load()
            if !store.isRead { await store.profile.load() }
            _ = await (history, preview, tests)
        }
    }

    private func small(_ athlete: V1AthleteProfile) -> String {
        guard let day = athlete.thresholdsSyncedAt else { return String(localized: "Tes seuils") }
        return String(localized: "Tes seuils, lus sur ta montre le \(SteelSeasonWords.day(day))")
    }

    private func isAsking(_ word: Word) -> Binding<Bool> { Binding(get: { asking == word }, set: { if !$0, asking == word { asking = nil } }) }

    // MARK: - The proposal

    private func head(_ athlete: V1AthleteProfile) -> some View {
        SteelWordFlow {
            if let change = store.suggestions.offered.first {
                SteelSentence(String(localized: "Tes records disent \(change.to),"), size: 26)
                GlassMenu(String(localized: "on change ?"), size: 26, choices: [
                    SteelChoice(title: store.suggestions.accepted.count > 1 ? String(localized: "Oui, les \(store.suggestions.accepted.count)") : String(localized: "Oui"), effect: ThresholdSuggestionReadout.window(store.suggestions.preview?.estimates.windowDays)) {
                        store.settle()
                        withAnimation(.smooth) { _ = store.suggestions.apply(to: store.profile) }
                    },
                ])
            } else if let pace = athlete.runThresholdPaceSecPerKm {
                SteelSentence(String(localized: "Tu tiens une heure à \(ProfileFieldFormat.pace(pace))."), size: 26)
            } else {
                SteelSentence(String(localized: "Dis-moi ce que tu tiens une heure."), size: 26)
            }
        }
    }

    /// Each proposal, kept or left out.
    @ViewBuilder
    private var offers: some View {
        let offered = store.suggestions.offered
        if !offered.isEmpty {
            VStack(spacing: 0) {
                ForEach(offered) { change in
                    Toggle(isOn: Binding(get: { store.suggestions.isAccepted(change.field) }, set: { _ in store.suggestions.toggle(change.field) })) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(change.label).font(SteelType.row).tracking(-0.4)
                            Text(String(localized: "\(change.to), au lieu de \(change.from)")).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .toggleStyle(.steel).frame(minHeight: 58)
                }
            }
            .padding(.top, SharpitSpacing.md)
        }
    }

    // MARK: - Figures

    private func row(_ word: Word, _ sport: V1ActivityType, _ value: String?, _ name: String, isLit: Bool = true) -> some View {
        Button { asking = word } label: {
            HStack(spacing: 14) {
                SteelEngraving(mark: .symbol(sport.steelSymbol), ink: sport.steelInk, isLit: isLit && value != nil, size: 32).frame(width: 38).opacity(isLit ? 1 : 0)
                VStack(alignment: .leading, spacing: -1) {
                    Text(value ?? String(localized: "à dire")).font(SteelType.font(26, weight: .medium, relativeTo: .title)).tracking(-1).contentTransition(.numericText())
                    Text(name).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 66).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(value ?? String(localized: "à dire"))")
    }

    private func pace(_ field: AthleteProfileField, _ value: Double?, _ resting: Int) -> Binding<Int> {
        Binding(get: { value.map { Int($0.rounded()) } ?? resting }, set: { next in store.slide { $0.set(field, double: Double(next)) } })
    }

    private func whole(_ field: AthleteProfileField, _ value: Int?, _ resting: Int) -> Binding<Int> {
        Binding(get: { value ?? resting }, set: { next in store.slide { $0.set(field, int: next) } })
    }

    // MARK: - The heart

    private func heart(_ athlete: V1AthleteProfile) -> some View {
        let method = athlete.hrZoneMethod ?? .lthr
        // The resting heart is not on the profile: on the reserve, the zones stay in percent.
        let bounds = HrZoneBounds.bpm(method, maxHr: athlete.maxHr, lthr: athlete.lthr, restingHr: nil)
        return VStack(alignment: .leading, spacing: 0) {
            SteelWordFlow {
                SteelSentence(String(localized: "Ton cœur monte à"), size: 19)
                GlassWord(athlete.maxHr.map { "\($0)," } ?? String(localized: "combien ?"), size: 19) { asking = .top }
                    .steelRule(String(localized: "Ton cœur au plus haut"), value: whole(.maxHr, athlete.maxHr, 185), in: 120...230, isPresented: isAsking(.top))
                SteelSentence(String(localized: "et tient une heure à"), size: 19)
                GlassWord(athlete.lthr.map { "\($0)." } ?? String(localized: "combien ?"), size: 19) { asking = .heart }
                    .steelRule(String(localized: "Ton cœur sur une heure"), value: whole(.lthr, athlete.lthr, 165), in: 100...215, isPresented: isAsking(.heart))
            }
            .disabled(!store.isRead)
            SteelTrack(parts: SteelZoneBounds.efforts.map { .init(amount: 1, color: SteelColor.heat($0)) }, height: 34).padding(.top, SharpitSpacing.lg)
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(SteelZoneBounds.words(bounds ?? HrZoneBounds.percents(method)).enumerated()), id: \.offset) { index, words in
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Zone \(index + 1)").font(SteelType.font(14, weight: .medium, relativeTo: .footnote))
                        Text(words + (bounds == nil ? " %" : "")).font(SteelType.font(12, relativeTo: .caption)).foregroundStyle(SharpitColor.slate)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .combine)
            .padding(.top, SharpitSpacing.sm)
            SteelAsk(lead: String(localized: "Tes zones suivent"), word: Self.words(method) + ".", choices: HrZoneMethod.allCases.map { option in
                SteelChoice(title: Self.words(option).capitalizedStart, isChosen: option == method, children: option == method ? [] : [
                    SteelChoice(title: String(localized: "À partir d'aujourd'hui")) { store.set { $0.setHrZoneMethod(option, scope: .fromToday) } },
                    SteelChoice(title: String(localized: "À tout l'historique")) { store.set { $0.setHrZoneMethod(option, scope: .history) } },
                ])
            }, size: 19)
            .padding(.top, SharpitSpacing.md)
            if method != .lthr, athlete.maxHr == nil { Text("Renseigne ta FC max pour utiliser cette méthode.").steelProse() }
            if method == .hrReserve { Text("La réserve part de ta FC de repos, lue sur ta montre.").steelProse() }
        }
    }

    private static func words(_ method: HrZoneMethod) -> String {
        switch method {
        case .lthr: String(localized: "ton cœur sur une heure")
        case .maxHr: String(localized: "ton cœur au plus haut")
        case .hrReserve: String(localized: "ton cœur au repos et au plus haut")
        }
    }

    // MARK: - Tests

    @ViewBuilder
    private var tests: some View {
        if let status = store.tests.status, store.tests.hasContent {
            SteelHead(title: String(localized: "Mesurer à nouveau")).padding(.top, SharpitSpacing.xl)
            VStack(spacing: 0) {
                ForEach(status.results) { done in
                    Button { result = done } label: { SteelItem(SteelTestWords.name(done.testId), String(localized: "à lire"), note: String(localized: "Fait \(ThresholdTestReadout.dayLabel(done.date))"), mark: Self.mark(done.testId, isLit: true), isStrong: true, opens: true) }
                        .buttonStyle(.plain)
                }
                ForEach(status.scheduled) { SteelItem(SteelTestWords.name($0.testId), String(localized: "prévu"), note: ThresholdTestReadout.dayLabel($0.date).capitalizedStart, mark: Self.mark($0.testId, isLit: true)) }
                ForEach(status.due) { due in
                    SteelMenu(choices: ThresholdTestReadout.days().map { day in
                        SteelChoice(title: day.label) { Task { if await store.tests.schedule(due, on: day.id) { planned() } } }
                    }) { SteelItem(SteelTestWords.name(due.testId), store.tests.busy.contains(due.testId) ? "…" : String(localized: "prévoir"), note: due.summary, mark: Self.mark(due.testId, isLit: false)) }
                }
            }
            if let error = store.tests.error { Text(error).font(SteelType.label).padding(.top, SharpitSpacing.xs) }
        }
    }

    private static func mark(_ testId: String, isLit: Bool) -> SteelEngraving {
        let sport = SteelTestWords.sport(testId)
        return SteelEngraving(mark: .symbol(sport.steelSymbol), ink: sport.steelInk, isLit: isLit, size: 28)
    }

    // MARK: - Over time

    @ViewBuilder
    private func measured(_ athlete: V1AthleteProfile) -> some View {
        let facts = [athlete.vo2maxRunning.map { ("\($0)", String(localized: "VO₂max course")) }, athlete.vo2maxCycling.map { ("\($0)", String(localized: "VO₂max vélo")) }].compactMap(\.self)
        if !facts.isEmpty {
            SteelHead(title: String(localized: "Mesuré par ta montre")).padding(.top, SharpitSpacing.xl).padding(.bottom, 10)
            SteelFacts(facts: facts.map { (value: $0.0, name: $0.1) })
        }
    }

    @ViewBuilder
    private var past: some View {
        let paces = store.profile.history.filter { $0.runThresholdPaceSecPerKm != nil }.sorted { $0.createdAt < $1.createdAt }
        if paces.count > 1, let first = paces.first, let last = paces.last {
            SteelHead(title: String(localized: "Ton allure de course")).padding(.top, SharpitSpacing.xl).padding(.bottom, 8)
            // Faster is higher.
            SteelCurve(values: paces.compactMap { $0.runThresholdPaceSecPerKm.map { -$0 } }, ink: .copper).frame(height: 96)
            SteelEnds(from: Self.end(first), to: Self.end(last)).padding(.top, SharpitSpacing.xs)
        }
    }

    private static func end(_ snapshot: V1ThresholdSnapshot) -> String {
        String(localized: "\(ProfileFieldFormat.pace(snapshot.runThresholdPaceSecPerKm)), \(SteelBodyWords.shortDay(snapshot.createdAt))")
    }
}

nonisolated enum SteelTestWords {
    static func name(_ testId: String) -> String {
        switch testId {
        case "bike-ftp-20": String(localized: "Vélo, 20 min à fond")
        case "run-threshold-30": String(localized: "Course, 30 min à fond")
        default: String(localized: "Natation, 400 puis 200 m")
        }
    }

    static func sport(_ testId: String) -> V1ActivityType {
        testId.hasPrefix("bike") ? .bike : testId.hasPrefix("run") ? .run : .swim
    }

    /// Seconds per 100 m held for long, from a 400 and a 200; nil when the two make no sense.
    static func swimPace(four: Int?, two: Int?) -> Double? {
        guard let four, let two, four > two, two > 0 else { return nil }
        return Double(four - two) / 2
    }
}

/// A test done: what it says, against what was believed, and one touch to keep it.
struct SteelTestPage: View {
    let store: SteelMeStore
    let result: V1ThresholdTestStatus.Result

    @State private var four = ""
    @State private var two = ""
    @State private var asking: Bool?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SteelLeaf(small: String(localized: "\(SteelTestWords.name(result.testId)), \(ThresholdTestReadout.dayLabel(result.date))")) {
            if result.needsSwimTimes {
                SteelWordFlow {
                    SteelSentence(String(localized: "400 m en"), size: 26)
                    time($four, isFour: true)
                    SteelSentence(String(localized: "et 200 m en"), size: 26)
                    time($two, isFour: false)
                }
                .padding(.top, SharpitSpacing.md)
            } else {
                SteelSentence(result.measured == nil ? String(localized: "Je n’ai pas pu le lire.") : String(localized: "Voilà ce que tu tiens."), size: 26).padding(.top, SharpitSpacing.md)
            }
            if !facts.isEmpty { SteelFacts(facts: facts).padding(.top, SharpitSpacing.xl) }
            if result.measured == nil, !result.needsSwimTimes {
                Text("Pas lisible : il faut la puissance (vélo) ou l'enregistrement complet (course)").steelProse().padding(.top, SharpitSpacing.lg)
            }
            if let error = store.tests.error { Text(error).font(SteelType.label).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.lg) }
        } action: {
            Button("Appliquer") {
                Task {
                    guard await store.tests.apply(result, seconds400: seconds(four), seconds200: seconds(two)) else { return }
                    await store.profile.refresh()
                    dismiss()
                }
            }
            .buttonStyle(.steelTempered)
            .disabled(store.tests.busy.contains(result.sessionId) || (result.needsSwimTimes ? swim == nil : result.measured == nil))
        }
    }

    private func seconds(_ text: String) -> Int? { ThresholdTestReadout.seconds(from: text) }
    private var swim: Double? { SteelTestWords.swimPace(four: seconds(four), two: seconds(two)) }

    private func time(_ text: Binding<String>, isFour: Bool) -> some View {
        GlassWord(text.wrappedValue.isEmpty ? String(localized: "combien ?") : text.wrappedValue + (isFour ? "" : "."), size: 26) { asking = isFour }
            .steelPopover(isPresented: Binding(get: { asking == isFour }, set: { if !$0, asking == isFour { asking = nil } })) {
                SteelTextPanel(prompt: "6:52", text: text, keyboard: .numbersAndPunctuation)
            }
    }

    private var facts: [(value: String, name: String)] {
        let new = result.needsSwimTimes ? swim.map { ThresholdTestReadout.clock($0) } : result.measured.flatMap(ThresholdTestReadout.values)
        return [
            new.map { ($0.replacingOccurrences(of: " · ", with: ", "), String(localized: "ton nouveau seuil")) },
            ThresholdTestReadout.values(result.current).map { ($0.replacingOccurrences(of: " · ", with: ", "), String(localized: "l’ancien")) },
        ].compactMap(\.self)
    }
}

nonisolated extension V1ThresholdTestStatus.Result: Hashable {
    static func == (left: Self, right: Self) -> Bool { left.id == right.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
