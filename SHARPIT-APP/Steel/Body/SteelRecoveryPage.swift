import SwiftUI

/// How recovered the body is this morning, what holds it back, what carries it, then the heart over time.
struct SteelRecoveryPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// The morning turned to; nil stays on Jour's day.
    @State var turned: String?
    /// What the graph draws.
    @State private var track = SteelBodyStore.Track.heart
    /// How far back the graph looks, kept from a day to the next.
    @State private var reach = SteelSpan.month
    private var shown: String { turned ?? store.day.today.dayId }

    var body: some View {
        SteelDayLeaf(
            day: shown, marker: store.day.marker(.recovery), width: .wide,
            openCoach: { open(.discuss(CoachDiscussContext(target: .morningBrief(trainingDayId: shown), label: String(localized: "Ta récupération"), symbol: "heart"))) },
            refresh: { await store.day.read(shown) }, select: { turned = $0 }
        ) { page($0) }
        .task { if store.heart.isEmpty { await store.load() } }
        .task(id: shown) { await store.turn(to: shown) }
    }

    @ViewBuilder
    private func page(_ day: String) -> some View {
        let recovery = store.day.reads[day]?.recovery
        SteelSides(lift: 22) {
        if let recovery, let score = recovery.readinessScore {
            HStack(spacing: 18) {
                SteelScoreRing(score: Int(score.rounded()), size: 104, ink: SteelInk.moss.color, name: String(localized: "Récupération"))
                    .padding(.horizontal, 5) // its line is drawn astride its edge
                VStack(alignment: .leading, spacing: 4) {
                    SteelSentence(recovery.rationale.first ?? recovery.signal.label, size: 22)
                    if let ahead = Self.ahead(recovery.estimatedRecoveryDays) { Text(ahead).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }
                    SteelCredit()
                }
            }
            .padding(.top, SharpitSpacing.md)
            parts(recovery, day)
        } else if recovery == nil {
            SteelDayPending(isAsked: store.day.reads[day]?.isAsked == true, what: String(localized: "Je lis ta récupération")) { Task { await store.day.read(day) } }
        } else {
            SteelSentence(recovery?.isCalibrating == true ? String(localized: "J’apprends ton rythme, encore quelques nuits.") : String(localized: "Pas encore de lecture ce matin."), size: 26).padding(.top, SharpitSpacing.xs)
        }
        } trailing: {
        if let recovery { signs(recovery) }
        if day == TrainingDayId.today(), store.day.hasFeeling == false { feeling.padding(.top, SharpitSpacing.xl) }
        if recovery?.readinessScore != nil { past(day) }
        }
    }

    /// Nothing is said once the body is recovered: the mark above says it.
    nonisolated static func ahead(_ days: Double?) -> String? {
        guard let days, days > 0 else { return nil }
        let whole = Int(days.rounded(.up))
        return whole == 1 ? String(localized: "Tu devrais être remis demain.") : String(localized: "Tu devrais être remis dans \(whole) jours.")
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
        .padding(.top, recovery.alerts.isEmpty && !recovery.dissonanceDetected && recovery.keyEvidence.isEmpty ? 0 : 30)
    }

    // MARK: - What weighs, what carries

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
            let said = Self.said(part, recovery, store.day.reads[day]?.sleep)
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

    private static let tracks: [SteelBodyStore.Track] = [.heart, .pulse, .stress]

    private static func name(_ track: SteelBodyStore.Track) -> String {
        switch track {
        case .pulse: String(localized: "Pouls au repos")
        case .stress: String(localized: "Stress")
        default: String(localized: "Variabilité du cœur")
        }
    }

    private func past(_ day: String) -> some View {
        let known = Self.tracks.filter { !store.track($0, on: day).isEmpty }
        return SteelPart(title: String(localized: "Dans le temps")) {
            GlassMenu(Self.name(track), size: 17, choices: known.map { option in
                SteelChoice(title: Self.name(option), isChosen: option == track) { withAnimation(.smooth) { track = option } }
            })
            .padding(.vertical, 10)
            SteelTimeline(
                points: store.track(track, on: day), ink: track == .heart ? .moss : track == .pulse ? .rose : .flame, floor: track == .heart ? 3.5 : track == .pulse ? 1.5 : 4,
                says: { track == .heart ? "\(Int($0.rounded())) ms" : "\(Int($0.rounded()))" }, chosen: Binding(get: { day }, set: { turned = $0 }), reach: $reach
            )
        }
    }
}
