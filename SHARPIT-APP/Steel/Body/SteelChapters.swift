import SwiftUI

// What Santé is made of (`docs/adr/0123`): four chapters, each a sign, what it concludes, then its figures.

/// One question about the body: its sign, the answer in a sentence, and the figures it rests on. It opens whole, or its
/// figures do, never both.
struct SteelChapter<Sign: View, Figures: View>: View {
    let said: SteelChapterWords
    /// Who measured it.
    var source: String?
    var open: (() -> Void)?
    @ViewBuilder let sign: Sign
    @ViewBuilder let figures: Figures
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let open {
            Button(action: open) { content.contentShape(.rect) }.buttonStyle(.sharpitPressable).accessibilityElement(children: .combine)
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: SharpitSpacing.md) {
                sign.frame(width: 72, height: 72).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    (Text(said.lead) + Text(said.apart.map { " " + $0 } ?? "").foregroundStyle(SteelChapterWords.ink(isDark: colorScheme == .dark)))
                        .font(SteelType.font(19, weight: .semibold, relativeTo: .title3)).tracking(-0.2)
                    if let note = said.note { Text(note).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if open != nil { SteelPoint() }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 3), alignment: .leading, spacing: 20) { figures }
            if let source { Text(source).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
        }
        .padding(.vertical, SharpitSpacing.lg)
    }
}

/// What a chapter concludes. Said without a gender, and never more than what was read.
struct SteelChapterWords: Equatable {
    var lead: String
    /// What is out of the ordinary, in the colour of what is apart.
    var apart: String?
    var note: String?

    /// Dark enough on white to be read.
    static func ink(isDark: Bool) -> Color { isDark ? SteelInk.flame.color : SteelInk.flame.color.mix(with: .black, by: 0.15) }

    static func day(recovery: Double?, strain: Double?, aim: ClosedRange<Double>?, watch: V1HealthWatch? = nil) -> Self {
        let rest: String? = recovery.map { $0 >= 70 ? String(localized: "bonne récupération") : $0 >= 45 ? String(localized: "récupération moyenne") : String(localized: "récupération basse") }
        var (lead, moved): (String, String?) = (String(localized: "Ta journée commence."), nil)
        if let strain, let aim {
            if strain < aim.lowerBound {
                (lead, moved) = (String(localized: "Ta journée a de la marge."), String(localized: "peu d’effort pour l’instant"))
            } else if strain <= aim.upperBound {
                (lead, moved) = (String(localized: "Ta journée est bien remplie."), String(localized: "effort dans ta zone"))
            } else {
                (lead, moved) = (String(localized: "Ta journée a été chargée."), String(localized: "effort au-dessus de ta zone"))
            }
        }
        if let watch { return Self(lead: String(localized: "Tes nuits"), apart: String(localized: "sont courtes."), note: watch.detail) }
        let note = [rest, moved].compactMap(\.self).joined(separator: ", ")
        return Self(lead: lead, note: note.isEmpty ? nil : note.capitalizedFirst + ".")
    }

    static func weight(_ marker: V1HealthMarker?, change: Double?, watch: V1HealthWatch? = nil) -> Self {
        let own = String(localized: "Ton poids")
        if let watch {
            let moves = change.map { $0 > 0 ? String(localized: "monte vite.") : String(localized: "descend vite.") } ?? String(localized: "bouge vite.")
            return Self(lead: own, apart: moves, note: watch.detail)
        }
        guard let marker else { return Self(lead: own) }
        let lead = switch marker.trend {
        case let trend? where !trend.stable: trend.delta > 0 ? String(localized: "Ton poids monte un peu.") : String(localized: "Ton poids descend un peu.")
        case .some: String(localized: "Ton poids est stable.")
        case nil: own
        }
        let gap = marker.target.map { marker.value - $0 }
        let note: String? = gap.map { gap in
            let size = SteelBodyWords.number(abs(gap), digits: 1)
            return abs(gap) < 0.3 ? String(localized: "Ta cible est atteinte.") : gap > 0 ? String(localized: "\(size) kg au-dessus de ta cible.") : String(localized: "\(size) kg sous ta cible.")
        }
        return Self(lead: lead, note: note)
    }

