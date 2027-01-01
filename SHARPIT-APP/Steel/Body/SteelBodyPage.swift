import SwiftUI

/// The body as it stands now, never another day: one sentence, the figure in its light, what is worth watching in full,
/// then today, the month and the norms in small (mock-up chosen by the athlete, 2027-01-01, `docs/adr/0120`).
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
    @State private var isAskingPro = false
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
    @State private var turntable = SteelTurntable(facing: 0.35)
    @Environment(\.scenePhase) private var scenePhase
    /// Garmin is named beside what its watch measured.
    @Environment(\.steelReadsGarmin) private var readsGarmin
    @Environment(\.features) private var features
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        let day = TrainingDayId.today()
        SteelLeaf(small: String(localized: "Santé"), width: .wide, sky: .hike) {
            sentence(day).padding(.top, SharpitSpacing.xs)
            SteelSides(lift: 20) {
                figure.padding(.top, SharpitSpacing.md)
                watched
            } trailing: {
                today(day)
                month
                age
                norms
                beside
                BodyCredit().padding(.top, SharpitSpacing.lg)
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
        .sheet(isPresented: $isAskingPro) { if let pro { SteelProPage(store: pro) } }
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
                    // One that no longer hurts is on its own page.
                    let sore = store.sore.filter { $0.severity != 0 }
                    if sore.isEmpty { said(String(localized: "Rien à suivre")) }
                    ForEach(sore.prefix(3)) { zone in
                        gauge(zone.bodyPart ?? zone.title, zone.severity.map { "\($0)/10" } ?? "") { SteelPainDots(severity: zone.severity ?? 0) }
                    }
                }
            }
        }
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

    // MARK: - Out of the ordinary

    /// What the server says to keep an eye on; the sore places already stand beside the figure.
    private var watches: [V1HealthWatch] { (store.overview?.watch ?? []).filter { $0.key != "zone" } }

    @ViewBuilder
    private var watched: some View {
        let watches = watches
        if !watches.isEmpty {
            SteelPart(title: String(localized: "À surveiller")) {
                ForEach(watches) { watch in
                    if let marker = V1HealthMarker.Key(rawValue: watch.key).flatMap(store.marker) {
                        Button { store.leaf = .marker(marker.key) } label: { standout(marker, watch.detail) }.buttonStyle(.sharpitPressable).padding(.top, SharpitSpacing.md)
                    } else {
                        SteelItem(name: watch.title, note: watch.detail) { EmptyView() }
                    }
                }
            }
        }
    }

    private func standout(_ marker: V1HealthMarker, _ detail: String) -> some View {
        let isWeight = marker.key == .weight, points = isWeight ? store.track(.weight, on: TrainingDayId.today()) : marker.series
        // What is usual is read from what came before: the value apart would pull it along.
        let usual = SteelUsual.range((isWeight ? points.dropLast() : points.dropLast(7)).map(\.value), floor: SteelMarkerWords.floor(marker.key))
        func says(_ value: Double) -> String { [SanteReadout.reading(value, of: marker.key).text, SteelMarkerWords.unit(marker.key)].compactMap(\.self).joined(separator: " ") }
        return SteelStandout(
            name: isWeight ? String(localized: "Ton poids") : SteelHealthWords.name(marker.key), value: SteelHealthWords.says(marker), word: SteelHealthWords.apart(marker, usual: usual) ?? "", meaning: detail,
            trace: isWeight
                ? SteelGrooved(points: points, over: 92, usual: usual, aim: marker.target.map { ($0, String(localized: "ta cible, \(says($0))")) })
                : SteelGrooved(days: SteelFactor(days: points, last: 30, floor: SteelMarkerWords.floor(marker.key))?.values ?? [], usual: usual),
            tall: isWeight && marker.target != nil ? 116 : 92, usual: usual.map { (says($0.lowerBound), says($0.upperBound)) }, span: isWeight ? String(localized: "3 mois") : String(localized: "1 mois")
        )
    }

    // MARK: - Today

    private func today(_ day: String) -> some View {
        let order: [SteelGauge.Kind] = [.recovery, .sleep, .effort, .fuel]
        let gauges = store.day.gauges(on: day).followed(features).sorted { (order.firstIndex(of: $0.kind) ?? 9) < (order.firstIndex(of: $1.kind) ?? 9) }
        return SteelPart(title: String(localized: "Aujourd’hui"), trailing: readsGarmin ? "Garmin" : nil) {
            SteelGauges {
                ForEach(gauges) { gauge in
                    let read = reading(gauge, day)
                    Button { store.leaf = leaf(of: gauge.kind) } label: {
                        SteelGauged(name: gauge.kind == .fuel ? String(localized: "Repas") : gauge.name, value: read.value, note: read.note, place: read.place, usual: read.usual, ink: gauge.ink, opens: true)
                    }
                    .buttonStyle(.sharpitPressable)
                }
            }
            .padding(.top, SharpitSpacing.md)
        }
    }

    private func reading(_ gauge: SteelGauge, _ dayId: String) -> (value: String, note: String?, place: Double?, usual: ClosedRange<Double>?) {
        let day = store.day.reads[dayId]
        switch gauge.kind {
        case .recovery:
            guard let score = day?.recovery?.readinessScore else { return (gauge.says, nil, nil, nil) }
            let week = (1...6).compactMap { SteelDayStore.day(dayId, moved: -$0) }.compactMap { store.day.recovery(on: $0)?.readinessScore }
            return (String(localized: "\(gauge.says) sur 100"), SteelHealthWords.morning(score, among: week), score / 100, 0.6...1)
        case .sleep:
            guard let sleep = day?.sleep, let minutes = sleep.durationMin else { return (gauge.says, nil, nil, nil) }
            let gap = sleep.targetDeltaMin ?? minutes - sleep.targetMin, note = gap <= -10 ? String(localized: "\(SteelBodyWords.minutes(-gap)) de moins que visé") : String(localized: "Ton objectif est tenu").lowercasedFirst
            // Five hours along, the night aimed at two thirds of the way.
            return (gauge.says, note, (gap + 180) / 300, 0.5...0.8)
        case .effort:
            guard let effort = day?.effort, let score = effort.strain.score else { return (gauge.says, nil, nil, nil) }
            let most = Double(EffortReadout.strainScale), zone = effort.targetBand.map { min($0.low, $0.high)...max($0.low, $0.high) }
            return (
                String(localized: "\(EffortReadout.strain(score)) sur \(EffortReadout.strainScale)"), zone.map { String(localized: "ta zone, \(SteelBodyWords.number($0.lowerBound.rounded())) à \(SteelBodyWords.number($0.upperBound.rounded()))") },
                score / most, zone.map { $0.lowerBound / most...$0.upperBound / most }
            )
        case .fuel:
            let food = store.day.food(on: dayId)
            guard let eaten = food?.calories, eaten > 0 else { return (gauge.says.capitalizedStart, String(localized: "rien d’écrit aujourd’hui"), nil, 0.72...0.88) }
            let goal = food?.goals?.calories.goal
            return ("\(gauge.says) kcal", gauge.goal, goal.map { eaten / ($0 * 1.25) }, goal == nil ? nil : 0.72...0.88)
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

    // MARK: - The month

    /// Each against the athlete's own days; what stands above in full is not said twice.
    @ViewBuilder
    private var month: some View {
        let apart = Set(watches.map(\.key)), markers = [V1HealthMarker.Key.weight, .restingHr, .hrv, .steps, .respiration].filter { !apart.contains($0.rawValue) }.compactMap(store.marker)
        if !markers.isEmpty {
            SteelPart(title: String(localized: "Ton mois"), trailing: String(localized: "la bande, c’est ton habitude")) {
                SteelGauges {
                    ForEach(markers) { marker in
                        Button { store.leaf = .marker(marker.key) } label: { monthly(marker) }.buttonStyle(.sharpitPressable)
                    }
                }
                .padding(.top, SharpitSpacing.md)
            }
        } else if case .failed(let message) = store.health.phase {
            VStack(alignment: .leading, spacing: 6) {
                SteelWordFlow {
                    SteelSentence(String(localized: "Le reste ne vient pas,"), size: 19)
                    GlassWord(String(localized: "réessayer ?"), size: 19) { Task { await store.load() } }
                }
                Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate)
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }

    private func monthly(_ marker: V1HealthMarker) -> some View {
        let days = SteelFactor(days: marker.series, last: 30, floor: SteelMarkerWords.floor(marker.key))?.values ?? []
        let usual = SteelUsual.range(days.compactMap(\.self), floor: SteelMarkerWords.floor(marker.key))
        let note = marker.key == .weight ? SteelMarkerWords.note(marker) : SteelHealthWords.moved(marker) ?? SteelMarkerWords.note(marker)
        return SteelMonthly(name: SteelHealthWords.name(marker.key), value: SteelHealthWords.says(marker), note: note, trace: SteelGrooved(days: days, usual: usual, ink: SteelMarkerWords.ink(marker.key), isSmall: true))
    }

    // MARK: - The age of the body

    @ViewBuilder
    private var age: some View {
        if let age = store.overview?.synthesis.biologicalAge {
            VStack(alignment: .leading, spacing: 0) {
                SteelWordFlow {
                    SteelSentence(String(localized: "Ton corps a"), size: 19)
                    GlassWord(String(localized: "\(Int(age.years.rounded())) ans."), size: 19) { store.leaf = .age }
                }
                if let said = SteelHealthWords.younger(age) { Text(said).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs) }
                if let civil = age.chronologicalYears { SteelAgeRule(years: age.years, civil: civil).padding(.top, SharpitSpacing.sm) }
            }
            .padding(.top, SharpitSpacing.xl)
        } else if store.overview?.synthesis.biologicalAgeRequiresPro == true {
            VStack(alignment: .leading, spacing: 0) {
                SteelWordFlow {
                    SteelSentence(String(localized: "Ton corps a"), size: 19)
                    GlassWord(String(localized: "quel âge ?"), size: 19) { isAskingPro = true }
                }
                Text("Avec SharpIt Pro").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xxs)
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }

    // MARK: - Against the norm

    /// Measured now and then: where they stand among other people, not among the athlete's own days.
    @ViewBuilder
    private var norms: some View {
        let apart = Set(watches.map(\.key)), markers = [V1HealthMarker.Key.vo2max, .bodyFatPct, .visceralFat].filter { !apart.contains($0.rawValue) }.compactMap(store.marker)
        if !markers.isEmpty {
            SteelPart(title: String(localized: "Face à la norme")) {
                SteelGauges {
                    ForEach(markers) { marker in
                        let scale = marker.norm?.scale
                        Button { store.leaf = .marker(marker.key) } label: {
                            SteelGauged(
                                name: SteelHealthWords.name(marker.key), value: SteelHealthWords.says(marker), note: SteelMarkerWords.note(marker),
                                place: scale?.place, usual: scale.map { $0.low...max($0.low, $0.high) }, ink: SteelMarkerWords.ink(marker.key), opens: true
                            )
                        }
                        .buttonStyle(.sharpitPressable)
                    }
                }
                .padding(.top, SharpitSpacing.md)
            }
        }
    }

    // MARK: - What the athlete keeps

    private var beside: some View {
        let tests = store.blood.tests
        return SteelPart(title: String(localized: "Ce que tu notes")) {
            if features.isOn(.journal) {
                SteelBodyLine(
                    name: String(localized: "Journal"), note: String(localized: "ta journée en quelques touches"), symbol: "book.closed.fill", ink: .gold,
                    value: store.journal.trainingDayId == TrainingDayId.today() && store.journal.entry.hasAnyAnswer ? String(localized: "Commencé") : String(localized: "À remplir")
                ) { store.leaf = .journal }
            }
            SteelBodyLine(
                name: String(localized: "Analyses de sang"), note: tests.count > 1 ? String(localized: "\(tests.count) analyses") : nil, symbol: "drop.fill", ink: .rose,
                value: tests.first.map { SteelSeasonWords.day($0.sampledAt) } ?? String(localized: "à importer")
            ) { store.leaf = tests.isEmpty ? .bloodImport : .blood }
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

/// What the athlete keeps, on one line: its sign, its name, where it stands.
private struct SteelBodyLine: View {
    let name: String
    var note: String?
    let symbol: String
    let ink: SteelInk
    let value: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SteelItem(name: name, note: note, mark: SteelEngraving(mark: .symbol(symbol), ink: ink, isLit: true), opens: true) { SteelItemValue(text: value).lineLimit(1) }
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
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
