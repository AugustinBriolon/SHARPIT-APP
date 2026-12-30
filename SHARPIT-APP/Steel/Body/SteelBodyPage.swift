import SwiftUI

/// The body as it stands now, never another day: one sentence, the figure with what to spare on it, then one line a measure, today's
/// first and the slow ones after. Every line reads the same way and opens its own page.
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
    @Environment(\.features) private var features
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        let day = TrainingDayId.today()
        SteelLeaf(small: String(localized: "Santé"), width: .wide) {
            sentence(day).padding(.top, SharpitSpacing.xs)
            SteelSides(lift: 20) {
                figure.padding(.top, SharpitSpacing.md)
                watched
            } trailing: {
                today(day).padding(.top, SharpitSpacing.xl)
                slow
                beside.padding(.top, SharpitSpacing.xl)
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
            async let rest: Void = store.loadIfStale()
            _ = await (now, rest)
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
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 24)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            SteelHuman(muscles: store.muscles.reading?.muscles ?? [], shape: SteelHumanShape(store.sex, chosen: shape), turntable: turntable) { _ in store.leaf = .muscles }
                .frame(width: isLarge ? 230 : 168, height: isLarge ? 480 : 350)
                .background(alignment: .bottom) { SteelFloor() }
                .accessibilityAddTraits(.isButton)
            VStack(spacing: 10) {
                panel(String(localized: "Muscles"), "figure.strengthtraining.functional", .moss) { store.leaf = .muscles } content: {
                    let loaded = store.loaded
                    if loaded.isEmpty { said(store.hasMuscles ? String(localized: "Tous frais") : String(localized: "Après ta prochaine séance")) }
                    ForEach(loaded.prefix(3)) { entry in
                        gauge(MuscleFreshnessReadout.name(entry), "\(entry.freshnessPct) %") { SteelFreshBar(percent: entry.freshnessPct) }
                    }
                }
                panel(String(localized: "Zones sensibles"), "bandage.fill", .rose) { store.leaf = .zones } content: {
                    let sore = store.sore
                    if sore.isEmpty { said(String(localized: "Rien à suivre")) }
                    ForEach(sore.prefix(2)) { zone in
                        gauge(zone.title, zone.severity.map { "\($0)/10" } ?? "") { SteelPainDots(severity: zone.severity ?? 0) }
                    }
                }
            }
        }
    }

    /// One tile beside the body: its sign, its name, and what it holds; whole, it opens its page.
    private func panel(_ title: String, _ symbol: String, _ ink: SteelInk, action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 7) {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(ink.color).frame(width: 18)
                    Text(title).font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(SharpitColor.slate)
                }
                content()
            }
            .multilineTextAlignment(.leading)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SharpitColor.tile, in: .rect(cornerRadius: SharpitRadius.panel, style: .continuous))
            .contentShape(.rect(cornerRadius: SharpitRadius.panel))
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
    }

    private func said(_ words: String) -> some View { Text(words).font(SteelType.font(16, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate) }

    private func gauge(_ name: String, _ value: String, @ViewBuilder bar: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(name).font(SteelType.font(14, weight: .medium, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                Text(value).font(SteelType.font(14, relativeTo: .footnote)).monospacedDigit().foregroundStyle(SharpitColor.slate).fixedSize()
            }
            bar()
        }
    }

    /// What the server says to keep an eye on; the sore places already stand beside the figure.
    @ViewBuilder
    private var watched: some View {
        let watch = (store.overview?.watch ?? []).filter { $0.key != "zone" }
        if let first = watch.first {
            SteelWhy(lead: String(localized: "À surveiller :"), word: first.title.lowercasedFirst + ".", reasons: watch.map { ($0.title, $0.detail) }, size: 19).padding(.top, SharpitSpacing.lg)
        }
    }

    // MARK: - Today

    private func today(_ day: String) -> some View {
        let order: [SteelGauge.Kind] = [.recovery, .sleep, .effort, .fuel]
        let gauges = store.day.gauges(on: day).followed(features).sorted { (order.firstIndex(of: $0.kind) ?? 9) < (order.firstIndex(of: $1.kind) ?? 9) }
        return VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Aujourd’hui"), trailing: String(localized: "tes deux semaines"))
            SteelCredit().padding(.bottom, 2)
            ForEach(gauges) { gauge in
                SteelBodyLine(
                    name: gauge.name, note: why(gauge.kind, day), symbol: Self.symbol(gauge.kind), ink: gauge.ink,
                    values: Array(past(gauge.kind, day).suffix(14)), value: gauge.says
                ) { store.leaf = leaf(of: gauge.kind) }
            }
        }
    }

    /// Day by day: the effort's own curve is kept by the week.
    private func past(_ kind: SteelGauge.Kind, _ day: String) -> [Double?] {
        kind == .effort ? (store.day.reads[day]?.effort?.strainPerformance?.history ?? []).map(\.strain) : store.factor(kind, isLong: false, until: day)?.values ?? []
    }

    private static func symbol(_ kind: SteelGauge.Kind) -> String {
        switch kind {
        case .recovery: "bolt.fill"
        case .sleep: "moon.fill"
        case .effort: "figure.run"
        case .fuel: "flame.fill"
        }
    }

    private func why(_ kind: SteelGauge.Kind, _ dayId: String) -> String? {
        let day = store.day.reads[dayId]
        switch kind {
        case .sleep:
            return day?.sleep.map { String(localized: "\(SteelBodyWords.minutes($0.targetMin)) visées") }
        case .recovery:
            // The curve beside it is the heart's: named here.
            return day?.recovery?.today.hrv.map { String(localized: "Variabilité du cœur \(Int($0.rounded())) ms") }
        case .fuel: return nil
        case .effort:
            guard let band = day?.effort?.targetBand else { return nil }
            return String(localized: "\(SteelBodyWords.number(band.low)) à \(SteelBodyWords.number(band.high)) conseillé")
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

    // MARK: - Over months

    private static let slowKeys: [V1HealthMarker.Key] = [.weight, .restingHr, .vo2max, .bodyFatPct, .steps, .respiration, .visceralFat]

    @ViewBuilder
    private var slow: some View {
        let markers = Self.slowKeys.compactMap(store.marker)
        if !markers.isEmpty || store.overview?.synthesis.biologicalAge != nil {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Dans le temps long"), trailing: String(localized: "ton mois")).padding(.bottom, 2)
                age
                ForEach(markers) { marker in
                    SteelBodyLine(
                        name: SteelMarkerWords.name(marker.key), note: SteelMarkerWords.note(marker), symbol: Self.symbol(marker.key), ink: SteelMarkerWords.ink(marker.key),
                        values: marker.series.map(\.value), value: SteelMarkerWords.says(marker)
                    ) { store.leaf = .marker(marker.key) }
                }
            }
            .padding(.top, SharpitSpacing.xl)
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

    private static func symbol(_ key: V1HealthMarker.Key) -> String {
        switch key {
        case .weight: "scalemass.fill"
        case .restingHr, .hrv: "heart.fill"
        case .vo2max: "lungs.fill"
        case .steps: "shoeprints.fill"
        case .respiration: "wind"
        case .sleep: "moon.fill"
        case .bodyFatPct, .visceralFat, .musclePct: "percent"
        }
    }

    @ViewBuilder
    private var age: some View {
        if let age = store.overview?.synthesis.biologicalAge {
            SteelBodyLine(name: String(localized: "Âge du corps"), note: SteelAgePage.gap(age), symbol: "figure.stand", ink: .moss, value: String(localized: "\(Int(age.years.rounded())) ans")) { store.leaf = .age }
        } else if store.overview?.synthesis.biologicalAgeRequiresPro == true {
            SteelBodyLine(name: String(localized: "Âge du corps"), note: String(localized: "Avec SharpIt Pro"), symbol: "figure.stand", ink: .moss, value: "Pro") { isAskingPro = true }
        }
    }

    // MARK: - What the athlete keeps

    private var beside: some View {
        let tests = store.blood.tests
        return VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Ce que tu notes")).padding(.bottom, 2)
            if features.isOn(.journal) {
                SteelBodyLine(name: String(localized: "Journal"), symbol: "book.closed.fill", ink: .gold, value: store.journal.trainingDayId == TrainingDayId.today() && store.journal.entry.hasAnyAnswer ? String(localized: "Commencé") : String(localized: "À remplir")) { store.leaf = .journal }
            }
            SteelBodyLine(name: String(localized: "Analyses de sang"), symbol: "drop.fill", ink: .rose, value: tests.first.map { SteelSeasonWords.day($0.sampledAt) } ?? String(localized: "à importer")) {
                store.leaf = tests.isEmpty ? .bloodImport : .blood
            }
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

/// One measure on one line: its sign, its name and what it is read against, where it went, where it is.
struct SteelBodyLine: View {
    let name: String
    var note: String?
    let symbol: String
    let ink: SteelInk
    var values: [Double?] = []
    let value: String
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            SteelItem(name: name, note: note, mark: SteelEngraving(mark: .symbol(symbol), ink: ink, isLit: true)) {
                HStack(spacing: 14) {
                    if !typeSize.isAccessibilitySize, values.compactMap(\.self).count > 2 { SteelSpark(values: values, ink: ink).frame(width: 60, height: 26) }
                    SteelItemValue(text: value).lineLimit(1).frame(minWidth: 62, alignment: .trailing)
                }
            }
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
    }
}

/// Where a measure went, small enough for a line: no scale, no date, its last value a bead.
private struct SteelSpark: View {
    let values: [Double?]
    let ink: SteelInk

    var body: some View {
        Canvas { context, size in
            let known = values.compactMap(\.self)
            guard values.count > 1, let low = known.min(), let high = known.max() else { return }
            let room = max(high - low, .ulpOfOne)
            func point(_ index: Int, _ value: Double) -> CGPoint {
                CGPoint(x: 4 + (size.width - 9) * CGFloat(index) / CGFloat(values.count - 1), y: high == low ? size.height / 2 : 4 + (size.height - 8) * CGFloat(1 - (value - low) / room))
            }
            let points = values.enumerated().compactMap { index, value in value.map { point(index, $0) } }
            context.stroke(SteelBend.path(points), with: .color(ink.color.opacity(0.75)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            if let last = points.last { context.fill(Path(ellipseIn: CGRect(x: last.x - 3.5, y: last.y - 3.5, width: 7, height: 7)), with: .color(ink.color)) }
        }
        .steelTraced(duration: 0.6)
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
