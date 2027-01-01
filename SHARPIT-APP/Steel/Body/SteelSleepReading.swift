import SwiftUI

// The night against the athlete's own months (SHARPIT ADR-254), in the app's words and drawings.

nonisolated extension V1SleepMeasure {
    var last: Double? { values.last ?? nil }

    enum Standing { case above, below, usual }

    /// Nil where the night has no value, or the past is too short to call anything usual.
    var standing: Standing? {
        guard let last, let usual else { return nil }
        return last > usual.high ? .above : last < usual.low ? .below : .usual
    }

    /// What `/api/v1/body/series` calls it; the heart has a page of its own, a debt only the month sent.
    var seriesName: String? {
        switch key {
        case .awake: "sleepAwakeMin"
        case .rem: "sleepRemMin"
        case .deep: "sleepDeepMin"
        case .bedtime: "sleepBedtimeMin"
        case .wake: "sleepWakeMin"
        case .hrv, .restingHr, .debt, .sleep, .stress, .steps, .unknown: nil
        }
    }

    /// The month as dated points, for a graph.
    func points(until day: String) -> [CorpsPoint] {
        guard let end = TrainingDayId.date(day) else { return [] }
        return values.enumerated().compactMap { index, value in
            value.flatMap { value in Calendar.current.date(byAdding: .day, value: index + 1 - values.count, to: end).map { CorpsPoint(date: $0, value: value) } }
        }
    }
}

