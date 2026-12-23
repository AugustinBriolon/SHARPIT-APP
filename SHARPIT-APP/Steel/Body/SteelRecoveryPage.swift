import SwiftUI

/// How recovered the body is this morning, what holds it back, and the heart behind it.
struct SteelRecoveryPage: View {
    let store: SteelBodyStore
    let back: String
    let open: SteelOpener

    private var recovery: V1RecoveryResponse? { store.day.recovery }

    var body: some View {
        SteelLeaf(small: store.day.today.isToday ? String(localized: "Ce matin") : TrainingDayId.displayName(store.day.today.dayId), back: back, openCoach: { open(.coach) }) {
            if let recovery, let score = recovery.readinessScore {
                SteelWhy(lead: String(localized: "Ton corps est à"), word: String(localized: "\(Int(score.rounded())) sur 100."), reasons: reasons(recovery)).padding(.top, 8)
                if let why = recovery.rationale.first { Text(why).font(SteelType.label).lineSpacing(2).opacity(0.82).padding(.top, 8) }
                if !recovery.dimensions.isEmpty { parts(recovery).padding(.top, 26) }
            } else {
                SteelSentence(recovery?.isCalibrating == true ? String(localized: "J’apprends ton rythme, encore quelques nuits.") : String(localized: "Pas encore de lecture ce matin."), size: 26).padding(.top, 8)
            }
            if store.day.today.isToday, store.day.hasFeeling == false { feeling.padding(.top, 34) }
            heart
        }
        .task { if store.heart.isEmpty { await store.load() } }
    }

    private func reasons(_ recovery: V1RecoveryResponse) -> [(name: String, detail: String)] {
        recovery.dimensions.filter { $0.score != nil }.sorted { ($0.score ?? 0) < ($1.score ?? 0) }.enumerated().map { index, part in
            let name = RecoveryReadout.dimensionLabel(part.key)
            return (index == 0 && recovery.limiter != nil ? String(localized: "\(name), ce qui pèse le plus") : name, String(localized: "\(Int((part.score ?? 0).rounded())) sur 100"))
        }
    }

    // MARK: - Four parts

    private func parts(_ recovery: V1RecoveryResponse) -> some View {
        SteelPairs {
            ForEach(recovery.dimensions) { part in
                let said = said(part, recovery)
                SteelWideRule(name: RecoveryReadout.dimensionLabel(part.key), value: said.value, note: said.note, place: said.place, usual: said.usual, ink: said.ink)
            }
        }
    }

    private func said(_ part: V1RecoveryDimension, _ recovery: V1RecoveryResponse) -> (value: String, note: String, place: Double?, usual: ClosedRange<Double>, ink: SteelInk) {
        let score = part.score.map { "\(Int($0.rounded()))" } ?? "—"
        // The server calls a part sound from sixty.
        let place = part.score.map { min(1, max(0, $0 / 100)) }, sound = 0.6...1.0
        switch part.key {
        case "autonomic":
            guard let hrv = recovery.today.hrv, let low = recovery.today.hrvBaselineLow, let high = recovery.today.hrvBaselineHigh, low < high else { return (score, String(localized: "sur 100"), place, sound, .azure) }
            return ("\(Int(hrv.rounded())) ms", String(localized: "\(Int(low.rounded())) à \(Int(high.rounded())) d’habitude"), SteelGauge.place(hrv, in: low...high), SteelGauge.band, .azure)
        case "sleep": return (score, store.day.sleep?.durationMin.map(SteelBodyWords.minutes) ?? String(localized: "sur 100"), place, sound, .indigo)
        case "loadContext":
            let load = store.day.effort?.cardioLoad.map { String(localized: "fatigue \(Int($0.atl.rounded())), forme \(Int($0.ctl.rounded()))") }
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
    private var heart: some View {
        if let nights = store.factor(.recovery, isLong: false) {
            VStack(alignment: .leading, spacing: 10) {
                SteelHead(title: String(localized: "Variabilité du cœur"), trailing: recovery?.today.hrv.map { "\(Int($0.rounded())) ms" })
                SteelLane(factor: nights, ink: .azure, height: 110)
            }
            .padding(.top, 34)
        }
        let beats = store.marker(.restingHr)?.series ?? []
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
