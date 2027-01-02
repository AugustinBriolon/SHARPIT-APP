import SwiftUI

/// The body as it stands now, never another day: one sentence, the figure in its light, then four chapters that each
/// answer one question, the day first (mock-up chosen by the athlete, 2027-01-01, `docs/adr/0123`).
struct SteelBodyPage: View {
    @Bindable var store: SteelBodyStore
    let open: SteelOpener

    /// « Toi » and its thresholds, opened over this page.
    let me: SteelMeStore

    /// What leads to « Toi », each its own door.
    private enum Door: Hashable, Identifiable {
        case thresholds, me
        var id: Self { self }
    }

    @State private var door: Door?
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
    @State private var turntable = SteelTurntable(facing: 0.35)
    @Environment(\.scenePhase) private var scenePhase
    /// Garmin is named beside what its watch measured.
    @Environment(\.steelReadsGarmin) private var readsGarmin
    @Environment(\.features) private var features
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let day = TrainingDayId.today()
        SteelLeaf(small: String(localized: "Santé"), width: .wide, sky: .hike) {
            sentence(day).padding(.top, SharpitSpacing.xs)
            SteelSides(lift: SharpitSpacing.xs) {
                figure.padding(.top, SharpitSpacing.md)
            } trailing: {
                today(day)
                ForEach(chapters, id: \.self) { chapter in
                    SharpitColor.divider.frame(height: 1)
                    switch chapter {
                    case .weight: weight
                    case .heart: heart
                    case .age: age
                    }
                }
                failure
                BodyCredit().padding(.top, SharpitSpacing.xs)
            }
        }
        .refreshable { await store.refresh() }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { SteelMore(choices: ways) }
            ToolbarItem(placement: .topBarTrailing) {
                SteelMenu(choices: notes) { Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).frame(width: 36, height: 36).contentShape(.circle) }
                    .accessibilityLabel("Noter quelque chose")
            }
        }
        .steelPush(item: $store.leaf.only { !$0.isWritten }) { leaf in
            SteelBodyLeafPage(store: store, leaf: leaf, open: open, day: TrainingDayId.today())
        }
        .steelSheet(item: $store.leaf.only(\.isWritten)) { leaf in
            SteelBodyLeafPage(store: store, leaf: leaf, open: open)
        }
        .steelPush(item: $door) { door in
            Group {
                switch door {
                case .thresholds: SteelMeLeafPage(store: me, route: .thresholds, open: open)
                case .me: SteelMePage(store: me, open: open)
                }
            }
        }
        .task {
            async let now: Void = store.day.read(day, ifStale: true)
            async let week: Void = store.day.readBodyDays(around: day)
            async let rest: Void = store.loadIfStale()
            _ = await (now, week, rest)
        }
        // A session may have come in while the app was away.
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await store.muscles.load() } } }
        .onChange(of: store.leaf) { _, leaf in if let leaf { store.settle(leaf, on: day) } }
    }

    // MARK: - The bar

    private var ways: [SteelChoice] {
        (store.overview.map { $0.synthesis.normed > 0 } == true ? [SteelChoice(title: String(localized: "Partager ton bilan"), symbol: "square.and.arrow.up") { store.leaf = .share }] : []) + [
            SteelChoice(title: String(localized: "Tes seuils"), effect: store.profile?.runThresholdPaceSecPerKm.map { String(localized: "\(ProfileFieldFormat.pace($0)) au km") }, symbol: "gauge.with.needle") { door = .thresholds },
            SteelChoice(title: String(localized: "Toi et les réglages"), symbol: "person") { door = .me },
        ] + (store.sex == .male || store.sex == .female ? [] : [
            // Neither said: the body shown is theirs to choose.
            SteelChoice(title: shape == .man ? String(localized: "Montrer un corps de femme") : String(localized: "Montrer un corps d’homme"), symbol: "figure.stand") { shape = shape == .man ? .woman : .man },
        ])
    }

    /// What only the athlete can say.
    private var notes: [SteelChoice] {
        [
            SteelChoice(title: String(localized: "J’ai mal quelque part"), symbol: "bandage") { store.leaf = .hurt },
            SteelChoice(title: String(localized: "Mon poids"), symbol: "scalemass") { store.leaf = .marker(.weight) },
        ] + (features.isOn(.journal) ? [SteelChoice(title: String(localized: "Mon journal"), symbol: "book.closed") { store.leaf = .journal }] : []) + [
            SteelChoice(title: String(localized: "Une analyse de sang"), symbol: "drop") { store.leaf = .bloodImport },
        ]
    }

    // MARK: - The figure

    private func sentence(_ day: String) -> some View {
        let said = SteelBodySentence(store.day.reads[day]?.recovery)
        return SteelWordFlow {
            SteelSentence(said.lead, size: 26)
            GlassWord(said.word) { store.leaf = .recovery }
        }
    }

    private var isRegular: Bool { sizeClass == .regular }

    /// Large where its panels still say their names beside it: with the sidebar open, half an iPad mini is an iPhone.
    @ViewBuilder
    private var figure: some View {
        if isRegular {
            ViewThatFits(in: .horizontal) {
                figure(isLarge: true)
                figure(isLarge: false)
            }
        } else {
            figure(isLarge: false)
        }
    }

    private func figure(isLarge: Bool) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 24)) : AnyLayout(HStackLayout(spacing: SharpitSpacing.md))
        return layout {
            SteelHuman(muscles: store.muscles.reading?.muscles ?? [], shape: SteelHumanShape(store.sex, chosen: shape), turntable: turntable) { _ in store.leaf = .muscles }
                .frame(width: isLarge ? 250 : 184, height: isLarge ? 540 : 440)
                .background(alignment: .bottom) { SteelFloor() }
                .background { RadialGradient(colors: [SteelInk.hike.color.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: 210).frame(width: 420, height: 420).accessibilityHidden(true) }
                .accessibilityAddTraits(.isButton)
            VStack(spacing: SharpitSpacing.xl) {
                aside(String(localized: "Muscles")) { store.leaf = .muscles } content: {
                    let loaded = store.loaded
                    if loaded.isEmpty { said(store.hasMuscles ? String(localized: "Tous frais") : String(localized: "Après ta prochaine séance")) }
                    ForEach(loaded.prefix(3)) { entry in
                        gauge(MuscleFreshnessReadout.name(entry), "\(entry.freshnessPct) %") { SteelFreshBar(percent: entry.freshnessPct) }
                    }
                }
                aside(String(localized: "Zones sensibles")) { store.leaf = .zones } content: {
                    // All that is followed: said empty because nothing hurt, it read as nothing known (the athlete, 2027-01-02).
                    let followed = SteelFollowed(store.sore)
                    ForEach(followed.pains.prefix(3)) { zone in
                        let severity = zone.severity ?? 0
                        gauge(zone.title, severity > 0 ? "\(severity)/10" : SteelZoneWords.state(zone)) { SteelPainDots(severity: severity) }
                    }
                    if let traits = followed.traits { said(traits) }
                    if store.sore.isEmpty { said(store.zones.zones == nil ? zonesMissing : String(localized: "Rien ne fait mal")) }
                }
            }
        }
    }

    /// Not read yet is never « nothing ».
    private var zonesMissing: String {
        if case .failed = store.zones.phase { String(localized: "Je n’arrive pas à les lire") } else { String(localized: "Je lis tes zones") }
    }

    /// What stands beside the body, on the sky itself; whole, it opens its page.
    private func aside(_ title: String, action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                HStack(spacing: 6) {
                    Text(title).font(SteelType.font(16, weight: .semibold, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.8)
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
                }
                content()
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
    }

    private func said(_ words: String) -> some View { Text(words).font(SteelType.font(16, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate) }

    private func gauge(_ name: String, _ value: String, @ViewBuilder bar: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(name).font(SteelType.font(14, weight: .medium, relativeTo: .subheadline)).lineLimit(2)
                Spacer(minLength: 2)
                Text(value).font(SteelType.font(14, relativeTo: .footnote)).monospacedDigit().foregroundStyle(SharpitColor.slate).fixedSize()
            }
            bar()
        }
    }

    // MARK: - The chapters

    private enum Chapter: CaseIterable { case weight, heart, age }

    private func watch(_ keys: V1HealthMarker.Key...) -> V1HealthWatch? { store.overview?.watch.first { watch in keys.contains { $0.rawValue == watch.key } } }

    /// What the server says to keep an eye on comes first; one with nothing read is not there.
    private var chapters: [Chapter] {
        guard store.overview != nil else { return [] }
        let known: [Chapter] = Chapter.allCases.filter { chapter in
            switch chapter {
            case .weight: [.weight, .bodyFatPct, .visceralFat].contains { store.marker($0) != nil }
            case .heart: [.restingHr, .hrv, .respiration].contains { store.marker($0) != nil }
            case .age: true
            }
        }
        func isApart(_ chapter: Chapter) -> Bool {
            switch chapter {
            case .weight: watch(.weight) != nil
            case .heart: watch(.restingHr, .hrv) != nil
            case .age: false
            }
        }
        return known.filter(isApart) + known.filter { !isApart($0) }
    }

    private func figure(_ key: V1HealthMarker.Key, opens: Bool = false, note: (V1HealthMarker) -> String?) -> SteelGauged? {
        store.marker(key).map { SteelGauged(name: SteelHealthWords.name(key), value: SteelHealthWords.says($0), note: note($0), place: nil, usual: nil, opens: opens, isApart: watch(key) != nil) }
    }

    private var weight: some View {
        let marker = store.marker(.weight), change = SteelChapterWords.change(store.track(.weight, on: TrainingDayId.today())), watch = watch(.weight)
        return SteelChapter(said: .weight(marker, change: change, watch: watch), open: { store.leaf = .marker(.weight) }) {
            if let marker { SteelDialSign(value: marker.value, target: marker.target) } else { Image(systemName: "scalemass").font(.system(size: 34)).foregroundStyle(SteelInk.indigo.color) }
        } figures: {
            figure(.weight) { marker in watch != nil ? change.map { $0 > 0 ? String(localized: "en hausse") : String(localized: "en baisse") } : SteelMarkerWords.note(marker) }
            figure(.bodyFatPct, note: SteelMarkerWords.note)
            figure(.visceralFat, note: SteelMarkerWords.note)
        }
    }

    private var heart: some View {
        let pulse = store.marker(.restingHr)
        return SteelChapter(said: .heart(pulse: pulse, variability: store.marker(.hrv), watch: watch(.restingHr, .hrv)), open: { store.leaf = .marker(.restingHr) }) {
            SteelBeatSign(bpm: pulse?.value ?? 60)
        } figures: {
            figure(.restingHr, note: SteelHealthWords.moved)
            figure(.hrv, note: SteelHealthWords.moved)
            figure(.respiration) { marker in marker.trend?.stable == false ? SteelHealthWords.moved(marker) : String(localized: "par minute") }
        }
    }

    private var age: some View {
        let synthesis = store.overview?.synthesis, age = synthesis?.biologicalAge, needsPro = age == nil && synthesis?.biologicalAgeRequiresPro == true, tests = store.blood.tests
        return SteelChapter(said: .age(age, needsPro: needsPro), open: { store.leaf = .age }) {
            SteelTrunkSign(gap: age.map { age in age.chronologicalYears.map { Int(age.years.rounded()) - Int($0.rounded()) } ?? 0 })
        } figures: {
            if let age {
                SteelGauged(name: String(localized: "Âge du corps"), value: String(localized: "\(Int(age.years.rounded())) ans"), note: age.chronologicalYears.map { String(localized: "toi, \(Int($0.rounded())) ans") }, place: nil, usual: nil)
            }
            figure(.vo2max, note: SteelMarkerWords.note)
            // Without a test there is nothing to say of the blood, and nothing to ask for.
            if let last = tests.first {
                SteelGauged(name: String(localized: "Sang"), value: tests.count == 1 ? String(localized: "1 bilan") : String(localized: "\(tests.count) bilans"), note: SteelBodyWords.shortDay(last.sampledAt), place: nil, usual: nil)
            }
        }
    }

    @ViewBuilder
    private var failure: some View {
        if store.overview == nil, case .failed(let message) = store.health.phase {
            VStack(alignment: .leading, spacing: 6) {
                SteelWordFlow {
                    SteelSentence(String(localized: "Le reste ne vient pas,"), size: 19)
                    GlassWord(String(localized: "réessayer ?"), size: 19) { Task { await store.load() } }
                }
                Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate)
            }
            .padding(.top, SharpitSpacing.md)
        }
    }

    // MARK: - The day

    private func today(_ day: String) -> some View {
        let read = store.day.reads[day], effort = read?.effort, sleep = read?.sleep
        let order: [SteelGauge.Kind] = [.recovery, .sleep, .effort, .fuel]
        let gauges = store.day.gauges(on: day).followed(features).sorted { (order.firstIndex(of: $0.kind) ?? 9) < (order.firstIndex(of: $1.kind) ?? 9) }
        let isBegun = store.journal.trainingDayId == TrainingDayId.today() && store.journal.entry.hasAnyAnswer
        return SteelChapter(
            said: .day(recovery: read?.recovery?.readinessScore, strain: effort?.strain.score, aim: effort?.targetBand.map { min($0.low, $0.high)...max($0.low, $0.high) }, watch: watch(.sleep)),
            source: readsGarmin ? "Garmin" : nil
        ) {
            TimelineView(.everyMinute) { time in
                SteelDayRound(
                    bed: sleep?.bedtimeMin, wake: sleep?.wakeMin, sessions: (store.day.bodily.days[day]?.sessions ?? []).map { $0.startMin...($0.startMin + max(0, $0.minutes)) },
                    now: time.date.timeIntervalSince(Calendar.current.startOfDay(for: time.date)) / 60
                )
            }
        } figures: {
            ForEach(gauges.filter { $0.kind != .fuel }) { gauge in
                entry(gauge.name, value(gauge, day), note(gauge, day)) { store.leaf = leaf(of: gauge.kind) }
            }
            if let steps = figure(.steps, opens: true, note: SteelHealthWords.moved) { Button { store.leaf = .marker(.steps) } label: { steps }.buttonStyle(.sharpitPressable) }
            ForEach(gauges.filter { $0.kind == .fuel }) { gauge in
                entry(String(localized: "Repas"), value(gauge, day), note(gauge, day)) { store.leaf = .fuel }
            }
            if features.isOn(.journal) {
                entry(String(localized: "Journal"), isBegun ? String(localized: "Commencé") : String(localized: "À remplir"), String(localized: "quelques touches")) { store.leaf = .journal }
            }
        }
    }

    /// One figure of the day, whole, opens its page.
    private func entry(_ name: String, _ value: String, _ note: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) { SteelGauged(name: name, value: value, note: note, place: nil, usual: nil, opens: true) }.buttonStyle(.sharpitPressable)
    }

    private func value(_ gauge: SteelGauge, _ day: String) -> String {
        switch gauge.kind {
        case .effort: store.day.reads[day]?.effort?.strain.score.map(EffortReadout.strain) ?? gauge.says
        case .fuel: store.day.food(on: day).map { $0.calories > 0 } == true ? "\(gauge.says) kcal" : gauge.says.capitalizedStart
        case .recovery, .sleep: gauge.says
        }
    }

    private func note(_ gauge: SteelGauge, _ day: String) -> String? {
        let read = store.day.reads[day]
        switch gauge.kind {
        case .recovery: return read?.recovery?.readinessScore.map { _ in String(localized: "sur 100") }
        case .sleep:
            guard let sleep = read?.sleep, let minutes = sleep.durationMin else { return nil }
            let gap = sleep.targetDeltaMin ?? minutes - sleep.targetMin
            return gap <= -10 ? String(localized: "\(SteelBodyWords.minutes(-gap)) de moins") : String(localized: "objectif tenu")
        case .effort:
            guard let effort = read?.effort, effort.strain.score != nil else { return nil }
            return effort.targetBand.map { String(localized: "vise \(SteelBodyWords.number(min($0.low, $0.high).rounded())) à \(SteelBodyWords.number(max($0.low, $0.high).rounded()))") } ?? String(localized: "sur \(EffortReadout.strainScale)")
        case .fuel: return store.day.food(on: day).map { $0.calories > 0 } == true ? gauge.goal : String(localized: "rien d’écrit")
        }
    }

    private func leaf(of kind: SteelGauge.Kind) -> SteelBodyLeaf {
        switch kind {
        case .recovery: .recovery
        case .fuel: .fuel
        case .sleep: .sleep
        case .effort: .effort
        }
    }
}