    static func heart(pulse: V1HealthMarker?, variability: V1HealthMarker?, watch: V1HealthWatch? = nil) -> Self {
        if let watch {
            return watch.key == V1HealthMarker.Key.hrv.rawValue
                ? Self(lead: String(localized: "Ta variabilité"), apart: String(localized: "est basse."), note: watch.detail)
                : Self(lead: String(localized: "Ton pouls"), apart: String(localized: "est en hausse."), note: watch.detail)
        }
        guard let pulse, let trend = pulse.trend else { return Self(lead: String(localized: "Ton cœur")) }
        guard trend.stable else {
            let beats = max(1, Int(abs(trend.delta).rounded()))
            return trend.delta > 0
                ? Self(lead: String(localized: "Ton cœur bat plus vite."), note: String(localized: "\(beats) par minute de plus que d’habitude."))
                : Self(lead: String(localized: "Ton cœur bat plus lentement."), note: String(localized: "\(beats) par minute de moins que d’habitude."))
        }
        let lead = pulse.norm?.tone == .good ? String(localized: "Ton cœur est calme.") : String(localized: "Ton cœur ne change pas.")
        guard let other = variability?.trend, !other.stable else { return Self(lead: lead, note: String(localized: "Comme d’habitude ce mois-ci.")) }
        return Self(lead: lead, note: other.delta > 0 ? String(localized: "Sa variabilité monte ce mois-ci.") : String(localized: "Sa variabilité baisse ce mois-ci."))
    }

    static func age(_ age: V1BiologicalAge?, needsPro: Bool) -> Self {
        if let age { return Self(lead: String(localized: "Ton corps a \(Int(age.years.rounded())) ans."), note: SteelHealthWords.younger(age)) }
        return needsPro
            ? Self(lead: String(localized: "Quel âge a ton corps ?"), note: String(localized: "Avec SharpIt Pro"))
            : Self(lead: String(localized: "Ton corps n’a pas encore d’âge."), note: BiologicalAgeReadout.requirements)
    }

    /// Kilos since the last weighing at least two weeks back, as the server counts them.
    static func change(_ points: [CorpsPoint], now: Date = .now) -> Double? {
        let sorted = points.sorted { $0.date < $1.date }
        guard let last = sorted.last, let before = sorted.last(where: { $0.date <= now.addingTimeInterval(-14 * 86_400) }), before.date < last.date else { return nil }
        return last.value - before.value
    }
}

// MARK: - The signs

/// Twenty-four hours, midnight on top: the night slept, the sessions done, and now.
struct SteelDayRound: View {
    /// Minutes after midnight.
    let bed: Double?
    let wake: Double?
    let sessions: [ClosedRange<Double>]
    let now: Double

    var body: some View {
        SteelLitCanvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2), radius = size.width / 2 - 6
            func angle(_ minutes: Double) -> Angle { .degrees(minutes / 4 - 90) }
            func arc(_ from: Double, _ to: Double) -> Path {
                var path = Path()
                path.addArc(center: centre, radius: radius, startAngle: angle(from), endAngle: angle(to), clockwise: false)
                return path
            }
            let line = StrokeStyle(lineWidth: 6, lineCap: .round)
            context.stroke(arc(0, 1_440), with: .color(SharpitColor.slate.opacity(0.18)), style: line)
            if let bed, let wake {
                var lit = context
                lit.addFilter(.shadow(color: SteelInk.sky.color.opacity(0.5), radius: 5))
                lit.stroke(arc(bed > wake ? bed - 1_440 : bed, wake), with: .color(SteelInk.sky.color), style: line)
            }
            for session in sessions { context.stroke(arc(session.lowerBound, session.upperBound), with: .color(SteelInk.indigo.color), style: line) }
            let here = CGPoint(x: centre.x + radius * cos(angle(now).radians), y: centre.y + radius * sin(angle(now).radians))
            func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: here.x - radius, y: here.y - radius, width: 2 * radius, height: 2 * radius)) }
            context.fill(disc(6.5), with: .color(SharpitColor.card))
            context.fill(disc(4), with: .color(SharpitColor.foreground))
        }
    }
}