nonisolated enum SteelSleepWords {
    static func name(_ key: V1SleepMeasure.Key) -> String {
        switch key {
        case .awake: String(localized: "Éveillé")
        case .hrv: String(localized: "Variabilité du cœur")
        case .restingHr: String(localized: "Cœur au repos")
        case .rem: String(localized: "Sommeil paradoxal")
        case .deep: String(localized: "Sommeil profond")
        case .bedtime: String(localized: "Coucher")
        case .wake: String(localized: "Réveil")
        case .debt: String(localized: "Sommeil en retard")
        case .sleep: String(localized: "Ta nuit")
        case .stress: String(localized: "Stress")
        case .steps: String(localized: "Tes pas")
        case .unknown: ""
        }
    }

    static func says(_ value: Double, _ key: V1SleepMeasure.Key) -> String {
        switch key {
        case .awake, .rem, .deep, .debt, .sleep, .unknown: SteelBodyWords.minutes(value)
        case .stress: String(localized: "\(Int(value.rounded())) sur 100")
        case .steps: EffortReadout.steps(value)
        case .hrv: "\(Int(value.rounded())) ms"
        case .restingHr: "\(Int(value.rounded())) bpm"
        // An evening is under zero.
        case .bedtime, .wake: SteelBodyWords.clock(value < 0 ? value + 1_440 : value)
        }
    }

    static func standing(_ measure: V1SleepMeasure) -> String? {
        guard let standing = measure.standing else { return nil }
        if measure.key == .debt { return standing == .above ? String(localized: "À rattraper") : String(localized: "Rien d’inquiétant") }
        return switch (standing, measure.key) {
        case (.usual, _): String(localized: "Comme d’habitude")
        case (.above, .hrv): String(localized: "Plus haute que d’habitude")
        case (.below, .hrv): String(localized: "Plus basse que d’habitude")
        case (.above, .restingHr): String(localized: "Plus haut que d’habitude")
        case (.below, .restingHr): String(localized: "Plus bas que d’habitude")
        case (.above, .sleep): String(localized: "Plus longue que d’habitude")
        case (.below, .sleep): String(localized: "Plus courte que d’habitude")
        case (.above, .bedtime), (.above, .wake): String(localized: "Plus tard que d’habitude")
        case (.below, .bedtime), (.below, .wake): String(localized: "Plus tôt que d’habitude")
        case (.above, _): String(localized: "Plus que d’habitude")
        case (.below, _): String(localized: "Moins que d’habitude")
        }
    }

    /// What a measure says of the night, in plain words: a figure nobody explains is not worth its place.
    static func meaning(_ measure: V1SleepMeasure) -> String {
        switch (measure.key, measure.standing) {
        case (.awake, .above): String(localized: "Plus de réveils, ou plus longs : ton sommeil a été coupé.")
        case (.awake, .below): String(localized: "Presque pas de réveils : ton sommeil s’est bien enchaîné.")
        case (.awake, _): String(localized: "Quelques réveils par nuit sont normaux, même ceux dont tu ne te souviens pas.")
        case (.hrv, .above): String(localized: "Bon signe : ton corps a bien récupéré.")
        case (.hrv, .below): String(localized: "Souvent un corps encore fatigué, par l’effort, le stress ou un repas tardif.")
        case (.hrv, _): String(localized: "Plus elle est haute pour toi, mieux ton corps récupère.")
        case (.restingHr, .above): String(localized: "Ton cœur est moins descendu : souvent la fatigue, la chaleur ou un repas tardif.")
        case (.restingHr, .below): String(localized: "Bon signe : ton cœur s’est bien reposé.")
        case (.restingHr, _): String(localized: "Plus il est bas pour toi, mieux ton cœur se repose.")
        case (.rem, .below): String(localized: "Moins de sommeil des rêves. Il vient surtout en fin de nuit : une nuit courte en coupe.")
        case (.rem, _): String(localized: "Le sommeil des rêves, celui qui repose la tête. Il vient surtout en fin de nuit.")
        case (.deep, .below): String(localized: "Moins de ce sommeil qui répare tes muscles. Il vient surtout en début de nuit.")
        case (.deep, _): String(localized: "Le sommeil qui répare tes muscles. Il vient surtout en début de nuit.")
        case (.bedtime, .above): String(localized: "Un coucher tardif raccourcit souvent la nuit.")
        case (.bedtime, _): String(localized: "Te coucher à heure fixe t’aide à mieux dormir.")
        case (.wake, .above): String(localized: "Une matinée longue rend souvent le coucher du soir plus tardif.")
        case (.wake, .below): String(localized: "Un réveil tôt coupe surtout le sommeil des rêves.")
        case (.wake, _): String(localized: "Te lever à heure fixe t’aide à mieux dormir.")
        case (.debt, .above): String(localized: "Ce qu’il te manque sur deux semaines. Quelques couchers plus tôt suffisent.")
        case (.debt, _): String(localized: "Ce qu’il te manque sur deux semaines : rien d’inquiétant.")
        case (.sleep, .below): String(localized: "Une nuit plus courte que les tiennes : c’est elle qui te manque le plus.")
        case (.sleep, _): String(localized: "Une nuit qui te ressemble.")
        case (.stress, .above): String(localized: "Une journée plus tendue que d’habitude, même hors du sport.")
        case (.stress, _): String(localized: "Ta journée, hors du sport.")
        case (.steps, _): String(localized: "Ce que tu as bougé, séances comprises.")
        case (.unknown, _): ""
        }
    }

    /// How long it was, then how broken: « Assez longue, mais » « agitée. »
    static func night(_ sleep: V1SleepResponse) -> (lead: String, word: String) {
        let plain = (lead: "", word: (SteelBodyWords.night(sleep) ?? String(localized: "ta nuit.")).capitalizedStart)
        let isRestless = (sleep.stages.awakeMin ?? 0) >= 30 && sleep.reading?.measure(.awake)?.standing == .above
        guard isRestless, let delta = sleep.targetDeltaMin else { return plain }
        return (delta >= -30 ? String(localized: "Assez longue, mais") : String(localized: "Courte et"), String(localized: "agitée."))
    }

    static func name(_ key: V1SleepWeight.Key) -> (emoji: String, name: String) {
        switch key {
        case .beforeMidnight: ("🌙", String(localized: "Avant minuit"))
        case .mobility: ("🧘", String(localized: "Mobilité"))
        case .strength: ("🏋️", String(localized: "Renfo"))
        case .cardio: ("🏃", String(localized: "Cardio"))
        case .lateSport: ("🌆", String(localized: "Sport après 18 h"))
        case .unknown: ("", "")
        }
    }

    /// « + 1 h 04 », « − 26 min ».
    static func gained(_ minutes: Double) -> String {
        let size = SteelBodyWords.minutes(abs(minutes))
        return minutes == 0 ? size : (minutes > 0 ? "+ " : "− ") + size
    }

    /// The one that holds, in a sentence.
    static func sure(_ weight: V1SleepWeight) -> String {
        let size = SteelBodyWords.minutes(abs(weight.minutes)), isMore = weight.minutes > 0
        return switch weight.key {
        case .beforeMidnight: isMore ? String(localized: "Couché avant minuit, tu dors \(size) de plus.") : String(localized: "Couché avant minuit, tu dors \(size) de moins.")
        case .mobility: isMore ? String(localized: "Après ta mobilité, tu dors \(size) de plus.") : String(localized: "Après ta mobilité, tu dors \(size) de moins.")
        case .strength: isMore ? String(localized: "Après du renfo, tu dors \(size) de plus.") : String(localized: "Après du renfo, tu dors \(size) de moins.")
        case .cardio: isMore ? String(localized: "Après du cardio, tu dors \(size) de plus.") : String(localized: "Après du cardio, tu dors \(size) de moins.")
        case .lateSport: isMore ? String(localized: "Après du sport le soir, tu dors \(size) de plus.") : String(localized: "Après du sport le soir, tu dors \(size) de moins.")
        case .unknown: ""
        }
    }
}

