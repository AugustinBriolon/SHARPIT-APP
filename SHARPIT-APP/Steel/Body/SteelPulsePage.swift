import SwiftUI

/// The heart: its beat at rest, read in its own unit, then its variability and the breath of its nights (`docs/adr/0124`). The page beats at the athlete's rate, then counts what ten seconds
/// hold and what a night costs (mock-up chosen by the athlete, 2027-01-01, `docs/adr/0122`).
struct SteelPulsePage: View {
    let store: SteelBodyStore
    @State private var bedtimes: [CorpsPoint] = []
    /// Half a year: a heart changes over a season, not over a week.
    @State private var reach = SteelSpan.half

    private var marker: V1HealthMarker? { store.marker(.restingHr) }

    var body: some View {
        SteelLeaf(small: String(localized: "Ton cœur"), sky: .rose) {
            if let marker {
                let year = SteelStrays.pulse(store.track(.pulse, on: TrainingDayId.today())), slowest = SteelResting.slowest(year, than: marker.value)
                SteelHeartbeat(bpm: marker.value)
                seconds(marker, slowest)
                nights(SteelResting.nights(pulse: year, sleep: store.track(.sleep, on: TrainingDayId.today()), bedtimes: bedtimes))
                past(year, marker.value, slowest)
                Text(SanteReadout.explanation(.restingHr)).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
                if let norm = marker.norm { Text(verbatim: "\(norm.label). \(norm.reference)").font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm) }
            } else {
                SteelSentence(String(localized: "Ton pouls au repos n’est pas encore mesuré."), size: 26).padding(.top, SharpitSpacing.xs)
            }
            month(.hrv, String(localized: "Ta variabilité"), ink: .moss, meaning: String(localized: "Le temps entre deux battements varie un peu, et c’est bon signe. Sous ta bande plusieurs jours de suite, tu récupères souvent moins bien."))
            month(.respiration, String(localized: "Ta respiration, la nuit"), ink: .sky, meaning: String(localized: "Une hausse inhabituelle accompagne parfois une infection. Seule, elle ne prouve rien."))
        }
        .task {
            if let kept = await SharpitLastAnswer.recalled({ await store.year(of: "sleepBedtimeMin") }) ?? nil { bedtimes = kept }
            if let read = await SharpitLastAnswer.keeping({ await store.year(of: "sleepBedtimeMin") }) { withAnimation(.smooth) { bedtimes = read } }
        }
    }

    // MARK: - What goes with it

    @ViewBuilder
    private func month(_ key: V1HealthMarker.Key, _ title: String, ink: SteelInk, meaning: String) -> some View {
        if let marker = store.marker(key) {
            let floor = SteelMarkerWords.floor(key), days = SteelFactor(days: marker.series, last: 30, floor: floor)?.values ?? [], usual = SteelUsual.range(days.compactMap(\.self), floor: floor)
            let digits = key == .respiration ? 1 : 0, unit = key == .hrv ? " ms" : ""
            SteelPart(title: title) {
                SteelStrip(
                    value: SteelHealthWords.says(marker), word: [key == .respiration ? String(localized: "par minute") : nil, SteelHealthWords.moved(marker)].compactMap(\.self).joined(separator: ", "),
                    trace: SteelGrooved(days: days, usual: usual, ink: ink), usual: usual.map { String(localized: "\(SteelBodyWords.number($0.lowerBound, digits: digits)) à \(SteelBodyWords.number($0.upperBound, digits: digits))") + unit },
                    span: String(localized: "1 mois"), meaning: meaning
                )
            }
        }
    }

    // MARK: - Ten seconds

    private func seconds(_ marker: V1HealthMarker, _ slowest: SteelResting.Month?) -> some View {
        SteelPart(title: String(localized: "En dix secondes")) {
            lane(String(localized: "Toi"), marker.value, ink: SteelInk.rose.color)
            if let slowest { lane(String(localized: "Toi, en \(slowest.name)"), slowest.bpm, ink: SteelInk.rose.color.opacity(0.55)) }
            if let average = marker.norm?.average {
                lane(store.sex == .female ? String(localized: "Une femme de ton âge") : String(localized: "Un homme de ton âge"), average, ink: SharpitColor.slate)
                if marker.value < average - 5 { Text("Chez un sportif d’endurance, c’est souvent le signe d’un cœur entraîné.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm) }
            }
        }
    }

    private func lane(_ name: String, _ bpm: Double, ink: Color) -> some View {
        SteelBeside(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(SteelType.font(14, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                Text("\(Int(bpm.rounded())) par minute").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            }
            .frame(width: 112, alignment: .leading)
            HStack(spacing: 12) {
                Canvas { context, size in context.stroke(SteelResting.trace(bpm: bpm, until: 10 - 30 / bpm, in: size), with: .color(ink), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round)) }
                    .frame(height: 44).steelTraced(duration: 1).accessibilityHidden(true)
                Text(verbatim: "\(SteelResting.count(bpm))").font(SteelType.font(19, weight: .semibold)).frame(width: 30, alignment: .trailing)
            }
        }
        .padding(.top, SharpitSpacing.sm)
        .accessibilityElement(children: .combine)
    }

    // MARK: - What a night costs

    @ViewBuilder
    private func nights(_ nights: [SteelResting.Night]) -> some View {
        if !nights.isEmpty {
            SteelPart(title: String(localized: "Après tes nuits")) {
                Text("Sur huit heures de repos, cent battements par point. Un lien vu dans tes matins, pas une cause prouvée.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
                ForEach(nights) { night in
                    let ink = night.beats > 0 ? SteelInk.flame : .moss
                    HStack(spacing: 10) {
                        Text(night.kind.emoji).font(SteelType.font(19)).frame(width: 30).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(night.kind.name).font(SteelType.font(16, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                            Text("d’après \(night.mornings) matins").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                            HStack(spacing: 5) { ForEach(0..<min(18, abs(night.beats) / 100), id: \.self) { _ in Circle().fill(ink.color).frame(width: 9, height: 9).shadow(color: ink.color.opacity(0.45), radius: 3, y: 1) } }.padding(.top, SharpitSpacing.xxs).accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(verbatim: (night.beats > 0 ? "+ " : "− ") + abs(night.beats).formatted(.number.locale(AppLanguage.locale))).font(SteelType.font(19, weight: .semibold))
                            Text("battements").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                        }
                        .fixedSize()
                    }
                    .padding(.top, SharpitSpacing.md)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: - Through time

    private func past(_ year: [CorpsPoint], _ now: Double, _ slowest: SteelResting.Month?) -> some View {
        SteelPart(title: slowest.map { String(localized: "Il s’est accéléré depuis \($0.name)") } ?? String(localized: "Dans le temps")) {
            if let slowest { Text("\(Int(slowest.bpm.rounded())) en \(slowest.name), \(Int(now.rounded())) aujourd’hui.").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xxs) }
            SteelTimeline(points: year, ink: .rose, look: .bars, isLit: true, foot: (year.map(\.value).min() ?? 40) - 3, says: { "\(Int($0.rounded())) bpm" }, reach: $reach).padding(.top, SharpitSpacing.sm)
        }
    }
}

nonisolated enum SteelResting {
    /// One beat, in seconds around its peak and in shares of the height: a drawing of a heartbeat, never the athlete's own.
    private static let beat: [(at: Double, rise: Double)] = [(-0.19, 0), (-0.14, 0.09), (-0.095, 0), (-0.033, 0), (-0.017, -0.10), (0, 0.54), (0.021, -0.22), (0.04, 0), (0.124, 0), (0.19, 0.17), (0.27, 0)]
    private static let level = 0.62

    /// Ten seconds of it, or `span`, ending `moment` seconds after a beat zero, the beats as far apart as they are.
    static func trace(bpm: Double, until moment: Double, over span: Double = 10, in size: CGSize) -> Path {
        var path = Path()
        guard bpm > 20, size.width > 0 else { return path }
        let period: Double = 60 / bpm, from: Double = moment - span, base: CGFloat = size.height * level
        let first = Int(((from - 0.27) / period).rounded(.up)), last = Int(((moment + 0.19) / period).rounded(.down))
        // A beat half in goes on past the edge: it slides in rather than appear whole.
        path.move(to: CGPoint(x: min(0, size.width * (Double(first) * period - 0.19 - from) / span), y: base))
        var end = size.width
        for index in first...max(first, last) {
            for step in beat {
                let time: Double = Double(index) * period + step.at - from
                let place = CGPoint(x: size.width * time / span, y: base - size.height * step.rise)
                path.addLine(to: place)
                end = max(end, place.x)
            }
        }
        path.addLine(to: CGPoint(x: end, y: base))
        return path
    }

    /// How much of the strip's first beat has left the page at a moment, in seconds: a beat comes in as the figure swells.
    static func gone(_ moment: Double, bpm: Double) -> Double {
        let period = 60 / bpm, left = (moment - 10).truncatingRemainder(dividingBy: period)
        return left < 0 ? left + period : left
    }

    /// Whole beats in ten seconds.
    static func count(_ bpm: Double) -> Int { Int((bpm / 6).rounded()) }

    struct Month: Equatable {
        let name: String
        let bpm: Double
    }

    /// The month the heart was slowest, when it was at least two beats under today's.
    static func slowest(_ points: [CorpsPoint], than now: Double, calendar: Calendar = .current) -> Month? {
        let months = Dictionary(grouping: points) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }.filter { $0.value.count >= 15 }
        guard let low = months.map({ (start: $0.key, bpm: $0.value.map(\.value).reduce(0, +) / Double($0.value.count)) }).min(by: { $0.bpm < $1.bpm }), now.rounded() - low.bpm.rounded() >= 2 else { return nil }
        return Month(name: low.start.formatted(.dateTime.month(.wide).locale(AppLanguage.locale)), bpm: low.bpm)
    }

    struct Night: Identifiable, Equatable {
        enum Kind: CaseIterable { case short, long, early
            var emoji: String { switch self { case .short: "🌙"; case .long: "😴"; case .early: "🛏️" } }
            var name: String {
                switch self {
                case .short: String(localized: "Nuit de moins de 6 h 30")
                case .long: String(localized: "Nuit de 8 h ou plus")
                case .early: String(localized: "Couché avant minuit")
                }
            }
        }

        let kind: Kind
        /// Over eight hours at rest, to the hundred; under zero, beats spared.
        let beats: Int
        let mornings: Int
        var id: Kind { kind }
    }

    /// Each kind of night against the mornings around it: only what holds on fifteen of them, and past twice its own error.
    static func nights(pulse: [CorpsPoint], sleep: [CorpsPoint], bedtimes: [CorpsPoint], calendar: Calendar = .current) -> [Night] {
        func byDay(_ points: [CorpsPoint]) -> [Date: Double] { Dictionary(points.map { (calendar.startOfDay(for: $0.date), $0.value) }, uniquingKeysWith: { $1 }) }
        let slept = byDay(sleep), bed = byDay(bedtimes), values = pulse.map(\.value)
        let gaps = pulse.enumerated().map { index, point in
            let around = values[max(0, index - 14)...min(values.count - 1, index + 14)]
            return (day: calendar.startOfDay(for: point.date), gap: point.value - around.reduce(0, +) / Double(around.count))
        }
        return Night.Kind.allCases.compactMap { kind in
            let held = gaps.filter { one in
                switch kind {
                case .short: slept[one.day].map { $0 < 390 } ?? false
                case .long: slept[one.day].map { $0 >= 480 } ?? false
                // An evening is under zero.
                case .early: bed[one.day].map { $0 < 0 } ?? false
                }
            }.map(\.gap)
            guard held.count >= 15 else { return nil }
            let mean = held.reduce(0, +) / Double(held.count), spread = (held.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(held.count - 1)).squareRoot()
            let beats = Int((mean * 480 / 100).rounded()) * 100
            return beats != 0 && abs(mean) >= 2 * spread / Double(held.count).squareRoot() ? Night(kind: kind, beats: beats, mornings: held.count) : nil
        }
    }
}

/// The heart beating across the page at its real rate, and its figure with it.
private struct SteelHeartbeat: View {
    let bpm: Double
    @State private var start = Date.now
    @State private var isVisible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || !isVisible || scenePhase != .active)) { time in
            let moment = reduceMotion ? 10 - 30 / bpm : time.date.timeIntervalSince(start) + 10
            VStack(spacing: 0) {
                trace(moment).frame(height: 150).padding(.horizontal, -SharpitSpacing.lg)
                Text(verbatim: "\(Int(bpm.rounded()))").font(SteelType.fixed(84, weight: .semibold)).tracking(-3.5).monospacedDigit()
                    .scaleEffect(reduceMotion ? 1 : 1 + 0.035 * exp(-7 * moment.truncatingRemainder(dividingBy: 60 / bpm)))
                Text("battements par minute").font(SteelType.font(16)).foregroundStyle(SharpitColor.slate)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, SharpitSpacing.sm)
        .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
        .accessibilityElement()
        .accessibilityLabel(SteelMarkerWords.name(.restingHr))
        .accessibilityValue(String(localized: "\(Int(bpm.rounded())) battements par minute"))
        let every = (60 / bpm).formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale))
        Text(reduceMotion ? String(localized: "Un battement toutes les \(every) seconde.") : String(localized: "La page bat à ton rythme, un battement toutes les \(every) seconde."))
            .font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 300).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.sm)
    }

    /// Every beat is the same: one more than the page holds is drawn once, and slid. Drawn again at each frame, its glow kept
    /// the phone busy for as long as the page was open.
    private func trace(_ moment: Double) -> some View {
        let ink = SteelInk.rose.color, near = colorScheme == .dark ? ink.mix(with: .white, by: 0.25) : ink, period = 60 / bpm
        return LinearGradient(stops: [.init(color: ink.opacity(0), location: 0), .init(color: ink.opacity(0.55), location: 0.3), .init(color: near, location: 1)], startPoint: .leading, endPoint: .trailing)
            .mask {
                GeometryReader { proxy in
                    SteelBeats(bpm: bpm).equatable()
                        .frame(width: proxy.size.width * (1 + period / 10))
                        .offset(x: -proxy.size.width * SteelResting.gone(moment, bpm: bpm) / 10)
                }
            }
    }
}

/// Ten seconds of beats and one more, for `SteelHeartbeat` to slide.
private struct SteelBeats: View, Equatable {
    let bpm: Double

    var body: some View {
        Canvas { context, size in
            let span = 10 + 60 / bpm
            context.addFilter(.shadow(color: .black.opacity(0.6), radius: 9, y: 2))
            context.stroke(SteelResting.trace(bpm: bpm, until: span, over: span, in: size), with: .color(.black), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
    }
}
