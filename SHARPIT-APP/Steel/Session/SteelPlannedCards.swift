import SwiftUI

/// How long the session is, which answers to a touch, what it costs, and how much there is to lift.
struct SteelPlannedFigures: View {
    let edit: SteelSessionEdit
    let usualDay: Double?
    let lengths: [SteelChoice]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SteelDoneCard {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: SharpitSpacing.sm, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: SharpitSpacing.sm) {
                let length = SteelNamedFigure(figure: .init(String(localized: "Durée"), edit.minutes.map(SteelWords.duration) ?? "—"))
                if lengths.isEmpty {
                    length
                } else {
                    SteelMenu(choices: lengths) {
                        HStack(alignment: .lastTextBaseline, spacing: 6) {
                            length.fixedSize()
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                }
                ForEach(Self.figures(of: edit, usualDay: usualDay)) { SteelNamedFigure(figure: $0) }
            }
        }
    }

    /// All but the length: a load being changed is an estimate, and says so.
    static func figures(of edit: SteelSessionEdit, usualDay: Double?) -> [SteelDoneFigure] {
        var figures: [SteelDoneFigure] = []
        if let load = edit.load { figures.append(.load(load, String(localized: "Charge prévue"), usualDay: usualDay, isEstimate: edit.isChanged)) }
        let exercises = edit.draft.exercises.filter(\.isNamed)
        if !exercises.isEmpty {
            figures.append(.init(String(localized: "Exercices"), "\(exercises.count)"))
            figures.append(.init(String(localized: "Séries"), "\(exercises.reduce(0) { $0 + $1.sets })"))
        }
        return figures
    }
}

/// Why the coach wrote it, what it changed since, and the way to answer.
struct SteelWhyCard: View {
    let why: String?
    let change: String?
    let discuss: () -> Void

    var body: some View {
        SteelDoneCard {
            SteelCoachHead(title: why == nil ? String(localized: "Ton coach") : String(localized: "Pourquoi cette séance"))
            if let why { Text(why).font(SteelType.font(16)).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
            if let change { Text(change).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }
            SteelCardButton(name: String(localized: "En parler"), act: discuss)
        }
    }
}

/// Where a session is done, when that is worth asking: the answer is kept for the next ones.
struct SteelGroundChoice {
    let sport: V1ActivityType

    init?(sport: V1ActivityType) {
        guard sport == .run || sport == .bike else { return nil }
        self.sport = sport
    }

    var key: String { "sharpit.steel.ground.\(sport.rawValue)" }
    var inside: String { sport == .run ? String(localized: "Sur tapis") : String(localized: "Sur home trainer") }
}

/// The sky over the session and what it asks; a run or a ride done inside has none.
struct SteelGroundCard: View {
    private let choice: SteelGroundChoice?
    private let weather: V1SessionWeather?
    private let advisories: [V1SessionAdvisory]
    private let hour: Double?
    @AppStorage private var place: String

    /// Nil where the forecast has nothing to say.
    init?(sport: V1ActivityType, conditions: V1SessionConditions, hour: Double?) {
        let weather = conditions.weather.flatMap { $0.isEmpty ? nil : $0 }
        guard weather != nil || !conditions.advisories.isEmpty else { return nil }
        choice = weather == nil ? nil : SteelGroundChoice(sport: sport)
        self.weather = weather
        advisories = conditions.advisories
        self.hour = hour
        _place = AppStorage(wrappedValue: "", choice?.key ?? "sharpit.steel.ground")
    }

    private var isInside: Bool { choice != nil && place == "inside" }