// MARK: - Tonight

/// Tonight on one line: slowing down, then the night, its hours under it.
struct SteelEvening: View {
    let windDown: Double
    let bed: Double
    let asleep: Double

    var body: some View {
        let calm = (bed - windDown + 1_440).truncatingRemainder(dividingBy: 1_440)
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            GeometryReader { proxy in
                let slow = proxy.size.width * calm / (calm + asleep)
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 5).fill(LinearGradient(colors: [SteelInk.sky.color.opacity(0.12), SteelInk.sky.color], startPoint: .leading, endPoint: .trailing)).frame(width: max(0, slow - 3))
                    // Deeper towards the middle of the night, warm where the day comes.
                    RoundedRectangle(cornerRadius: 5).fill(LinearGradient(stops: [
                        .init(color: SteelInk.sky.color.mix(with: .white, by: 0.1), location: 0), .init(color: SteelInk.sky.color.mix(with: SteelInk.indigo.color, by: 0.25).mix(with: .black, by: 0.12), location: 0.45),
                        .init(color: SteelInk.sky.color, location: 0.82), .init(color: SteelInk.flame.color.mix(with: .white, by: 0.35), location: 1),
                    ], startPoint: .leading, endPoint: .trailing))
                    .shadow(color: SteelInk.sky.color.opacity(0.35), radius: 7, y: 3)
                }
            }
            .frame(height: 14)
            .steelTraced()
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 20) {
                hour(windDown, String(localized: "ralentis"))
                hour(bed, String(localized: "au lit"))
                Spacer(minLength: 0)
                hour(bed + asleep, String(localized: "debout, \(SteelBodyWords.minutes(asleep)) de sommeil"), isLast: true)
            }
        }
    }

    private func hour(_ minutes: Double, _ name: String, isLast: Bool = false) -> some View {
        VStack(alignment: isLast ? .trailing : .leading, spacing: 1) {
            Text(SteelBodyWords.clock(minutes)).font(SteelType.font(14, weight: .semibold))
            Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate).multilineTextAlignment(isLast ? .trailing : .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Against what is usual

nonisolated extension V1SleepMeasure {
    /// Out of what is usual, either way; a debt only when it grows.
    var isApart: Bool { standing == .above || (standing == .below && key != .debt) }

    /// From 0 to 1, where the night and its usual range stand between the ends of the month.
    var rail: (place: Double, usual: ClosedRange<Double>)? {
        guard let last, let usual else { return nil }
        let known = values.compactMap(\.self) + [usual.low, usual.high]
        guard let low = known.min(), let high = known.max(), high > low else { return nil }
        func at(_ value: Double) -> Double { (value - low) / (high - low) }
        return (at(last), at(usual.low)...at(usual.high))
    }
}

/// What the night has of its own, large and explained; then the rest, small, each on its rule. Eight lines of one size
/// said nothing of what mattered (the athlete, 2027-01-01).
struct SteelSleepAgainst: View {
    let measures: [V1SleepMeasure]
    let open: (V1SleepMeasure) -> Void

    var body: some View {
        let apart = measures.filter(\.isApart), calm = measures.filter { !$0.isApart && $0.last != nil }
        VStack(alignment: .leading, spacing: 0) {
            Text(said(apart.count)).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
            ForEach(apart) { measure in
                Button { open(measure) } label: { SteelSleepStandout(measure: measure) }.buttonStyle(.sharpitPressable).padding(.top, SharpitSpacing.lg)
            }
            if !calm.isEmpty {
                if !apart.isEmpty { Text("Le reste est dans tes habitudes").font(SteelType.font(16, weight: .medium)).padding(.top, SharpitSpacing.xl) }
                SteelGauges {
                    ForEach(calm) { measure in Button { open(measure) } label: { SteelSleepGauge(measure: measure) }.buttonStyle(.sharpitPressable) }
                }
                .padding(.top, SharpitSpacing.md)
            }
        }
    }

    private func said(_ count: Int) -> String {
        guard measures.contains(where: { $0.key != .debt && $0.usual != nil }) else { return String(localized: "Encore quelques nuits et je connaîtrai tes habitudes.") }
        return switch count {
        case 0: String(localized: "Rien d’inhabituel cette nuit.")
        case 1: String(localized: "Une chose sort de l’ordinaire cette nuit.")
        default: String(localized: "\(count) choses sortent de l’ordinaire cette nuit.")
        }
    }
}

/// One measure out of the ordinary: what it is, what it means, and its month.
struct SteelSleepStandout: View {
    let measure: V1SleepMeasure
    /// Off where nothing opens behind it.
    var opens = true

    var body: some View {
        SteelStandout(
            name: SteelSleepWords.name(measure.key), value: measure.last.map { SteelSleepWords.says($0, measure.key) } ?? "—",
            word: SteelSleepWords.standing(measure)?.lowercasedFirst ?? "", meaning: SteelSleepWords.meaning(measure),
            trace: SteelGrooved(days: measure.values, usual: measure.usual.map { $0.low...$0.high }),
            usual: measure.key == .debt ? nil : measure.usual.map { (SteelSleepWords.says($0.low, measure.key), SteelSleepWords.says($0.high, measure.key)) },
            span: measure.usual == nil ? nil : String(localized: "1 mois"), opens: opens
        )
    }
}

/// One measure as it usually is: its figure, and where it stands in its groove.
struct SteelSleepGauge: View {
    let measure: V1SleepMeasure
    /// Under the rule, where the page does not say it for all of them.
    var note: String?
    var ink = SteelInk.sky
    var opens = true

    var body: some View {
        SteelGauged(
            name: SteelSleepWords.name(measure.key), value: measure.last.map { SteelSleepWords.says($0, measure.key) } ?? "—", note: note,
            place: measure.rail?.place, usual: measure.rail?.usual, ink: ink, opens: opens
        )
        .accessibilityValue(SteelSleepWords.standing(measure) ?? "")
    }
}

/// A figure and its groove: the lane that is usual, or right, and the bead where it stands.
struct SteelGauged: View {
    let name: String
    let value: String
    var note: String?
    /// From 0 to 1 along the groove; nil leaves it empty.
    let place: Double?
    let usual: ClosedRange<Double>?
    var ink = SteelInk.sky
    var opens = false
    /// Its note takes the colour of what is apart.
    var isApart = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(name).font(SteelType.font(14)).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.8)
                if opens { Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true) }
            }
            Text(value).font(SteelType.font(19, weight: .semibold)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 1)
            if let usual {
                SteelPlaced(place: place, usual: usual, ink: ink).padding(.top, SharpitSpacing.xs)
            }
            if let note { Text(note).font(SteelType.font(12, weight: isApart ? .semibold : .regular, relativeTo: .footnote)).foregroundStyle(isApart ? SteelChapterWords.ink(isDark: colorScheme == .dark) : SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, usual == nil ? 1 : 5) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// Where a value stands in its groove, the usual part of it darker.
struct SteelPlaced: View {
    /// From 0 to 1; nil leaves it empty.
    let place: Double?
    let usual: ClosedRange<Double>
    let ink: SteelInk

    var body: some View {
        SteelLitCanvas { context, size in draw(in: context, size: size) }.frame(height: 12).accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let middle = size.height / 2
        func groove(_ from: CGFloat, _ to: CGFloat, _ dark: Double, _ pale: Double) {
            let bed = CGRect(x: from, y: middle - 3, width: max(6, to - from), height: 6)
            context.fill(Path(roundedRect: bed, cornerRadius: 3), with: .linearGradient(
                Gradient(colors: [SharpitColor.slate.opacity(dark), SharpitColor.slate.opacity(pale)]), startPoint: CGPoint(x: 0, y: bed.minY), endPoint: CGPoint(x: 0, y: bed.maxY)
            ))
        }
        groove(0, size.width, 0.1, 0.16)
        groove(size.width * usual.lowerBound, size.width * usual.upperBound, 0.3, 0.5)
        guard let place else { return }
        let x = 6 + (size.width - 12) * min(1, max(0, place))
        func disc(_ radius: CGFloat) -> CGRect { CGRect(x: x - radius, y: middle - radius, width: 2 * radius, height: 2 * radius) }
        context.fill(Path(ellipseIn: disc(7.5)), with: .color(SharpitColor.card))
        context.fillLit(disc(5.5), radius: 5.5, ink: ink)
    }
}

/// Gauges two by two, one under the other at the largest text sizes.
struct SteelGauges<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 22) { content }
    }
}

