import SwiftUI

/// How recovered the body is this morning, what holds it back, and the heart behind it.
struct SteelRecoveryPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// The morning turned to; nil stays on Jour's day.
    @State private var turned: String?
    @State private var isLong = false
    private var shown: String { turned ?? store.day.today.dayId }

    var body: some View {
        SteelDayLeaf(
            day: shown, marker: store.day.marker(.recovery),
            openCoach: { open(.discuss(CoachDiscussContext(target: .morningBrief(trainingDayId: shown), label: String(localized: "Ta récupération"), symbol: "heart"))) },
            refresh: { await store.day.read(shown) }, select: { turned = $0 }
        ) { page($0) }
        .task { if store.heart.isEmpty { await store.load() } }
        .task(id: shown) { await store.turn(to: shown) }
    }

    @ViewBuilder
    private func page(_ day: String) -> some View {
        let recovery = store.day.reads[day]?.recovery
        if let recovery, let score = recovery.readinessScore {
            SteelWhy(lead: String(localized: "Ton corps est à"), word: String(localized: "\(Int(score.rounded())) sur 100."), reasons: reasons(recovery)).padding(.top, 8)
            if let why = recovery.rationale.first { Text(why).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).padding(.top, 8) }
            if !recovery.dimensions.isEmpty { parts(recovery, day).padding(.top, 26) }
        } else if recovery == nil {
            SteelDayPending(isAsked: store.day.reads[day]?.isAsked == true, what: String(localized: "Je lis ta récupération")) { Task { await store.day.read(day) } }
        } else {
            SteelSentence(recovery?.isCalibrating == true ? String(localized: "J’apprends ton rythme, encore quelques nuits.") : String(localized: "Pas encore de lecture ce matin."), size: 26).padding(.top, 8)
        }
        if let recovery { signs(recovery) }
        if day == TrainingDayId.today(), store.day.hasFeeling == false { feeling.padding(.top, 34) }
        heart(recovery, day)
    }

    private func reasons(_ recovery: V1RecoveryResponse) -> [(name: String, detail: String)] {
        recovery.dimensions.filter { $0.score != nil }.sorted { ($0.score ?? 0) < ($1.score ?? 0) }.enumerated().map { index, part in
            let name = RecoveryReadout.dimensionLabel(part.key)
            return (index == 0 && recovery.limiter != nil ? String(localized: "\(name), ce qui pèse le plus") : name, String(localized: "\(Int((part.score ?? 0).rounded())) sur 100"))
        }
    }

    /// What stood out this morning, and what the reading rests on.
    @ViewBuilder
    private func signs(_ recovery: V1RecoveryResponse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(recovery.alerts) { Text($0.label).font(SteelType.label) }
            if recovery.dissonanceDetected { Text("Tes mesures et ton ressenti ne disent pas la même chose.").font(SteelType.label) }
            if !recovery.keyEvidence.isEmpty {
                SteelWhy(lead: String(localized: "Je lis ça dans"), word: String(localized: "tes mesures."), reasons: recovery.keyEvidence.map { ($0, "") }, size: 22)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 26)
    }

    // MARK: - Four parts

    private func parts(_ recovery: V1RecoveryResponse, _ day: String) -> some View {
        SteelPairs {
            ForEach(recovery.dimensions) { part in
                let said = said(part, recovery, store.day.reads[day])
                SteelWideRule(name: RecoveryReadout.dimensionLabel(part.key), value: said.value, note: said.note, place: said.place, usual: said.usual, ink: said.ink)
            }
        }
    }

    private func said(_ part: V1RecoveryDimension, _ recovery: V1RecoveryResponse, _ read: SteelDayStore.Read?) -> (value: String, note: String, place: Double?, usual: ClosedRange<Double>, ink: SteelInk) {
        let score = part.score.map { "\(Int($0.rounded()))" } ?? "—"
        // The server calls a part sound from sixty.
        let place = part.score.map { min(1, max(0, $0 / 100)) }, sound = 0.6...1.0
        switch part.key {
        case "autonomic":
            guard let hrv = recovery.today.hrv, let low = recovery.today.hrvBaselineLow, let high = recovery.today.hrvBaselineHigh, low < high else { return (score, String(localized: "sur 100"), place, sound, .azure) }
            return ("\(Int(hrv.rounded())) ms", String(localized: "\(Int(low.rounded())) à \(Int(high.rounded())) d’habitude"), SteelGauge.place(hrv, in: low...high), SteelGauge.band, .azure)
        case "sleep": return (score, read?.sleep?.durationMin.map(SteelBodyWords.minutes) ?? String(localized: "sur 100"), place, sound, .indigo)
        case "loadContext":
            let load = read?.effort?.cardioLoad.map { String(localized: "fatigue \(Int($0.atl.rounded())), forme \(Int($0.ctl.rounded()))") }
            return (score, load ?? String(localized: "sur 100"), place, sound, .copper)
        default:
            return (part.score == nil ? String(localized: "à dire") : score, String(localized: "ce matin"), place, sound, .moss)
        }
    }

    private var feeling: some View {
        SteelAsk(lead: String(localized: "Tu te sens"), word: String(localized: "comment ?"), choices: SessionFeeling.allCases.reversed().map { feeling in
            SteelChoice(title: feeling.storedValue) { withAnimation(.smooth) { store.day.answer(feeling) { open(.feelingSaved) } } }
        })
    }

    // MARK: - The heart

    @ViewBuilder
    private func heart(_ recovery: V1RecoveryResponse?, _ day: String) -> some View {
        if let nights = store.factor(.recovery, isLong: isLong, until: day) {
            VStack(alignment: .leading, spacing: 10) {
                SteelHead(title: String(localized: "Variabilité du cœur"), trailing: recovery?.today.hrv.map { "\(Int($0.rounded())) ms" })
                SteelLane(factor: nights, ink: .moss, height: 110)
                SteelAsk(lead: String(localized: "Sur"), word: isLong ? String(localized: "6 mois") : String(localized: "6 semaines"), choices: [true, false].map { long in
                    SteelChoice(title: long ? String(localized: "6 mois") : String(localized: "6 semaines"), isChosen: long == isLong) { withAnimation(.smooth) { isLong = long } }
                }, size: 17)
            }
            .padding(.top, 34)
        }
        let last = TrainingDayId.date(day) ?? .now
        let beats = (store.marker(.restingHr)?.series ?? []).filter { Calendar.current.startOfDay(for: $0.date) <= last }
        if beats.count > 2, let first = beats.first, let last = beats.last {
            VStack(alignment: .leading, spacing: 10) {
                SteelHead(title: String(localized: "Pouls au repos"), trailing: "\(Int(last.value.rounded()))")
                SteelCurve(values: beats.map(\.value), ink: .rose).frame(height: 96)
                SteelEnds(from: SteelBodyWords.shortDay(first.date), to: SteelBodyWords.shortDay(last.date))
            }
            .padding(.top, 28)
        }
    }
}