    var body: some View {
        SteelDoneCard(title: choice == nil ? String(localized: "Météo prévue") : String(localized: "Où et par quel temps")) {
            if let choice {
                Picker("Où", selection: Binding(get: { isInside }, set: { inside in withAnimation(SharpitMotion.gated(.snappy)) { place = inside ? "inside" : "outside" } })) {
                    Text("Dehors").tag(false)
                    Text(choice.inside).tag(true)
                }
                .pickerStyle(.segmented)
            }
            if !isInside {
                if let weather { sky(weather) }
                ForEach(advisories, id: \.self) { advisory in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(advisory.headline).font(SteelType.font(16, weight: .medium))
                        Text(advisory.rationale).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func sky(_ weather: V1SessionWeather) -> some View {
        let chance = weather.maxPrecipitationProbabilityPct.flatMap { Int(exactly: $0.rounded()) }, isWet = (chance ?? 0) >= 50
        return SteelBeside {
            Image(systemName: isWet ? "cloud.rain.fill" : "cloud.sun.fill").symbolRenderingMode(.multicolor).font(.system(size: 24)).accessibilityHidden(true)
            if let temperature = SessionWeatherReadout.temperature(weather) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(temperature).font(SteelType.font(26, weight: .semibold, relativeTo: .title3)).tracking(-0.4)
                    if let hour { Text("à \(SteelWords.clock(hour))").font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
                }
            }
            Spacer(minLength: 0)
            if let chance { fact(isWet ? String(localized: "Pluie") : String(localized: "Sec"), String(localized: "pluie \(chance) %")) }
            if let wind = weather.maxWindMps, let speed = Int(exactly: (wind * 3.6).rounded()) { fact("\(speed) km/h", String(localized: "vent")) }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private func fact(_ value: String, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(SteelType.row)
            Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
    }
}

/// The last session of the same name: what it was done at, and its line.
struct SteelLastTime: View {
    let item: V1ActivityListItem
    let recordings: SteelRecordings

    var body: some View {
        SteelDoneCard(title: String(localized: "La dernière fois")) {
            HStack(spacing: SharpitSpacing.sm) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        let figure = SteelDoneFigure("", SteelMeasureWords.pace(of: item), unit: unit)
                        Text(figure.value).font(SteelType.font(26, weight: .semibold, relativeTo: .title3)).tracking(-0.4).monospacedDigit()
                        if let unit = figure.unit { Text(unit).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                    }
                    Text(note).font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let measure = recordings[item.id]?.measures.first(where: { $0.kind == .heart }) { SteelRanLine(measure: measure).frame(width: 116, height: 32) }
                SteelPoint()
            }
        }
        .accessibilityElement(children: .combine)
        .task { await recordings.read(item.id) }
    }

    /// Only a pace is said without its unit.
    private var unit: String? {
        guard (item.distanceM ?? 0) > 0 else { return nil }
        return switch item.type {
        case .run, .hike: "/km"
        case .swim: "/100 m"
        default: nil
        }
    }

    private var note: String {
        [
            item.date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale)),
            item.rpe.map { SteelEffortWord(rpe: $0).name.lowercasedFirst },
        ].compactMap(\.self).joined(separator: ", ")
    }
}

extension SteelDoneFigure {
    /// A load against a usual day's, « 1,4 × d’habitude ».
    static func load(_ load: Double, _ name: String, ratio: Double?, isEstimate: Bool = false) -> SteelDoneFigure {
        let times = ratio.map { $0.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale)) }
        return .init(name, (isEstimate ? "≈" : "") + "\(Int(load.rounded()))", unit: times.map { String(localized: "\($0) × d’habitude") })
    }

    static func load(_ load: Double, _ name: String, usualDay: Double?, isEstimate: Bool = false) -> SteelDoneFigure {
        .load(load, name, ratio: usualDay.flatMap { $0 > 0 ? load / $0 : nil }, isEstimate: isEstimate)
    }
}

/// Whether a session is on the watch, and the way to send it; nothing without a watch that takes it.
struct SteelWatchRow: View {
    let desk: SteelSessionDesk
    let item: V1PlannedSessionItem
    let name: String
    let mark: SteelEngraving

    @State private var notice: String?
    @State private var isShowingPro = false
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        if let state = desk.watchState(of: item) {
            Group {
                if state == .sent {
                    SteelMenu(choices: [
                        SteelChoice(title: String(localized: "Renvoyer sur ma montre"), effect: String(localized: "La version déjà sur ta montre est remplacée."), symbol: "arrow.clockwise", action: send),
                    ]) {
                        SteelItem(name: name, note: notice ?? String(localized: "Envoyée"), mark: mark) {
                            Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                        }
                    }
                } else {
                    SteelItem(name: name, note: notice ?? (state == .moved ? String(localized: "Séance changée depuis l’envoi") : String(localized: "Pas encore envoyée")), mark: mark) {
                        GlassWord(state == .moved ? String(localized: "Mettre à jour") : String(localized: "Envoyer"), size: 16, action: send)
                    }
                }
            }
            .disabled(desk.sending != nil)
            .opacity(desk.sending == nil ? 1 : 0.5)
            .sheet(isPresented: $isShowingPro) { if let pro { SteelProPage(store: pro) } }
        }
    }

    private func send() {
        if let pro, !pro.isPro { return isShowingPro = true }
        let isAgain = desk.watchState(of: item) == .sent
        Task {
            let (message, needsPro) = await desk.send(item)
            // Sent again, the row would otherwise not change at all.
            withAnimation(.smooth) { notice = message ?? (isAgain && !needsPro ? String(localized: "Séance envoyée sur ta montre") : nil) }
            isShowingPro = needsPro
        }
    }
}