/// Two beats, as far apart as they are.
struct SteelBeatSign: View {
    let bpm: Double

    var body: some View {
        let ink = SteelInk.rose.color
        Canvas { context, size in
            var lit = context
            lit.addFilter(.shadow(color: ink.opacity(0.5), radius: 5, y: 1))
            // The last beat whole, so that the line never stops on a peak.
            let period = 60 / max(30, bpm), span = 2 * period
            lit.stroke(
                SteelResting.trace(bpm: bpm, until: 10 * period + 0.55 * period, over: span, in: size),
                with: .linearGradient(Gradient(colors: [ink.opacity(0.12), ink]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

/// A scale's needle, and the mark aimed at.
struct SteelDialSign: View {
    let value: Double
    let target: Double?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let range = SteelWeight.dial([value, target].compactMap(\.self)), isDark = colorScheme == .dark
        SteelLitCanvas { context, size in
            let radius = size.width / 2, centre = CGPoint(x: radius, y: size.height / 2 + 20)
            func spoke(_ kilos: Double, _ from: CGFloat, _ to: CGFloat) -> Path {
                let angle = (200 + 140 * (kilos - range.lowerBound) / (range.upperBound - range.lowerBound)) * .pi / 180
                var path = Path()
                path.move(to: CGPoint(x: centre.x + from * cos(angle), y: centre.y + from * sin(angle)))
                path.addLine(to: CGPoint(x: centre.x + to * cos(angle), y: centre.y + to * sin(angle)))
                return path
            }
            for kilos in Int(range.lowerBound)...Int(range.upperBound) {
                let isFive = kilos.isMultiple(of: 5)
                context.stroke(spoke(Double(kilos), radius, radius - (isFive ? 7 : 4)), with: .color(isFive ? SharpitColor.foreground : SharpitColor.slate.opacity(0.55)), style: StrokeStyle(lineWidth: isFive ? 1.4 : 0.9, lineCap: .round))
            }
            if let target { context.stroke(spoke(target, radius - 9, radius + 1), with: .color(SteelInk.moss.color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round)) }
            let ink = SteelInk.indigo.color
            var lit = context
            lit.addFilter(.shadow(color: ink.opacity(0.6), radius: 5))
            lit.stroke(spoke(value, 9, radius - 1), with: .color(isDark ? ink.mix(with: .white, by: 0.25) : ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        }
    }
}

/// A trunk in small: a few rings for all of them, and one dotted or too many when the body's age is not the athlete's.
struct SteelTrunkSign: View {
    /// Under zero, younger than the athlete; nil before it is known.
    let gap: Int?

    var body: some View {
        SteelLitCanvas { context, size in
            let small = (size.width / 2 - 3) / 157, middle = CGAffineTransform(translationX: size.width / 2, y: size.height / 2).scaledBy(x: small, y: small)
            func ring(_ place: Int) -> Path { SteelRing.outline(radius: 29 + 16 * Double(place), around: .zero, moment: 0).applying(middle) }
            let dotted = StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [0.4, 3.4]), last = (gap ?? 0) < 0 ? 7 : 8
            for place in 1...8 {
                guard gap != nil, place <= last else {
                    context.stroke(ring(place), with: .color(SharpitColor.slate), style: dotted)
                    continue
                }
                let ink = (gap ?? 0) > 0 && place == 8 ? SteelInk.flame : .moss
                var lit = context
                if place == last { lit.addFilter(.shadow(color: ink.color.opacity(0.6), radius: 5)) }
                lit.stroke(ring(place), with: .color(ink.color.opacity(place == last ? 1 : 0.25 + 0.08 * Double(place))), lineWidth: place == last ? 2.1 : 1.3)
            }
        }
    }
}
