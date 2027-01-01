import SwiftUI

/// How recovered the body is this morning: the mark in its light, what holds it back in full, what carries it in small,
/// what the night gave back, then the time behind (mock-up chosen by the athlete, 2027-01-01, `docs/adr/0118`).
struct SteelRecoveryPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// The morning turned to; nil stays on Jour's day.
    @State var turned: String?
    /// What the graph draws.
    @State private var track = SteelBodyStore.Track.readiness
    /// How far back the graph looks, kept from a day to the next.
    @State private var reach = SteelSpan.week
    @State private var opened: Opened?
    @Environment(\.steelReadsGarmin) private var readsGarmin
    /// Garmin is named beside what its watch measured.
    private var credit: String? { readsGarmin ? "Garmin" : nil }
    private var shown: String { turned ?? store.day.today.dayId }

    var body: some View {
        SteelDayLeaf(
            day: shown, marker: store.day.marker(.recovery), width: .wide,
            openCoach: { open(.discuss(CoachDiscussContext(target: .morningBrief(trainingDayId: shown), label: String(localized: "Ta récupération"), symbol: "heart"))) },
            refresh: { await store.refreshBodyDay(shown) }, sky: .moss, select: { turned = $0 }
        ) { page($0) }
        .task { if store.heart.isEmpty { await store.load() } }
        .task(id: shown) { await store.openBodyDay(shown) }
        .steelPush(item: $opened) { opened in
            switch opened {
            case .marker(let key): SteelMarkerPage(store: store, key: key)
            case .night(let day): SteelSleepPage(store: store, open: open, turned: day)
            }
        }
    }

    /// The page of a measure touched.
    private enum Opened: Hashable {
        case marker(V1HealthMarker.Key)
        case night(String)
    }

    @ViewBuilder
    private func page(_ day: String) -> some View {
        let recovery = store.day.recovery(on: day)
        SteelSides(lift: 22) {
            if let recovery, let score = recovery.readinessScore {
                head(recovery, score: score)
                let month = store.day.bodily.days[day]
                if let month, !month.measures.isEmpty { against(month, recovery) } else { parts(recovery, day) }
            } else if recovery == nil {
                SteelDayPending(isAsked: store.day.reads[day]?.isAsked == true, what: String(localized: "Je lis ta récupération")) { Task { await store.day.read(day) } }
            } else {
                SteelSentence(recovery?.isCalibrating == true ? String(localized: "J’apprends ton rythme, encore quelques nuits.") : String(localized: "Pas encore de lecture ce matin."), size: 26).padding(.top, SharpitSpacing.xs)
            }
        } trailing: {
            let night = store.day.night(day)
            SteelRecharge(battery: store.day.battery(on: day), bed: night?.bedtimeMin, wake: night?.wakeMin)
            if day == TrainingDayId.today(), store.day.hasFeeling == false { feeling.padding(.top, SharpitSpacing.xl) }
            if recovery?.readinessScore != nil { past(day) }
        }
    }

    // MARK: - The mark

    private func head(_ recovery: V1RecoveryResponse, score: Double) -> some View {
        let said = SteelRecoveryWords.said(score)
        return VStack(spacing: 0) {
            SteelLitRing(score: Int(score.rounded()), ink: .moss, name: String(localized: "Récupération"))
            HStack(spacing: 8) {
                SteelSentence(said.lead, size: 19)
                if recovery.keyEvidence.isEmpty { SteelSentence(said.word, size: 19).frame(minHeight: 44) } else { SteelWhy(lead: "", word: said.word, reasons: recovery.keyEvidence.prefix(4).map { ($0, "") }, size: 19).fixedSize() }
            }
            .padding(.top, SharpitSpacing.sm)
            if let after = Self.ahead(recovery.estimatedRecoveryDays) { quiet(after) }
            ForEach(recovery.alerts) { quiet($0.label) }
            if recovery.dissonanceDetected { quiet(String(localized: "Tes mesures et ton ressenti ne disent pas la même chose.")) }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, SharpitSpacing.xs)
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
    }

    // MARK: - Against what is usual

    /// What holds the recovery back stands in full, what carries it on its rule.
    @ViewBuilder
    private func against(_ month: V1BodyDay, _ recovery: V1RecoveryResponse) -> some View {
        // The stress of a day still running says nothing of this morning.
        let read = month.measures.filter { $0.last != nil && $0.key != .steps && ($0.key != .stress || month.trainingDayId < TrainingDayId.today()) && $0.key != .unknown }
        let holding = read.filter(SteelRecoveryWords.holdsBack), carrying = read.filter { !SteelRecoveryWords.holdsBack($0) }
        if !holding.isEmpty {
            SteelPart(title: String(localized: "Ce qui te freine"), trailing: credit) {
                ForEach(holding) { measure in
                    touchable(measure, month.trainingDayId) { SteelSleepStandout(measure: measure, opens: opening(measure, month.trainingDayId) != nil) }.padding(.top, SharpitSpacing.md)
                }
            }
        }
        if !carrying.isEmpty || month.effort != nil {
            SteelPart(title: holding.isEmpty ? String(localized: "Tout te porte") : String(localized: "Ce qui te porte"), trailing: holding.isEmpty ? credit : nil) {
                SteelGauges {
                    ForEach(carrying) { measure in
                        touchable(measure, month.trainingDayId) {
                            SteelSleepGauge(measure: measure, note: note(measure, month.trainingDayId), ink: measure.key == .sleep ? .sky : .moss, opens: opening(measure, month.trainingDayId) != nil)
                        }
                    }
                    if let load = month.effort?.load, load.acwr > 0 {
                        SteelGauged(name: String(localized: "Ton entraînement"), value: SteelEffortWords.ramp(load.acwr).capitalizedStart, note: String(localized: "face à ton mois"), place: SteelEffortWords.rampPlace(load.acwr), usual: SteelEffortWords.rampRight, ink: .moss)
                    }
                    if let felt = recovery.dimensions.first(where: { $0.key == "subjective" })?.score {
                        SteelGauged(name: String(localized: "Ton ressenti"), value: String(localized: "\(Int(felt.rounded())) sur 100"), note: String(localized: "ce que tu as dit"), place: felt / 100, usual: Self.sound, ink: .azure)
                    }
                }
                .padding(.top, SharpitSpacing.md)
            }
        }
    }

    private func opening(_ measure: V1SleepMeasure, _ day: String) -> Opened? {
        switch measure.key {
        case .sleep: .night(day)
        case .hrv: store.marker(.hrv) == nil ? nil : .marker(.hrv)
        case .restingHr: store.marker(.restingHr) == nil ? nil : .marker(.restingHr)
        default: nil
        }
    }

    @ViewBuilder
    private func touchable(_ measure: V1SleepMeasure, _ day: String, @ViewBuilder label: () -> some View) -> some View {
        if let page = opening(measure, day) { Button { opened = page } label: { label() }.buttonStyle(.sharpitPressable) } else { label() }
    }

    /// The night is held to what is aimed at, the rest to what is usual.
    private func note(_ measure: V1SleepMeasure, _ day: String) -> String? {
        if measure.key == .sleep, let gap = store.day.night(day)?.targetDeltaMin {
            return gap <= -10 ? String(localized: "\(SteelBodyWords.minutes(-gap)) de moins que visé") : String(localized: "Ton objectif est tenu").lowercasedFirst
        }
        return SteelSleepWords.standing(measure)?.lowercasedFirst
    }

    /// Nothing is said once the body is recovered: the mark above says it.
    nonisolated static func ahead(_ days: Double?) -> String? {
        guard let days, days > 0 else { return nil }
        let whole = Int(days.rounded(.up))
        return whole == 1 ? String(localized: "Tu devrais être remis demain.") : String(localized: "Tu devrais être remis dans \(whole) jours.")
    }

    // MARK: - Against an older server, which reads no month

    /// The server calls a part sound from sixty.
    private static let sound = 0.6...1.0

    /// The lowest first on each side; a part without a mark is not drawn: the feeling is asked instead.
    @ViewBuilder
    private func parts(_ recovery: V1RecoveryResponse, _ day: String) -> some View {
        let read = recovery.dimensions.filter { $0.score != nil }.sorted { ($0.score ?? 0) < ($1.score ?? 0) }
        let holding = read.filter { ($0.score ?? 0) < 60 }, carrying = read.filter { ($0.score ?? 0) >= 60 }
        if !holding.isEmpty { SteelPart(title: String(localized: "Ce qui te freine")) { causes(holding, recovery, day) } }
        if !carrying.isEmpty { SteelPart(title: String(localized: "Ce qui te porte")) { causes(carrying, recovery, day) } }
    }

    private func causes(_ parts: [V1RecoveryDimension], _ recovery: V1RecoveryResponse, _ day: String) -> some View {
        ForEach(parts) { part in
            let said = Self.said(part, recovery, store.day.night(day))
            SteelCause(name: said.name, value: said.value, note: said.note, place: said.place, usual: said.usual, ink: said.ink)
        }
    }

    /// Said by its own measure when there is one, else by its mark alone, never called a load.
    static func said(_ part: V1RecoveryDimension, _ recovery: V1RecoveryResponse, _ sleep: V1SleepResponse?) -> (name: String, value: String, note: String, place: Double?, usual: ClosedRange<Double>, ink: SteelInk) {
        let score = part.score.map { "\(Int($0.rounded()))" } ?? "—", place = part.score.map { min(1, max(0, $0 / 100)) }, of = ""
        switch part.key {
        case "autonomic":
            guard let hrv = recovery.today.hrv, let low = recovery.today.hrvBaselineLow, let high = recovery.today.hrvBaselineHigh, low < high else { return (RecoveryReadout.dimensionLabel(part.key), score, of, place, sound, .moss) }
            return (String(localized: "Variabilité du cœur"), "\(Int(hrv.rounded())) ms", String(localized: "\(Int(low.rounded())) à \(Int(high.rounded())) d’habitude"), SteelGauge.place(hrv, in: low...high), SteelGauge.band, .moss)
        case "sleep":
            guard let sleep, let minutes = sleep.durationMin else { return (String(localized: "Ta nuit"), score, of, place, sound, .sky) }
            let gap = sleep.targetDeltaMin ?? 0
            let note = gap <= -10 ? String(localized: "\(SteelBodyWords.minutes(-gap)) de moins que visé") : String(localized: "Ton objectif est tenu")
            return (String(localized: "Ta nuit"), SteelBodyWords.minutes(minutes), note, place, sound, .sky)
        case "loadContext": return (String(localized: "Ton entraînement"), score, of, place, sound, .copper)
        case "subjective": return (String(localized: "Ton ressenti"), score, of, place, sound, .azure)
        default: return (RecoveryReadout.dimensionLabel(part.key), score, of, place, sound, .azure)
        }
    }

    private var feeling: some View {
        SteelWordFlow {
            SteelSentence(String(localized: "Tu te sens"), size: 26)
            GlassFaces(name: String(localized: "Ton ressenti"), text: SteelWords.feeling, faces: .feelings, chosen: nil) { place in
                withAnimation(.smooth) { store.day.answer(SessionFeeling.allCases[place]) { open(.feelingSaved) } }
            }
        }
    }

    // MARK: - Through time

    private static let tracks: [SteelBodyStore.Track] = [.readiness, .heart, .pulse, .stress]

    private static func name(_ track: SteelBodyStore.Track) -> String {
        switch track {
        case .readiness: String(localized: "Récupération")
        case .pulse: String(localized: "Pouls au repos")
        case .stress: String(localized: "Stress")
        default: String(localized: "Variabilité du cœur")
        }
    }

    private func past(_ day: String) -> some View {
        let known = Self.tracks.filter { !store.track($0, on: day).isEmpty }, shown = known.contains(track) ? track : known.first ?? track
        return SteelPast(word: Self.name(shown), choices: known.map { option in
            SteelChoice(title: Self.name(option), isChosen: option == shown) { withAnimation(.smooth) { track = option } }
        }) {
            SteelTimeline(
                points: store.track(shown, on: day), ink: shown == .pulse ? .rose : shown == .stress ? .flame : .moss, look: shown == .readiness ? .bars : .line, isLit: true,
                most: shown == .readiness ? 100 : nil, floor: shown == .heart ? 3.5 : shown == .pulse ? 1.5 : 4,
                says: { shown == .heart ? "\(Int($0.rounded())) ms" : "\(Int($0.rounded()))" }, chosen: Binding(get: { day }, set: { turned = $0 }), reach: $reach
            )
            .padding(.top, SharpitSpacing.sm)
        }
    }
}
