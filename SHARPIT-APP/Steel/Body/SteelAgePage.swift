import SwiftUI

/// The age of the body counted as a tree's: a ring a year, those it was spared dotted around it, who spared them, and the
/// reading that is growing too old (mock-up chosen by the athlete, 2027-01-01, `docs/adr/0122`).
struct SteelAgePage: View {
    let store: SteelBodyStore

    @State private var isImporting = false
    @State private var isAsking = false

    var body: some View {
        SteelLeaf(small: String(localized: "Âge du corps"), sky: .moss) {
            if let age = store.overview?.synthesis.biologicalAge {
                let years = Int(age.years.rounded()), civil = age.chronologicalYears.map { Int($0.rounded()) } ?? years
                SteelRings(years: years, civil: civil)
                VStack(spacing: SharpitSpacing.xxs) {
                    SteelSentence(years == civil ? String(localized: "\(years) anneaux, comme toi.") : String(localized: "\(years) anneaux, pas \(civil)."), size: 26)
                    Text(SteelRing.said(years: years, civil: civil, band: age.confidenceBand)).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.xs)
                let parts = (age.contributions ?? []).filter { Self.name($0.key) != nil && abs($0.years) >= 0.1 }.sorted { abs($0.years) > abs($1.years) }
                group(String(localized: "Qui te les épargne"), parts.filter { $0.years < 0 })
                group(String(localized: "Qui t’en ajoute"), parts.filter { $0.years > 0 })
                ageing(age)
                surer(age)
                past
                Text("Une estimation pour suivre ta tendance, pas un diagnostic.").font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xl)
            } else {
                SteelSentence(BiologicalAgeReadout.requirements, size: 19).padding(.top, SharpitSpacing.xs)
            }
        }
        .steelSheet(isPresented: $isImporting) { SteelBloodImportPage(store: store) }
    }

    /// « 2 de moins que toi ».
    static func gap(_ age: V1BiologicalAge) -> String? {
        age.chronologicalYears.map { civil in
            switch Int(civil.rounded()) - Int(age.years.rounded()) {
            case 0: String(localized: "comme toi")
            case let less where less > 0: String(localized: "\(less) de moins que toi")
            case let more: String(localized: "\(-more) de plus que toi")
            }
        }
    }

    /// The iPhone writes the age down day by day: drawn once it has moved.
    @ViewBuilder
    private var past: some View {
        let ages = store.track(.age, on: TrainingDayId.today())
        if Set(ages.map { $0.value.rounded() }).count > 1 {
            SteelPart(title: String(localized: "Dans le temps")) { SteelTimeline(points: ages, ink: .moss, says: { String(localized: "\(Int($0.rounded())) ans") }).padding(.top, SharpitSpacing.sm) }
        }
    }

    /// Nil for an input this app does not know yet.
    static func name(_ key: String) -> String? {
        switch key {
        case "restingHr": String(localized: "Ton pouls au repos")
        case "vo2max": String(localized: "Ton souffle")
        case "phenoAge": String(localized: "Ton sang")
        default: nil
        }
    }

    /// On a rule twelve years wide, the athlete's own age in the middle.
    static func share(_ years: Double, civil: Double) -> Double { min(0.98, max(0.02, 0.5 + (years - civil) / 12)) }

    // MARK: - Who spares them

    @ViewBuilder
    private func group(_ title: String, _ parts: [V1BiologicalAge.Contribution]) -> some View {
        if !parts.isEmpty {
            SteelPart(title: title) {
                ForEach(parts, id: \.key) { part in
                    HStack(spacing: 14) {
                        SteelRingSign(years: abs(part.years), ink: part.years < 0 ? .moss : .flame).frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Self.name(part.key) ?? "").font(SteelType.font(16, weight: .medium))
                            if let note = SteelRing.note(part, isWoman: store.sex == .female) { Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(SteelRing.count(abs(part.years))).font(SteelType.font(19, weight: .semibold)).fixedSize()
                    }
                    .padding(.top, SharpitSpacing.sm)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: - The reading that ages

    /// Its last month only: before, there is nothing to do.
    @ViewBuilder
    private func ageing(_ age: V1BiologicalAge) -> some View {
        if let breath = age.contributions?.first(where: { $0.key == "vo2max" }), let read = breath.asOf.flatMap({ try? Date.fromAPI($0) }), let end = breath.usableUntil.flatMap({ try? Date.fromAPI($0) }), let left = SteelRing.daysLeft(until: end), left <= 28 {
            SteelPart(title: String(localized: "Le prochain anneau attend une mesure")) {
                Text("Ta mesure de souffle date du \(SteelSeasonWords.day(read)). Après le \(SteelSeasonWords.day(end)), elle sera trop vieille et je ne pourrai plus compter.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
                SteelWeeks(from: read, to: end).frame(height: 24).padding(.top, SharpitSpacing.sm)
                HStack {
                    Text(SteelBodyWords.shortDay(read)).foregroundStyle(SharpitColor.slate)
                    Spacer(minLength: 8)
                    Text(left == 0 ? String(localized: "dernier jour") : left == 1 ? String(localized: "plus qu’un jour") : String(localized: "plus que \(left) jours")).fontWeight(.semibold)
                }
                .font(SteelType.caption).padding(.top, SharpitSpacing.xs)
            }
        }
    }

    // MARK: - Surer

    @ViewBuilder
    private func surer(_ age: V1BiologicalAge) -> some View {
        if let missing = age.missingBloodMarkers, !missing.isEmpty {
            SteelPart(title: String(localized: "Compter plus juste")) {
                Text("Une prise de sang lirait tes anneaux de l’intérieur.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
                SteelWordFlow(gap: 10) {
                    GlassWord(String(localized: "Quoi demander au labo"), size: 16) { isAsking = true }
                        .steelPopover(isPresented: $isAsking, width: 300) {
                            Text(BiologicalAgeReadout.markerLabels(missing).formatted(.list(type: .and).locale(AppLanguage.locale))).font(SteelType.font(16)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(20)
                        }
                    GlassWord(String(localized: "Importer"), size: 16) { isImporting = true }
                }
                .padding(.top, SharpitSpacing.sm)
            }
        }
    }
}

nonisolated enum SteelRing {
    /// The years held in the heartwood, whole decades: past thirty-four rings, one a year would be a blur.
    static func heart(years: Int, civil: Int) -> Int {
        let all = max(years, civil)
        return all <= 34 ? 0 : min((all - 21) / 10, years / 10) * 10
    }

    /// How far each ring drawn stands from the trunk's middle, the heart's decades closer than the years after them.
    static func radii(years: Int, civil: Int, from inner: Double, to outer: Double) -> [(ring: Int, radius: Double)] {
        let all = max(1, years, civil), heart = heart(years: years, civil: civil), core = Double(heart / 10) * 6
        let step = (outer - inner - core) / Double(max(1, all - heart))
        return (1...all).filter { $0 > heart || $0 % 10 == 0 }.map { ($0, inner + ($0 <= heart ? Double($0 / 10) * 6 : core + step * Double($0 - heart))) }
    }

    /// How far the slow swell pushes a point of the trunk: it runs outward, and so gently that two rings never meet.
    static func swell(radius: Double, turn: Double, moment: Double) -> Double {
        let reach = radius / 157
        return reach * (2.2 * sin(3 * turn + radius * 0.06 - moment * 0.8) + 1.4 * sin(2 * turn - radius * 0.05 + moment * 0.55) + 1.6 * sin(radius * 0.08 - moment * 1.1))
    }

    static func said(years: Int, civil: Int, band: String?) -> String {
        let heart = heart(years: years, civil: civil)
        let tree = heart == 0 ? String(localized: "Comme un arbre, un anneau par an.") : String(localized: "Comme un arbre, un anneau par an. Au cœur, tes \(heart) premières années se resserrent, un anneau tous les dix ans.")
        let gap = switch civil - years {
        case 0: ""
        case 1: String(localized: "Ton corps n’a pas pris celui en pointillé.")
        case let less where less > 1: String(localized: "Ton corps n’a pas pris les \(less) en pointillé.")
        case -1: String(localized: "Le dernier est de trop.")
        case let more: String(localized: "Les \(-more) derniers sont de trop.")
        }
        let sure: String? = switch band {
        case "high": String(localized: "Lecture sûre")
        case "medium": String(localized: "Lecture assez sûre")
        case "low": String(localized: "Lecture peu sûre")
        default: nil
        }
        return [tree, gap, sure.map { $0 + "." } ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// « 2 anneaux », « un tiers ».
    static func count(_ years: Double) -> String {
        if years < 0.95 {
            return switch years {
            case ..<0.29: String(localized: "un quart")
            case ..<0.42: String(localized: "un tiers")
            case ..<0.58: String(localized: "la moitié")
            case ..<0.71: String(localized: "deux tiers")
            default: String(localized: "trois quarts")
            }
        }
        let said = SteelBodyWords.number(years, digits: 1)
        return years < 1.95 ? String(localized: "\(said) anneau") : String(localized: "\(said) anneaux")
    }

    /// What was read, beside the mean of that age.
    static func note(_ part: V1BiologicalAge.Contribution, isWoman: Bool) -> String? {
        switch part.key {
        case "restingHr":
            guard let value = part.value, let mean = part.reference else { return nil }
            let (own, other) = (Int(value.rounded()), Int(mean.rounded()))
            return isWoman ? String(localized: "\(own) par minute, \(other) chez une femme de ton âge") : String(localized: "\(own) par minute, \(other) chez un homme de ton âge")
        case "vo2max":
            guard let value = part.value, let mean = part.reference, mean > 0 else { return nil }
            let own = Int(value.rounded())
            return value / mean >= 1.05 ? String(localized: "VO₂ max \(own), au-dessus de la moyenne") : value / mean <= 0.95 ? String(localized: "VO₂ max \(own), sous la moyenne") : String(localized: "VO₂ max \(own), juste dans la moyenne")
        default: return nil
        }
    }

    /// Days still to run, as a calendar counts them; nil once it is past.
    static func daysLeft(until end: Date, now: Date = .now, calendar: Calendar = .current) -> Int? {
        end < now ? nil : calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: end)).day
    }
}

/// A ring a year, uneven as a tree's, growing from the heart as the page opens, then carried by a slow swell.
private struct SteelRings: View {
    let years: Int
    let civil: Int
    @State private var isGrown = false
    @State private var start = Date.now
    @State private var isVisible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion || !isVisible || scenePhase != .active)) { time in
                SteelTrunk(grown: isGrown ? Double(max(years, civil)) : 0, years: years, civil: civil, moment: reduceMotion ? 0 : time.date.timeIntervalSince(start))
            }
            Text(verbatim: "\(years)").font(SteelType.fixed(56, weight: .semibold)).tracking(-2).monospacedDigit()
        }
        .frame(width: 330, height: 330).frame(maxWidth: .infinity)
        .steelSeen { withAnimation(SharpitMotion.gated(.easeOut(duration: 1.4))) { isGrown = true } }
        .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Âge du corps"))
        .accessibilityValue(String(localized: "\(years) ans"))
    }
}

private struct SteelTrunk: View, Animatable {
    var grown: Double
    let years: Int
    let civil: Int
    let moment: Double
    var animatableData: Double { get { grown } set { grown = newValue } }

    private static let turns = (0..<96).map { place in
        let turn = 2 * Double.pi * Double(place) / 96
        return (turn: turn, across: cos(turn), down: sin(turn))
    }

    var body: some View {
        SteelLitCanvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2), heart = SteelRing.heart(years: years, civil: civil)
            let rings = SteelRing.radii(years: years, civil: civil, from: 44, to: size.width / 2 - 8)
            let step = rings.count > 1 ? rings[rings.count - 1].radius - rings[rings.count - 2].radius : 4
            var random = SleepCourseEstimate.SplitMix(5)
            for (ring, radius) in rings {
                let wide = random.next(in: 0.28...0.6), shown = min(1, max(0, grown - Double(ring) + 1))
                guard shown > 0 else { break }
                let path = outline(radius: radius, around: centre)
                if ring == heart { context.fill(path, with: .color(SteelInk.moss.color.opacity(0.14 * shown))) }
                if ring > years {
                    context.stroke(path, with: .color(SharpitColor.slate.opacity(shown)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [0.5, 5]))
                } else {
                    // Older than the athlete, the rings in excess take the colour of what is apart.
                    let ink = ring > civil ? SteelInk.flame : .moss, isLast = ring == years
                    var lit = context
                    if isLast { lit.addFilter(.shadow(color: ink.color.opacity(0.7), radius: 8)) }
                    let share = Double(ring) / Double(years)
                    lit.stroke(path, with: .color(ink.color.opacity(shown * (isLast || ring > civil ? 1 : 0.22 + 0.58 * share))), lineWidth: isLast ? 2.8 : ring <= heart ? 1.8 : max(0.8, min(2.7, step * wide)))
                }
            }
        }
    }

    private func outline(radius: Double, around centre: CGPoint) -> Path {
        let bent = (radius - 44) / 4.5
        var path = Path()
        path.addLines(Self.turns.map { place in
            let turn = place.turn
            let uneven = 1 + 0.035 * sin(2 * turn + 2.8 + bent * 0.05) + 0.022 * sin(3 * turn + 3.5 - bent * 0.07) + 0.010 * sin(7 * turn + 5.8 + bent * 0.3)
            let reach = radius * uneven + SteelRing.swell(radius: radius, turn: turn, moment: moment)
            return CGPoint(x: centre.x + reach * place.across, y: centre.y + reach * place.down)
        })
        path.closeSubpath()
        return path
    }
}