/// One measure of the nights through time, as far back as the server keeps it.
struct SteelSleepMeasurePage: View {
    let store: SteelBodyStore
    let measure: V1SleepMeasure
    let day: String
    /// How much the bedtime moves over two weeks, on its own page.
    var swing: Double?
    @State private var points: [CorpsPoint] = []

    /// « 23 h 53, comme d’habitude. »
    private var said: String {
        let facts = [measure.last.map { SteelSleepWords.says($0, measure.key) }, SteelSleepWords.standing(measure)?.lowercasedFirst].compactMap(\.self)
        return facts.isEmpty ? SteelSleepWords.name(measure.key) : facts.joined(separator: ", ") + "."
    }

    var body: some View {
        SteelLeaf(small: SteelSleepWords.name(measure.key)) {
            SteelSentence(said, size: 26).padding(.top, SharpitSpacing.xs)
            SteelTimeline(points: points.isEmpty ? measure.points(until: day) : points, ink: .sky, floor: 5, says: { SteelSleepWords.says($0, measure.key) }).padding(.top, SharpitSpacing.lg)
            Text(SteelSleepWords.meaning(measure)).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
            if let swing {
                Text(swing <= 43 ? String(localized: "Régulier à ± \(SteelBodyWords.minutes(swing)) sur deux semaines.") : String(localized: "Il bouge de ± \(SteelBodyWords.minutes(swing)) sur deux semaines, c’est beaucoup."))
                    .font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm)
            }
            if let usual = measure.usual {
                Text(measure.key == .debt
                    ? String(localized: "Ce qu’il te manque sur tes quatorze dernières nuits. Au-dessus de \(SteelBodyWords.minutes(usual.high)), essaie d’en rattraper.")
                    : String(localized: "D’habitude, entre \(SteelSleepWords.says(usual.low, measure.key)) et \(SteelSleepWords.says(usual.high, measure.key)) : huit de tes nuits sur dix, sur trois mois."))
                    .font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm)
            }
        }
        .task { if let name = measure.seriesName, let read = await store.year(of: name) { withAnimation(.smooth) { points = read } } }
    }
}

