import SwiftUI

/// The day's effort against the one advised, what it is made of, the week, the fitness, then the time behind.
struct SteelStrainPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// The day turned to; nil stays on Jour's.
    @State var turned: String?
    /// How far back the graph looks, kept from a day to the next.
    @State private var reach = SteelSpan.month
    private var shown: String { turned ?? store.day.today.dayId }

    var body: some View {
        SteelDayLeaf(
            day: shown, marker: store.day.marker(.effort), width: .wide,
            openCoach: { open(.discuss(CoachDiscussContext(target: .morningBrief(trainingDayId: shown), label: String(localized: "Ton effort"), symbol: "flame"))) },
            refresh: { await store.day.read(shown) }, select: { turned = $0 }
        ) { page($0) }
        .task { if store.adaptation == nil { await store.load() } }
        .task(id: shown) { await store.turn(to: shown) }
    }

    @ViewBuilder
    private func page(_ day: String) -> some View {
        let effort = store.day.reads[day]?.effort
        if let effort {
            SteelSides(lift: 28) {
            SteelAnswer(value: EffortReadout.strain(effort.strain.score), of: String(localized: "sur \(EffortReadout.strainScale)")) {
                SteelWhy(lead: "", word: word(effort).capitalizedStart, reasons: reasons(effort), size: 19)
            }
            scale(effort).padding(.top, SharpitSpacing.sm)
            warnings(effort, day)
            origin(effort)
            SteelBatteryPart(battery: store.day.reads[day]?.battery ?? .init(), figures: .ends).padding(.top, SharpitSpacing.xl)
            } trailing: {
                week(effort)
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

    private func word(_ effort: V1EffortResponse) -> String {
        guard let score = effort.strain.score else { return String(localized: "rien encore.") }
        guard let band = effort.targetBand else { return effort.strain.label.lowercasedFirst + "." }
        return score < band.low ? (effort.trainingDayId == TrainingDayId.today() ? String(localized: "encore de la place.") : String(localized: "peu d’effort.")) : score > band.high ? String(localized: "un gros effort.") : String(localized: "l’effort qu’il faut.")
    }

    private func reasons(_ effort: V1EffortResponse) -> [(name: String, detail: String)] {
        [
            effort.targetBand.map { (String(localized: "Ta zone : \(SteelBodyWords.number($0.low)) à \(SteelBodyWords.number($0.high))"), String(localized: "Ce que ton corps peut prendre")) },
            effort.load.daily > 0 ? (String(localized: "Charge \(Int(effort.load.daily.rounded()))"), String(localized: "Ton entraînement du jour")) : nil,
            effort.composition.signals.stress.map { (String(localized: "Stress \(Int($0.rounded())) sur 100"), String(localized: "Ta journée, hors séance")) },
            effort.composition.signals.bodyBattery.map { (String(localized: "Énergie \(Int($0.rounded())) sur 100"), String(localized: "Ce que ta montre estime qu’il te reste")) },
            effort.load.weekly > 0 ? (String(localized: "Charge \(Int(effort.load.weekly.rounded())) sur sept jours"), String(localized: "\(Int(effort.load.avgWeeklyTss.rounded())) d’habitude")) : nil,
            effort.composition.signals.steps.map { (String(localized: "\(EffortReadout.steps($0)) pas"), String(localized: "Le reste de ta journée")) },
        ].compactMap(\.self)
    }

    private func scale(_ effort: V1EffortResponse) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            SteelScale(value: effort.strain.score, range: effort.targetBand.map { min($0.low, $0.high)...max($0.low, $0.high) }, ends: 0...Double(EffortReadout.strainScale), ink: .indigo)
            if let band = effort.targetBand {
                Text("Ta zone : \(SteelBodyWords.number(band.low)) à \(SteelBodyWords.number(band.high))").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            }
        }
    }

    /// What the day's effort is made of, and what tires the most.
    @ViewBuilder
    private func origin(_ effort: V1EffortResponse) -> some View {
        let signals = effort.composition.signals
        let facts = [
            effort.load.daily > 0 ? ("\(Int(effort.load.daily.rounded()))", String(localized: "charge")) : nil,
            signals.steps.map { (EffortReadout.steps($0), String(localized: "pas")) },
            signals.stress.map { ("\(Int($0.rounded()))", String(localized: "stress")) },
        ].compactMap(\.self)
        if !facts.isEmpty { SteelPart(title: String(localized: "D’où il vient")) { SteelFacts(facts: facts.map { (value: $0.0, name: $0.1) }).padding(.top, SharpitSpacing.sm) } }
        fatigue(effort)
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

    /// What was trained, as far back as asked.
    @ViewBuilder
    private func past(_ day: String) -> some View {
        let loads = store.track(.load, on: day)
        if !loads.isEmpty {
            SteelPart(title: String(localized: "Dans le temps"), trailing: String(localized: "charge des séances")) {
                Text("L’effort compte toute ta journée, la charge seulement tes séances.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
                SteelTimeline(points: loads, ink: .indigo, look: .bars, says: { "\(Int($0.rounded()))" }, chosen: Binding(get: { day }, set: { turned = $0 }), reach: $reach)
            }
        }
    }

    // MARK: - The week

    @ViewBuilder
    private func week(_ effort: V1EffortResponse) -> some View {
        let days = Array((effort.strainPerformance?.history ?? []).suffix(7))
        if days.count > 1 {
            SteelPart(title: String(localized: "Ta semaine"), trailing: String(localized: "conseillé en gris")) {
                SteelBars(
                    values: days.map(\.strain), asked: days.map(\.high),
                    names: days.map { day in
                        TrainingDayId.date(day.date).map { $0.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: "") } ?? ""
                    },
                    ink: .indigo, shown: days.firstIndex { $0.date == effort.trainingDayId }, height: 96, choose: { turned = days[$0].date }
                )
                .padding(.top, SharpitSpacing.md)
            }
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
                SteelTwoLines(first: points.map(\.ctl), second: points.map(\.atl)).frame(height: 130).padding(.top, SharpitSpacing.sm)
                SteelEnds(from: SteelBodyWords.shortDay(TrainingDayId.date(first.date) ?? .now), to: SteelBodyWords.shortDay(TrainingDayId.date(last.date) ?? .now)).padding(.top, SharpitSpacing.xxs)
                HStack(spacing: 20) {
                    key(String(localized: "Forme \(Int(last.ctl.rounded()))"), .sky)
                    key(String(localized: "Fatigue \(Int(last.atl.rounded()))"), .flame)
                    Spacer(minLength: 0)
                    Text("Fraîcheur \(TrainingLoadReadout.signed(last.tsb))").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                }
                .padding(.top, SharpitSpacing.sm)
            }
            .padding(.top, SharpitSpacing.xl)
        }
        ahead(effort, day).padding(.top, SharpitSpacing.xs)
    }

    private func key(_ name: String, _ ink: SteelInk) -> some View {
        HStack(spacing: 6) {
            Circle().fill(ink.color).frame(width: 8, height: 8)
            Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func ahead(_ effort: V1EffortResponse, _ day: String) -> some View {
        VStack(spacing: 0) {
            if store.adaptation?.trainingDayId == day, let index = store.adaptation?.index, let trend = store.adaptation?.trendLabel {
                SteelCause(name: String(localized: "Tu progresses"), value: "\(Int(index.rounded()))", note: trend == "—" ? String(localized: "sur 100") : trend.lowercasedFirst, place: min(1, max(0, index / 100)), usual: 0.6...1, ink: .moss)
            }
            if effort.load.acwr > 0 {
                let sweet = EffortReadout.rampSweetSpot
                SteelCause(
                    name: String(localized: "Montée de la charge"), value: EffortReadout.ramp(effort.load.acwr), note: ramp(effort.load.acwr),
                    place: min(1, max(0, (effort.load.acwr - 0.4) / 1.4)), usual: ((sweet.lowerBound - 0.4) / 1.4)...((sweet.upperBound - 0.4) / 1.4), ink: .moss
                )
            }
        }
    }

    private func ramp(_ ratio: Double) -> String {
        ratio < EffortReadout.rampSweetSpot.lowerBound ? String(localized: "tu peux charger") : ratio > EffortReadout.rampSweetSpot.upperBound ? String(localized: "tu montes vite") : String(localized: "au bon rythme")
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
            let form = points(first), pen = StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
            var veil = SteelBend.path(form)
            veil.addLine(to: CGPoint(x: form[form.count - 1].x, y: size.height))
            veil.addLine(to: CGPoint(x: form[0].x, y: size.height))
            veil.closeSubpath()
            let ink = SteelInk.sky.color
            context.fill(veil, with: .linearGradient(Gradient(colors: [ink.opacity(0.14), ink.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            for (line, color) in [(form, ink), (points(second), SteelInk.flame.color)] {
                context.stroke(SteelBend.path(line), with: .color(color), style: pen)
                if let last = line.last { SteelBend.bead(at: last, in: context, color: color) }
            }
        }
        .accessibilityHidden(true)
    }
}
