import SwiftUI

/// The day's effort on its scale, the heart hour by hour and what made it up, the energy left, the fitness explained,
/// then the time behind (mock-up chosen by the athlete, 2027-01-01, `docs/adr/0118`).
struct SteelStrainPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// The day turned to; nil stays on Jour's.
    @State var turned: String?
    /// How far back the graph looks, kept from a day to the next.
    @State private var reach = SteelSpan.week
    /// What the graph draws.
    @State private var track = SteelBodyStore.Track.strain
    @Environment(\.colorScheme) private var colorScheme
    private var shown: String { turned ?? store.day.today.dayId }

    var body: some View {
        SteelDayLeaf(
            day: shown, marker: store.day.marker(.effort), width: .wide,
            openCoach: { open(.discuss(CoachDiscussContext(target: .morningBrief(trainingDayId: shown), label: String(localized: "Ton effort"), symbol: "flame"))) },
            refresh: { await store.refreshBodyDay(shown) }, sky: .indigo, select: { turned = $0 }
        ) { page($0) }
        .task { if store.adaptation == nil { await store.load() } }
        .task(id: shown) { await store.openBodyDay(shown) }
    }

    @ViewBuilder
    private func page(_ day: String) -> some View {
        let effort = store.day.effort(on: day), month = store.day.bodily.days[day]
        if let effort {
            SteelSides(lift: 28) {
                let said = word(effort)
                SteelAnswer(value: EffortReadout.strain(effort.strain.score), of: String(localized: "sur \(EffortReadout.strainScale)"), glow: .indigo) {
                    SteelWhy(lead: said.lead, word: said.word, reasons: reasons(effort), size: 19)
                }
                SteelEffortScale(value: effort.strain.score, zone: effort.targetBand.map { min($0.low, $0.high)...max($0.low, $0.high) }, most: Double(EffortReadout.strainScale)).padding(.top, SharpitSpacing.md)
                warnings(effort, day)
                made(effort, month, day)
                fatigue(effort)
                SteelBatteryPart(battery: store.day.battery(on: day), figures: .said, isLit: true).padding(.top, SharpitSpacing.xl)
            } trailing: {
                fitness(effort, day)
                past(day)
            }
        } else {
            SteelDayPending(isAsked: store.day.reads[day]?.isAsked == true, what: String(localized: "Je lis ton effort")) { Task { await store.day.read(day) } }
        }
    }

    /// What the server sees going wrong, said before the rest.
    @ViewBuilder
    private func warnings(_ effort: V1EffortResponse, _ day: String) -> some View {
        let lines = Self.warnings(effort: effort, adaptation: store.adaptation?.trainingDayId == day ? store.adaptation : nil)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lines, id: \.name) { SteelItem(name: $0.name, note: $0.note, mark: .init(mark: .symbol("exclamationmark.triangle.fill"), ink: .copper, isLit: true)) { EmptyView() } }
            }
            .padding(.top, SharpitSpacing.lg)
        }
    }

    nonisolated static func warnings(effort: V1EffortResponse, adaptation: V1AdaptationResponse?) -> [(name: String, note: String)] {
        [
            effort.overreaching.map { (String(localized: "Tu forces plus que tu ne récupères"), $0.label) },
            adaptation?.overreachingWithoutAdaptation == true ? (String(localized: "Tu charges beaucoup sans progresser"), String(localized: "Une semaine plus légère peut te relancer.")) : nil,
            adaptation?.plateauRisk == true ? (String(localized: "Tes progrès stagnent"), String(localized: "Ton corps ne répond plus aux dernières semaines.")) : nil,
        ].compactMap(\.self)
    }

    private func word(_ effort: V1EffortResponse) -> (lead: String, word: String) {
        guard let score = effort.strain.score else { return ("", String(localized: "Rien encore.")) }
        guard let band = effort.targetBand else { return ("", effort.strain.label.capitalizedStart + ".") }
        if score > band.high { return ("", String(localized: "Un gros effort.")) }
        if score >= band.low { return (String(localized: "Juste"), String(localized: "l’effort qu’il faut.")) }
        return effort.trainingDayId == TrainingDayId.today() ? (String(localized: "Encore"), String(localized: "de la place.")) : (String(localized: "Une journée"), String(localized: "calme."))
    }

    /// Two or three lines, no more: the page says the rest itself.
    private func reasons(_ effort: V1EffortResponse) -> [(name: String, detail: String)] {
        [
            effort.targetBand.map { (String(localized: "Ta zone : \(SteelBodyWords.number($0.low)) à \(SteelBodyWords.number($0.high))"), String(localized: "Ce que ton corps peut prendre")) },
            effort.load.daily > 0 ? (String(localized: "Charge \(Int(effort.load.daily.rounded()))"), String(localized: "Ton entraînement du jour")) : nil,
            effort.load.weekly > 0 ? (String(localized: "Charge \(Int(effort.load.weekly.rounded())) sur sept jours"), String(localized: "\(Int(effort.load.avgWeeklyTss.rounded())) d’habitude")) : nil,
        ].compactMap(\.self)
    }

    // MARK: - The day

    /// The heart hour by hour, then what the day was made of, each beside an ordinary one.
    @ViewBuilder
    private func made(_ effort: V1EffortResponse, _ month: V1BodyDay?, _ day: String) -> some View {
        let beats = store.day.beats(on: day), sessions = month?.sessions ?? [], signals = effort.composition.signals
        if beats.count > 6 || !sessions.isEmpty || signals.steps != nil {
            SteelPart(title: String(localized: "Ta journée")) {
                if beats.count > 6 { SteelHeartDay(beats: beats, sessions: sessions).padding(.top, SharpitSpacing.xxs) }
                VStack(spacing: 0) {
                    ForEach(sessions) { session in
                        Button { open(.activity(session.id)) } label: {
                            row(.symbol(session.sport.steelSymbol), session.sport.steelInk, "\(session.title ?? session.sport.label), \(SteelBodyWords.minutes(session.minutes))",
                                String(localized: "de \(SteelBodyWords.clock(session.startMin)) à \(SteelBodyWords.clock(session.startMin + session.minutes))"), opens: true)
                        }
                        .buttonStyle(.sharpitPressable)
                    }
                    if let steps = signals.steps { row(.symbol("figure.walk"), .sky, String(localized: "\(EffortReadout.steps(steps)) pas"), compared(month?.measure(.steps), day)) }
                    if let stress = signals.stress { row(.symbol("waveform.path.ecg"), .plum, String(localized: "Stress \(Int(stress.rounded())) sur 100"), compared(month?.measure(.stress), day), isLast: true) }
                }
                .padding(.top, SharpitSpacing.xs)
            }
        }
    }

    /// A day still running is not held against whole ones.
    private func compared(_ measure: V1SleepMeasure?, _ day: String) -> String? {
        day < TrainingDayId.today() ? measure.flatMap(SteelEffortWords.beside) : String(localized: "jusqu’ici")
    }

    private func row(_ mark: SteelMark, _ ink: SteelInk, _ name: String, _ note: String?, opens: Bool = false, isLast: Bool = false) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            SteelEngraving(mark: mark, ink: ink, isLit: true, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(SteelType.font(16, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                if let note { Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
            }
            Spacer(minLength: 0)
            if opens { SteelPoint() }
        }
        .frame(minHeight: 60)
        .contentShape(.rect)
        .overlay(alignment: .bottom) { if !isLast { Rectangle().fill(SharpitColor.divider).frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }

    /// What tires the most, the rest behind its word.
    @ViewBuilder
    private func fatigue(_ effort: V1EffortResponse) -> some View {
        let read = effort.dimensions.filter { $0.available && $0.score != nil }.sorted { ($0.score ?? 0) > ($1.score ?? 0) }
        if let first = read.first {
            SteelWhy(
                lead: String(localized: "Ce qui te fatigue le plus :"), word: first.label.lowercasedFirst + ".",
                reasons: read.map { ($0.label, [$0.intensity, $0.score.map { String(localized: "\(Int($0.rounded())) sur 100") }].compactMap(\.self).joined(separator: ", ")) }, size: 19
            )
            .padding(.top, SharpitSpacing.xl)
        }
    }

    // MARK: - Through time

    /// The effort counts the whole day, held to what was right that day; the load the sessions alone.
    @ViewBuilder
    private func past(_ day: String) -> some View {
        let names: [(SteelBodyStore.Track, String)] = [(.strain, String(localized: "Effort")), (.load, String(localized: "Charge des séances"))]
        let known = names.filter { !store.track($0.0, on: day).isEmpty }
        if let first = known.first {
            let shown = known.first { $0.0 == track } ?? first, isEffort = shown.0 == .strain
            SteelPast(word: shown.1, choices: known.map { option in
                SteelChoice(title: option.1, isChosen: option.0 == shown.0) { withAnimation(.smooth) { track = option.0 } }
            }) {
                SteelTimeline(
                    points: store.track(shown.0, on: day), ink: .indigo, look: .bars, isLit: true, corridor: isEffort ? { zone($0) } : nil,
                    says: { isEffort ? SteelBodyWords.number($0, digits: 1) : "\(Int($0.rounded()))" }, chosen: Binding(get: { day }, set: { turned = $0 }), reach: $reach
                )
                .padding(.top, SharpitSpacing.sm)
                let note = isEffort ? (reach == .week ? SteelEffortWords.within(week(until: TrainingDayId.today())) : nil) : String(localized: "L’effort compte toute ta journée, la charge seulement tes séances.")
                if let note { Text(note).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.md) }
            }
        }
    }

    private func zone(_ date: Date) -> ClosedRange<Double>? {
        store.day.effort(on: TrainingDayId.today(now: date))?.targetBand.map { min($0.low, $0.high)...max($0.low, $0.high) }
    }

    /// The seven days drawn, those whose zone is known; the one still running is not judged.
    private func week(until last: String) -> [(strain: Double, band: V1TodayTargetBand)] {
        (1...6).compactMap { back in
            guard let day = SteelDayStore.day(last, moved: -back), let effort = store.day.effort(on: day), let strain = effort.strain.score, let band = effort.targetBand else { return nil }
            return (strain, band)
        }
    }

    // MARK: - Fitness

    @ViewBuilder
    private func fitness(_ effort: V1EffortResponse, _ day: String) -> some View {
        let points = effort.pmc
        if points.count > 7, let first = points.first, let last = points.last, let word = SteelFitness.word(points.map(\.ctl)) {
            VStack(alignment: .leading, spacing: 0) {
                SteelWhy(lead: String(localized: "Ta forme"), word: word, reasons: [
                    (String(localized: "Forme de fond : \(Int(last.ctl.rounded()))"), String(localized: "\(Int(first.ctl.rounded())) le \(SteelSeasonWords.day(TrainingDayId.date(first.date) ?? .now))")),
                    (String(localized: "Fatigue : \(Int(last.atl.rounded()))"), String(localized: "Tes sept derniers jours")),
                    (String(localized: "Fraîcheur : \(TrainingLoadReadout.signed(last.tsb))"), last.tsb >= 0 ? String(localized: "Tu as de la marge") : String(localized: "Tu portes de la fatigue")),
                ], size: 19)
                explained(last).padding(.top, SharpitSpacing.xs)
                SteelTwoLines(first: points.map(\.ctl), second: points.map(\.atl)).frame(height: 130).padding(.top, SharpitSpacing.sm)
                SteelEnds(from: SteelBodyWords.shortDay(TrainingDayId.date(first.date) ?? .now), to: SteelBodyWords.shortDay(TrainingDayId.date(last.date) ?? .now)).padding(.top, SharpitSpacing.xxs)
            }
            .padding(.top, SharpitSpacing.xl)
        }
        ahead(effort, day).padding(.top, SharpitSpacing.lg)
    }

    /// The two lines named in the sentence that explains them, each in its colour.
    private func explained(_ last: V1EffortPmcPoint) -> some View {
        let isDark = colorScheme == .dark
        let form = Text("Forme \(Int(last.ctl.rounded()))").foregroundStyle(SteelInk.sky.color).fontWeight(.semibold)
        let tired = Text("Fatigue \(Int(last.atl.rounded()))").foregroundStyle(isDark ? SteelInk.flame.color : SteelInk.flame.color.mix(with: .black, by: 0.3)).fontWeight(.semibold)
        return Text("\(form), ce que tu as construit. \(tired), tes derniers jours. Quand la fatigue passe au-dessus, tu construis.")
            .font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
    }

    private func ahead(_ effort: V1EffortResponse, _ day: String) -> some View {
        SteelGauges {
            if effort.load.acwr > 0 {
                SteelGauged(name: String(localized: "Montée de la charge"), value: SteelEffortWords.ramp(effort.load.acwr).capitalizedStart, note: String(localized: "\(EffortReadout.ramp(effort.load.acwr)), face à ton mois"), place: SteelEffortWords.rampPlace(effort.load.acwr), usual: SteelEffortWords.rampRight)
            }
            if let tsb = effort.pmc.last?.tsb {
                SteelGauged(name: String(localized: "Fraîcheur"), value: TrainingLoadReadout.signed(tsb), note: SteelEffortWords.fresh(tsb), place: (tsb + 30) / 60, usual: (20.0 / 60)...(38.0 / 60))
            }
            if store.adaptation?.trainingDayId == day, let index = store.adaptation?.index, let trend = store.adaptation?.trendLabel {
                SteelGauged(name: String(localized: "Tu progresses"), value: String(localized: "\(Int(index.rounded())) sur 100"), note: trend == "—" ? nil : trend.lowercasedFirst, place: index / 100, usual: 0.6...1, ink: .moss)
            }
        }
    }
}

/// Two lines on one scale: the fitness over its veil, the fatigue alone.
struct SteelTwoLines: View {
    let first: [Double]
    let second: [Double]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            guard let low = (first + second).min(), let high = (first + second).max(), high > low, first.count > 1 else { return }
            func points(_ values: [Double]) -> [CGPoint] {
                values.enumerated().map { CGPoint(x: 6 + (size.width - 12) * CGFloat($0) / CGFloat(values.count - 1), y: 7 + (size.height - 14) * CGFloat(1 - ($1 - low) / (high - low))) }
            }
            let tired = points(second)
            let form = points(first), pen = StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
            // The gap between them is the room there is: no light where the fatigue is over.
            var veil = SteelBend.path(form)
            SteelBend.follow(tired.reversed(), on: &veil)
            veil.closeSubpath()
            let ink = SteelInk.sky.color
            context.fill(veil, with: .color(ink.opacity(0.13)))
            for (line, color) in [(form, ink), (points(second), SteelInk.flame.color)] {
                context.stroke(SteelBend.path(line), with: .color(color), style: pen)
                if let last = line.last { SteelBend.bead(at: last, in: context, color: color) }
            }
        }
        .accessibilityHidden(true)
    }
}