/// How much it hurts, from none to ten, on ten small beads.
struct SteelPainDots: View {
    let severity: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...10, id: \.self) { Capsule().fill($0 <= severity ? SteelInk.rose.color : SharpitColor.divider).frame(height: 5) }
        }
        .accessibilityHidden(true)
    }
}

private extension SteelBodyLeaf {
    /// Something to fill in rather than to read.
    var isWritten: Bool { [.hurt, .bloodImport, .share].contains(self) }
}

/// A page of the body, wherever it was asked from.
struct SteelBodyLeafPage: View {
    let store: SteelBodyStore
    let leaf: SteelBodyLeaf
    let open: SteelOpener
    /// The day it opens on; nil follows Jour's.
    var day: String?

    var body: some View {
        switch leaf {
        case .fuel: SteelFoodPage(store: store.food, journal: store.journal, marker: store.day.marker(.nutrition), open: open)
        case .journal: SteelJournalPage(store: store.journal, effects: store.effects, marker: store.day.marker(.journal), open: open)
        case .sleep: SteelSleepPage(store: store, open: open, turned: day)
        case .recovery: SteelRecoveryPage(store: store, open: open, turned: day)
        case .effort: SteelStrainPage(store: store, open: open, turned: day)
        case .muscles: SteelMusclesPage(store: store)
        case .zones: SteelZonesPage(store: store, open: open)
        case .zone(let id): SteelZonePage(store: store, id: id, open: open)
        case .hurt: SteelHurtPage(store: store, zone: nil)
        case .marker(let key): SteelMarkerPage(store: store, key: key)
        case .age: SteelAgePage(store: store)
        case .blood: SteelBloodPage(store: store)
        case .bloodImport: SteelBloodImportPage(store: store)
        case .share: SteelSharePage(store: store)
        }
    }
}

