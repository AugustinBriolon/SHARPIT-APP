import SwiftUI

/// The day's effort against the one advised, the week day by day, and where the fitness is heading.
struct SteelStrainPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// The day turned to; nil stays on Jour's.
    @State var turned: String?
    private var shown: String { turned ?? store.day.today.dayId }

    var body: some View {
        SteelDayLeaf(
            day: shown, marker: store.day.marker(.effort),
            openCoach: { open(.discuss(CoachDiscussContext(target: .morningBrief(trainingDayId: shown), label: String(localized: "Ton effort"), symbol: "flame"))) },
            refresh: { await store.day.read(shown) }, turns: false, select: { turned = $0 }
        ) { page($0) }
        .task { if store.adaptation == nil { await store.load() } }
        .task(id: shown) { await store.turn(to: shown) }
    }

    @ViewBuilder
    private func page(_ day: String) -> some View {
        let effort = store.day.reads[day]?.effort
        if let effort {
            SteelWhy(lead: day == TrainingDayId.today() ? String(localized: "Aujourd’hui,") : String(localized: "Ce jour-là,"), word: word(effort), reasons: reasons(effort)).padding(.top, 8)
            figure(effort).padding(.top, 16)
            fatigue(effort)
            past.padding(.top, 34)
            week(effort).padding(.top, 34)
            fitness(effort).padding(.top, 38)
            ahead(effort, day).padding(.top, 34)
        } else {
            SteelDayPending(isAsked: store.day.reads[day]?.isAsked == true, what: String(localized: "Je lis ton effort")) { Task { await store.day.read(day) } }
        }
    }

    private func word(_ effort: V1EffortResponse) -> String {
        guard let score = effort.strain.score else { return String(localized: "rien encore.") }
        guard let band = effort.targetBand else { return effort.strain.label.lowercasedFirst + "." }
        return score < band.low ? String(localized: "peu d’effort.") : score > band.high ? String(localized: "un gros effort.") : String(localized: "l’effort qu’il faut.")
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

    private func figure(_ effort: V1EffortResponse) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(EffortReadout.strain(effort.strain.score)).font(SteelType.font(56, weight: .semibold, relativeTo: .largeTitle)).tracking(-2)
                .lineLimit(1).minimumScaleFactor(0.5).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            SteelScale(value: effort.strain.score, range: effort.targetBand.map { min($0.low, $0.high)...max($0.low, $0.high) }, ends: 0...Double(EffortReadout.strainScale), ink: .indigo)
            SteelEnds(from: "0", to: "\(EffortReadout.strainScale)")
        }
        .accessibilityElement(children: .combine)
    }

    /// What tires the most, the rest behind its word.
    @ViewBuilder
    private func fatigue(_ effort: V1EffortResponse) -> some View {
        let read = effort.dimensions.filter { $0.available && $0.score != nil }.sorted { ($0.score ?? 0) > ($1.score ?? 0) }
        if let first = read.first {
            SteelWhy(
                lead: String(localized: "Ce qui te fatigue le plus :"), word: first.label.lowercasedFirst + ".",
                reasons: read.map { ($0.label, [$0.intensity, $0.score.map { String(localized: "\(Int($0.rounded())) sur 100") }].compactMap(\.self).joined(separator: ", ")) }, size: 22
            )
            .padding(.top, 34)
        }
    }

    /// What was trained, as far back as asked.
    @ViewBuilder
    private var past: some View {
        let loads = store.track(.load, on: shown)
        if !loads.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SteelHead(title: String(localized: "Tes séances"), trailing: String(localized: "leur charge"))
                Text("L’effort compte toute ta journée, la charge seulement tes séances.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                SteelTimeline(points: loads, ink: .indigo, look: .bars, says: { "\(Int($0.rounded()))" }, chosen: Binding(get: { shown }, set: { turned = $0 }))
            }
        }
    }

    // MARK: - The week

    @ViewBuilder
    private func week(_ effort: V1EffortResponse) -> some View {
        let days = Array((effort.strainPerformance?.history ?? []).suffix(7))
        if days.count > 1 {
            VStack(alignment: .leading, spacing: 14) {
                SteelHead(title: String(localized: "Jour par jour"), trailing: String(localized: "conseillé en gris"))
                SteelBars(
                    values: days.map(\.strain), asked: days.map(\.high),
                    names: days.map { day in
                        TrainingDayId.date(day.date).map { $0.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: "") } ?? ""
                    },
                    ink: .indigo, shown: days.firstIndex { $0.date == effort.trainingDayId }, height: 90, choose: { turned = days[$0].date }
                )
            }
        }
    }

    // MARK: - Fitness

    @ViewBuilder
    private func fitness(_ effort: V1EffortResponse) -> some View {
        let points = effort.pmc
        if points.count > 7, let first = points.first, let last = points.last, let word = SteelFitness.word(points.map(\.ctl)) {
            VStack(alignment: .leading, spacing: 0) {
                SteelWhy(lead: String(localized: "Ta forme"), word: word, reasons: [
                    (String(localized: "Forme de fond : \(Int(last.ctl.rounded()))"), String(localized: "\(Int(first.ctl.rounded())) le \(SteelSeasonWords.day(TrainingDayId.date(first.date) ?? .now))")),
                    (String(localized: "Fatigue : \(Int(last.atl.rounded()))"), String(localized: "Tes sept derniers jours")),
                    (String(localized: "Fraîcheur : \(TrainingLoadReadout.signed(last.tsb))"), last.tsb >= 0 ? String(localized: "Tu as de la marge") : String(localized: "Tu portes de la fatigue")),
                ])
                SteelTwoLines(first: points.map(\.ctl), second: points.map(\.atl)).frame(height: 150).padding(.top, 14)
                SteelEnds(from: SteelBodyWords.shortDay(TrainingDayId.date(first.date) ?? .now), to: SteelBodyWords.shortDay(TrainingDayId.date(last.date) ?? .now)).padding(.top, 4)
                HStack(spacing: 20) {
                    key(String(localized: "Forme"), .sky)
                    key(String(localized: "Fatigue"), .flame)
                }
                .padding(.top, 12)
            }
        }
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
        SteelPairs {
            if store.adaptation?.trainingDayId == day, let index = store.adaptation?.index, let trend = store.adaptation?.trendLabel {
                SteelWideRule(name: String(localized: "Tu progresses"), value: "\(Int(index.rounded()))", note: trend == "—" ? String(localized: "sur 100") : trend.lowercasedFirst, place: min(1, max(0, index / 100)), usual: 0.6...1, ink: .moss)
            }
            if effort.load.acwr > 0 {
                let sweet = EffortReadout.rampSweetSpot
                SteelWideRule(
                    name: String(localized: "Montée"), value: EffortReadout.ramp(effort.load.acwr), note: ramp(effort.load.acwr),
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