/// Whole rings and the part of one.
private struct SteelRingSign: View {
    let years: Double
    let ink: SteelInk

    var body: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            var lit = context
            lit.addFilter(.shadow(color: ink.color.opacity(0.5), radius: 3))
            var left = min(3, years), radius: CGFloat = 7
            while left > 0.04 {
                var arc = Path()
                arc.addArc(center: centre, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * min(1, left)), clockwise: false)
                lit.stroke(arc, with: .color(ink.color), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                left -= 1
                radius += 5.5
            }
        }
        .accessibilityHidden(true)
    }
}

/// The weeks a reading lasts: those gone filled, the one running open.
private struct SteelWeeks: View {
    let from: Date
    let to: Date

    var body: some View {
        SteelLitCanvas { context, size in
            let weeks = max(1, Int((to.timeIntervalSince(from) / 604_800).rounded(.up))), running = min(weeks - 1, Int(Date.now.timeIntervalSince(from) / 604_800))
            let slot = size.width / CGFloat(weeks), radius = min(9, slot / 2 - 2), ink = SteelInk.flame
            for week in 0..<weeks {
                let dot = Path(ellipseIn: CGRect(x: slot * (CGFloat(week) + 0.5) - radius, y: size.height / 2 - radius, width: 2 * radius, height: 2 * radius))
                if week < running {
                    context.fill(dot, with: .color(ink.color.opacity(0.16 + 0.6 * Double(week) / Double(weeks))))
                } else {
                    var lit = context
                    if week == running { lit.addFilter(.shadow(color: ink.color.opacity(0.5), radius: 5)) }
                    lit.stroke(dot, with: .color(ink.color.opacity(week == running ? 1 : 0.35)), lineWidth: 2.4)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