enum SteelMarkerWords {
    /// « 62,4 kg ».
    static func says(_ marker: V1HealthMarker) -> String {
        [marker.key == .steps ? Int(marker.value.rounded()).formatted(.number.locale(AppLanguage.locale)) : SanteReadout.value(marker).text, unit(marker.key)].compactMap(\.self).joined(separator: " ")
    }

    static func name(_ key: V1HealthMarker.Key) -> String {
        key == .restingHr ? String(localized: "Pouls au repos") : SanteReadout.title(key)
    }

    static func unit(_ key: V1HealthMarker.Key) -> String? {
        switch key {
        case .weight: "kg"
        case .bodyFatPct, .musclePct: "%"
        case .hrv: "ms"
        default: nil
        }
    }

    static func ink(_ key: V1HealthMarker.Key) -> SteelInk {
        switch key {
        case .restingHr: .rose
        case .hrv, .vo2max, .respiration: .sky
        case .sleep: .sky
        case .weight, .musclePct: .indigo
        case .bodyFatPct, .visceralFat: .gold
        case .steps: .moss
        }
    }

    /// The least swing a marker's usual range is drawn with.
    static func floor(_ key: V1HealthMarker.Key) -> Double {
        switch key {
        case .restingHr: 1.5
        case .hrv: 3.5
        case .sleep: 25
        case .vo2max, .visceralFat: 0.5
        case .weight, .respiration: 0.4
        case .bodyFatPct, .musclePct: 0.3
        case .steps: 600
        }
    }

    /// One short line: the target, else the norm's own words, else the month.
    static func note(_ marker: V1HealthMarker) -> String {
        if let target = marker.target, marker.key == .weight { return String(localized: "cible \(SteelBodyWords.number(target, digits: 1))") }
        return (marker.norm?.label ?? SanteReadout.trend(marker) ?? SanteReadout.basis(marker)).lowercasedFirst
    }
}
