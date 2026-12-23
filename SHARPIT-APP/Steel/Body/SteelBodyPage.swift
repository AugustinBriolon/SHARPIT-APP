import SwiftUI

/// The body: what weighs on it this morning, its four measures through time, the muscles and the sore
/// places on one figure, then what moves over months. Everything opens from what names it.
struct SteelBodyPage: View {
    @Bindable var store: SteelBodyStore
    let open: SteelOpener

    /// « Toi » and its thresholds, opened over this page.
    let me: SteelMeStore

    /// The two rows that lead to « Toi », each its own door.
    private enum Door: Hashable, Identifiable {
        case thresholds, me
        var id: Self { self }
    }

    @State private var door: Door?
    @State private var picked = SteelGauge.Kind.recovery
    @State private var isLong = true
    @State private var isAskingPro = false
    @Namespace private var doors
    @Environment(\.dismiss) private var dismiss
    @Environment(\.features) private var features
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        SteelLeaf(small: TrainingDayId.displayName(store.day.today.dayId), back: String(localized: "Jour"), openCoach: { open(.coach) }) {
            sentence.padding(.top, 8)
            measures.padding(.top, 26)
            factor.padding(.top, 24)
            figure.padding(.top, 34)
            slow.padding(.top, 34)
            doorsOut.padding(.top, 24)
        }
        .fullScreenCover(item: $store.leaf) { leaf in
            SteelBodyLeafPage(store: store, leaf: leaf, back: String(localized: "Corps"), open: open).navigationTransition(.zoom(sourceID: leaf, in: doors))
        }
        .sheet(isPresented: $isAskingPro) { if let pro { SteelProPage(store: pro) } }
        .task { await store.load() }
        .onChange(of: store.leaf) { _, leaf in if let leaf { store.settle(leaf) } }
    }

    // MARK: - This morning

    private var sentence: some View {
        let said = SteelBodySentence(store.day.recovery)
        return SteelWordFlow {
            SteelSentence(said.lead)
            GlassWord(said.word, size: 30) { store.leaf = .recovery }.matchedTransitionSource(id: SteelBodyLeaf.recovery, in: doors)
        }
    }

    private var measures: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: typeSize.isAccessibilitySize ? 2 : 4)
        return LazyVGrid(columns: columns, spacing: 18) {
            ForEach(store.day.gauges.followed(features)) { gauge in
                Button { withAnimation(.smooth(duration: 0.3)) { picked = gauge.kind } } label: {
                    VStack(spacing: 2) {
                        SteelDial(gauge: gauge)
                        Text(gauge.name).font(SteelType.font(12, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .opacity(gauge.kind == picked ? 1 : 0.5)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(gauge.name)
                .accessibilityValue(gauge.says)
                .accessibilityAddTraits(gauge.kind == picked ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    @ViewBuilder
    private var factor: some View {
        if let gauge = store.day.gauges.first(where: { $0.kind == picked }) {
            let through = store.factor(picked, isLong: isLong)
            VStack(alignment: .leading, spacing: 0) {
                Button { open(picked) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(gauge.name).font(SteelType.font(22, relativeTo: .title3)).tracking(-0.7)
                            Spacer(minLength: 8)
                            Text(gauge.says).font(SteelType.font(22, weight: .medium, relativeTo: .title3)).tracking(-0.7)
                        }
                        if let why { Text(why).font(SteelType.note).opacity(0.78).multilineTextAlignment(.leading) }
                        if let through { SteelLane(factor: through, ink: gauge.ink).padding(.top, 8) }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .modifier(SteelDoor(id: AnyHashable(leaf(of: picked)), doors: doors))
                if through != nil { span.padding(.top, 6) }
            }
        }
    }

    /// Only the heart has a year behind it: the others say what they show.
    @ViewBuilder
    private var span: some View {
        switch picked {
        case .recovery:
            SteelAsk(lead: String(localized: "Sur"), word: isLong ? String(localized: "6 mois") : String(localized: "6 semaines"), choices: [true, false].map { long in
                SteelChoice(title: long ? String(localized: "6 mois") : String(localized: "6 semaines"), isChosen: long == isLong) { withAnimation(.smooth) { isLong = long } }
            }, size: 17)
        case .sleep: Text("Tes 30 dernières nuits").font(SteelType.note).opacity(0.78)
        case .effort: Text("Ta charge, semaine par semaine").font(SteelType.note).opacity(0.78)
        case .fuel: Text("Tes deux dernières semaines").font(SteelType.note).opacity(0.78)
        }
    }

    private var why: String? {
        let day = store.day
        switch picked {
        case .sleep:
            return day.sleep?.stages.awakeMin.flatMap { $0 >= 20 ? String(localized: "\(SteelBodyWords.minutes($0)) éveillé cette nuit.") : nil }
        case .recovery:
            guard let today = day.recovery?.today, let low = today.hrvBaselineLow, let high = today.hrvBaselineHigh else { return nil }
            return String(localized: "\(Int(low.rounded())) à \(Int(high.rounded())) d’habitude.")
        case .fuel: return day.gauges.first { $0.kind == .fuel }?.place == nil ? String(localized: "Rien de noté aujourd’hui.") : nil
        case .effort:
            guard let band = day.effort?.targetBand else { return nil }
            return String(localized: "Ta zone du jour : \(SteelBodyWords.number(band.low)) à \(SteelBodyWords.number(band.high)).")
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

    private func open(_ kind: SteelGauge.Kind) {
        store.leaf = leaf(of: kind)
    }

    // MARK: - On the figure

    private var figure: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 24)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            Button { store.leaf = .muscles } label: {
                SteelBodyFigure(heat: .levels(SteelMuscles.heat(of: store.tired))).frame(width: 164, height: 300).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tes muscles")
            VStack(alignment: .leading, spacing: 22) {
                door(.muscles, String(localized: "Muscles"), muscles.0, muscles.1)
                door(.zones, String(localized: "Zones sensibles"), zones.0, zones.1)
                if features.isOn(.journal) { door(.journal, String(localized: "Journal"), store.day.today.isToday && store.journal.entry.hasAnyAnswer ? String(localized: "Commencé") : String(localized: "À remplir"), String(localized: "Ta journée")) }
            }
        }
        .padding(.leading, typeSize.isAccessibilitySize ? 0 : -18)
    }

    private var muscles: (String, String) {
        guard store.hasMuscles else { return (String(localized: "Pas encore lus"), String(localized: "Après ta prochaine séance")) }
        guard let first = store.tired.first else { return (String(localized: "Tous frais"), String(localized: "Tu peux charger")) }
        let others = store.tired.count - 1
        return (String(localized: "\(MuscleFreshnessReadout.name(first)) à ménager"), others == 0 ? String(localized: "Le reste est frais") : String(localized: "et \(others) autres"))
    }

    private var zones: (String, String) {
        let sore = store.sore
        guard let first = sore.first else { return (String(localized: "Rien à suivre"), String(localized: "Dis-le si ça change")) }
        let name = first.severity.map { String(localized: "\(first.title), \($0) sur 10") } ?? first.title
        return (name, sore.count == 1 ? first.strategyLabel : String(localized: "\(sore.count - 1) autres suivies"))
    }

    private func door(_ leaf: SteelBodyLeaf, _ name: String, _ says: String, _ more: String) -> some View {
        Button { store.leaf = leaf } label: { note(name, says, more) }.buttonStyle(.plain).matchedTransitionSource(id: leaf, in: doors)
    }

    private func note(_ name: String, _ says: String, _ more: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(SteelType.caption).opacity(0.78)
            Text(says).font(SteelType.font(19, weight: .medium)).tracking(-0.5)
            Text(more).font(SteelType.caption).opacity(0.78)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Over months

    private static let slowKeys: [V1HealthMarker.Key] = [.weight, .restingHr, .vo2max, .bodyFatPct, .steps, .respiration, .visceralFat]

    @ViewBuilder
    private var slow: some View {
        let markers = Self.slowKeys.compactMap(store.marker)
        if !markers.isEmpty || store.overview?.synthesis.biologicalAge != nil {
            VStack(alignment: .leading, spacing: 18) {
                SteelHead(title: String(localized: "Dans le temps long"))
                SteelPairs {
                    ForEach(markers) { marker in
                        Button { store.leaf = .marker(marker.key) } label: { SteelMarkerRule(marker: marker) }
                            .buttonStyle(.plain).matchedTransitionSource(id: SteelBodyLeaf.marker(marker.key), in: doors)
                    }
                    age
                }
            }
        } else if case .failed(let message) = store.health.phase {
            VStack(alignment: .leading, spacing: 6) {
                SteelWordFlow {
                    SteelSentence(String(localized: "Le reste ne vient pas,"), size: 22)
                    GlassWord(String(localized: "réessayer ?"), size: 22) { Task { await store.load() } }
                }
                Text(message).font(SteelType.note).opacity(0.8)
            }
        }
    }

    @ViewBuilder
    private var age: some View {
        if let age = store.overview?.synthesis.biologicalAge {
            Button { store.leaf = .age } label: {
                let gap = SteelAgePage.gap(age)
                VStack(alignment: .leading, spacing: 0) {
                    SteelFigure(name: String(localized: "Âge du corps"), value: String(localized: "\(Int(age.years.rounded())) ans"))
                    if let civil = age.chronologicalYears {
                        SteelMarks(
                            ink: SteelInk.moss.color, place: SteelAgePage.share(age.years, civil: civil),
                            usual: min(0.5, SteelAgePage.share(age.years, civil: civil))...max(0.5, SteelAgePage.share(age.years, civil: civil)), count: 30
                        )
                        .frame(height: 20).padding(.top, 6)
                    }
                    if let gap { Text(gap).font(SteelType.caption).opacity(0.78).padding(.top, 8) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .matchedTransitionSource(id: SteelBodyLeaf.age, in: doors)
        } else if store.overview?.synthesis.biologicalAgeRequiresPro == true {
            Button { isAskingPro = true } label: {
                VStack(alignment: .leading, spacing: 8) {
                    SteelFigure(name: String(localized: "Âge du corps"), value: "Pro")
                    Text("Avec SharpIt Pro").font(SteelType.caption).opacity(0.78)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Doors

    private var doorsOut: some View {
        VStack(alignment: .leading, spacing: 0) {
            let tests = store.blood.tests
            row(String(localized: "Analyses de sang"), tests.first.map { SteelSeasonWords.day($0.sampledAt) } ?? String(localized: "à importer"), "drop.fill") {
                store.leaf = tests.isEmpty ? .bloodImport : .blood
            }
            .matchedTransitionSource(id: tests.isEmpty ? SteelBodyLeaf.bloodImport : .blood, in: doors)
            row(String(localized: "Tes seuils"), store.profile?.runThresholdPaceSecPerKm.map { String(localized: "\(ProfileFieldFormat.pace($0)) au km") } ?? "", "gauge.with.needle") { door = .thresholds }.matchedTransitionSource(id: Door.thresholds, in: doors)
            row(String(localized: "Toi et les réglages"), "", "person.fill") { door = .me }.matchedTransitionSource(id: Door.me, in: doors)
            if store.overview.map({ $0.synthesis.normed > 0 }) == true {
                SteelSoftButton(String(localized: "Partager ton bilan"), symbol: "square.and.arrow.up") { store.leaf = .share }
                    .matchedTransitionSource(id: SteelBodyLeaf.share, in: doors)
                    .padding(.top, 14)
            }
        }
        .fullScreenCover(item: $door) { door in
            let back = String(localized: "Corps")
            // What « Toi » leads to elsewhere waits for both pages to leave.
            let away: SteelOpener = { opening in
                self.door = nil
                open(opening)
            }
            Group {
                switch door {
                case .thresholds: SteelMeLeafPage(store: me, route: .thresholds, back: back, open: away)
                case .me: SteelMePage(store: me, back: back, open: away)
                }
            }
            .navigationTransition(.zoom(sourceID: door, in: doors))
        }
    }

    private func row(_ name: String, _ value: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { SteelItem(name, value, mark: SteelEngraving(mark: .symbol(symbol))) }.buttonStyle(.plain)
    }
}

/// A page of the body, wherever it was asked from.
struct SteelBodyLeafPage: View {
    let store: SteelBodyStore
    let leaf: SteelBodyLeaf
    let back: String
    let open: SteelOpener

    var body: some View {
        switch leaf {
        case .fuel: SteelFoodPage(store: store.food, journal: store.journal, back: back, open: open)
        case .journal: SteelJournalPage(store: store.journal, effects: store.effects, back: back, open: open)
        case .sleep: SteelSleepPage(store: store, back: back, open: open)
        case .recovery: SteelRecoveryPage(store: store, back: back, open: open)
        case .effort: SteelStrainPage(store: store, back: back, open: open)
        case .muscles: SteelMusclesPage(store: store, back: back)
        case .zones: SteelZonesPage(store: store, back: back)
        case .zone(let id): SteelZonePage(store: store, id: id, back: back)
        case .hurt: SteelHurtPage(store: store, zone: nil, back: back)
        case .marker(let key): SteelMarkerPage(store: store, key: key, back: back)
        case .age: SteelAgePage(store: store, back: back)
        case .blood: SteelBloodPage(store: store, back: back)
        case .bloodImport: SteelBloodImportPage(store: store, back: back)
        case .share: SteelSharePage(store: store, back: back)
        }
    }
}

/// A marker over months, against where the athlete usually stands.
struct SteelMarkerRule: View {
    let marker: V1HealthMarker

    var body: some View {
        let value = SanteReadout.value(marker), name = SteelMarkerWords.name(marker.key)
        let says = [marker.key == .steps ? Int(marker.value.rounded()).formatted(.number.locale(AppLanguage.locale)) : value.text, SteelMarkerWords.unit(marker.key)].compactMap(\.self).joined(separator: " ")
        Group {
            if let usual = SteelUsual.range(marker.series.map(\.value), floor: SteelMarkerWords.floor(marker.key)) {
                SteelWideRule(name: name, value: says, note: SteelMarkerWords.note(marker), place: SteelGauge.place(marker.value, in: usual), usual: SteelGauge.band, ink: SteelMarkerWords.ink(marker.key))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    SteelFigure(name: name, value: says)
                    Text(SteelMarkerWords.note(marker)).font(SteelType.caption).opacity(0.78)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
    }
}

enum SteelMarkerWords {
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
        case .hrv, .vo2max, .respiration: .azure
        case .sleep: .indigo
        case .weight, .musclePct: .plum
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