// MARK: - What weighs on it

/// What goes with a longer or a shorter night: bars poured from one line down the middle.
struct SteelSleepWeights: View {
    let weights: [V1SleepWeight]

    var body: some View {
        let sure = weights.filter(\.isSure), open = weights.filter { !$0.isSure }
        VStack(alignment: .leading, spacing: 0) {
            Text(sure.first.map(SteelSleepWords.sure) ?? String(localized: "Rien ne ressort encore de tes nuits."))
                .font(SteelType.font(16, weight: .medium)).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xs)
            if !sure.isEmpty { VStack(spacing: 0) { ForEach(sure) { line($0) } }.padding(.top, SharpitSpacing.xs) }
            if !open.isEmpty {
                Text("Pas encore sûr, à confirmer avec d’autres nuits").font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
                VStack(spacing: 0) { ForEach(open) { line($0) } }
            }
        }
    }

    private var most: Double { max(30, weights.map { abs($0.minutes) }.max() ?? 0) }

    private func line(_ weight: V1SleepWeight) -> some View {
        let said = SteelSleepWords.name(weight.key)
        return SteelBeside(spacing: 6) {
            HStack(spacing: 6) {
                Text(said.emoji).font(SteelType.font(19)).frame(width: 28, alignment: .leading).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(said.name).font(SteelType.font(14, weight: .medium))
                    Text(weight.nights == 1 ? String(localized: "1 nuit") : String(localized: "\(weight.nights) nuits")).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                SteelSwing(value: weight.minutes, most: most, isSure: weight.isSure, up: .sky).frame(width: 132, height: 60)
                Text(SteelSleepWords.gained(weight.minutes)).font(SteelType.font(14, weight: weight.isSure ? .semibold : .medium)).foregroundStyle(weight.isSure ? SharpitColor.foreground : SharpitColor.slate)
                    .lineLimit(1).frame(minWidth: 64, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// More or less than without, poured from a line down the middle: it glows once it is sure.
struct SteelSwing: View {
    let value: Double
    let most: Double
    let isSure: Bool
    let up: SteelInk

    var body: some View {
        SteelLitCanvas { context, size in
            let middle = size.width / 2, wide = max(2, middle * min(1, abs(value) / max(most, .ulpOfOne)))
            context.fill(Path(CGRect(x: middle - 0.5, y: 0, width: 1, height: size.height)), with: .color(SharpitColor.slate.opacity(0.4)))
            let block = CGRect(x: value >= 0 ? middle : middle - wide, y: size.height / 2 - 7, width: wide, height: 14)
            context.fillLit(block, radius: min(5, wide / 2), ink: value >= 0 ? up : .flame, opacity: isSure ? 1 : 0.42, glows: isSure)
        }
        .accessibilityHidden(true)
    }
}
