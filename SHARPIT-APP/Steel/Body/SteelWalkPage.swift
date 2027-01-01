import SwiftUI

/// The steps as a trail of prints, then the week, what makes the athlete walk, and their year (mock-up chosen by the
/// athlete, 2027-01-01, `docs/adr/0125`).
struct SteelWalkPage: View {
    let store: SteelBodyStore
    @State private var points: [CorpsPoint] = []
    @State private var sports: [Date: [V1ActivityType]] = [:]
    @State private var reach = SteelSpan.quarter

    private var marker: V1HealthMarker? { store.marker(.steps) }

    var body: some View {
        let steps = SteelWalk(points.isEmpty ? marker?.series ?? [] : points)
        SteelLeaf(small: SteelMarkerWords.name(.steps), sky: .hike) {
            if steps.days.isEmpty {
                SteelSentence(String(localized: "Pas encore mesuré."), size: 26).padding(.top, SharpitSpacing.xs)
            } else {
                trail(steps)
                week(steps)
                habits(steps.habits(sports: sports))
                year(steps)
                records(steps)
                SteelPart(title: String(localized: "Jour par jour")) {
                    SteelTimeline(points: steps.days.map { CorpsPoint(date: $0.date, value: $0.steps) }, ink: .hike, look: .bars, isLit: true, says: { String(localized: "\(SteelWalk.said($0, to: 1)) pas") }, reach: $reach).padding(.top, SharpitSpacing.sm)
                }
                if let norm = marker?.norm { Text(verbatim: norm.reference + " " + String(localized: "C’est un lien observé, pas une promesse.")).font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl) }
            }
        }
        .task {
            if let kept = await SharpitLastAnswer.recalled({ await read() }) { take(kept) }
            let read = await SharpitLastAnswer.keeping { await read() }
            withAnimation(.smooth) { take(read) }
        }
    }

    private func read() async -> ([CorpsPoint]?, [Date: [V1ActivityType]]?) {
        async let steps = store.year(of: "steps")
        async let sports = store.sportsByDay()
        return await (steps, sports)
    }

    private func take(_ read: ([CorpsPoint]?, [Date: [V1ActivityType]]?)) {
        if let steps = read.0 { points = steps }
        if let done = read.1 { sports = done }
    }

    private func note(_ text: String) -> some View { Text(text).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }

    // MARK: - Today

    @ViewBuilder
    private func trail(_ steps: SteelWalk) -> some View {
        let now = steps.now ?? 0, usual = steps.usualToday, each = SteelWalk.stride(max(now, usual ?? 0))
        SteelTrail(done: now / each, usual: (usual ?? 0) / each).frame(height: 318).frame(maxWidth: 360).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.xs)
        VStack(spacing: 2) {
            Text(SteelWalk.said(now, to: 1)).font(SteelType.fixed(72, weight: .semibold)).tracking(-3).monospacedDigit().contentTransition(.numericText(value: now))
            Text("pas aujourd’hui").font(SteelType.font(16)).foregroundStyle(SharpitColor.slate)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
        let print = switch each {
        case 1_000: String(localized: "Une empreinte, mille pas.")
        case 2_000: String(localized: "Une empreinte, deux mille pas.")
        default: String(localized: "Une empreinte, cinq mille pas.")
        }
        let weekday = Date.now.formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale))
        Text([print, usual.map { String(localized: "En pointillé, ton \(weekday) habituel : \(SteelWalk.said($0)).") }].compactMap(\.self).joined(separator: "\n"))
            .font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.sm)
    }

    // MARK: - The week

    private func week(_ steps: SteelWalk) -> some View {
        let usual = marker?.trend?.baseline
        return SteelPart(title: String(localized: "Ta semaine")) {
            if let marker { note([String(localized: "\(SteelWalk.said(marker.value)) pas par jour"), SteelHealthWords.moved(marker)].compactMap(\.self).joined(separator: ", ") + ".").padding(.top, SharpitSpacing.xxs) }
            SteelWeekStacks(days: steps.week, usual: usual).frame(height: 190).padding(.top, SharpitSpacing.sm)
            note(usual == nil ? String(localized: "Un trait, mille pas.") : String(localized: "Un trait, mille pas. Le pointillé, c’est ton habitude.")).padding(.top, SharpitSpacing.xs)
        }
    }

    // MARK: - What makes them walk

    @ViewBuilder
    private func habits(_ habits: [SteelWalk.Habit]) -> some View {
        if habits.count > 1, let most = habits.first?.steps {
            SteelPart(title: String(localized: "Ce qui te fait marcher")) {
                note(String(localized: "Ta moyenne sur un an, selon ce que tu avais fait ce jour-là.")).padding(.top, SharpitSpacing.xxs)
                ForEach(habits) { habit in
                    HStack(spacing: 12) {
                        Text(habit.kind.emoji).font(SteelType.font(19)).frame(width: 30).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 7) {
                            SteelWordFlow(gap: 7) {
                                Text(habit.kind.name).font(SteelType.font(16, weight: .medium))
                                Text("\(habit.days) jours").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                            }
                            SteelBeads(count: Int((habit.steps / 1_000).rounded()), most: Int((most / 1_000).rounded())).frame(height: 8)
                        }
                        Text(SteelWalk.said(habit.steps)).font(SteelType.font(19, weight: .semibold)).monospacedDigit().fixedSize()
                    }
                    .padding(.top, SharpitSpacing.md)
                    .accessibilityElement(children: .combine)
                }
                if habits.last?.kind == .bike { note(String(localized: "Tes jours de vélo sont ceux où tu marches le moins. Ce n’est pas un manque : pédaler ne compte aucun pas.")).padding(.top, SharpitSpacing.md) }
            }
        }
    }

    // MARK: - The year

    @ViewBuilder
    private func year(_ steps: SteelWalk) -> some View {
        let months = steps.months, greatest = steps.greatest
        if months.count > 2, let least = months.min(by: { $0.steps < $1.steps }) {
            SteelPart(title: greatest.map { String(localized: "\(name($0.start).capitalizedFirst), ton plus grand mois") } ?? String(localized: "Mois par mois")) {
                if let greatest { note(String(localized: "\(SteelWalk.said(greatest.steps)) pas par jour, contre \(SteelWalk.said(least.steps)) en \(name(least.start)).")).padding(.top, SharpitSpacing.xxs) }
                SteelMonthBars(months: months, greatest: greatest).frame(height: 144).padding(.top, SharpitSpacing.md)
                if let gap = steps.weekend { note(gap > 0 ? String(localized: "Le week-end, tu marches \(gap) % de plus que la semaine.") : String(localized: "Le week-end, tu marches \(-gap) % de moins que la semaine.")).padding(.top, SharpitSpacing.sm) }
            }
        }
    }

    private func name(_ month: Date) -> String { month.formatted(.dateTime.month(.wide).locale(AppLanguage.locale)) }

    @ViewBuilder
    private func records(_ steps: SteelWalk) -> some View {
        let records = steps.records
        if records.count == 3, steps.days.count > 30 {
            SteelPart(title: String(localized: "Tes plus grandes journées")) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18, alignment: .topLeading), count: 3), alignment: .leading) {
                    ForEach(records, id: \.date) { day in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(SteelWalk.said(day.steps, to: 1)).font(SteelType.font(19, weight: .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                            Text(SteelBodyWords.shortDay(day.date)).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                            Text(day.date.formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale))).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, SharpitSpacing.sm)
            }
        }
    }
}

/// Prints climbing the page, one after the other as it opens; those of a usual day dotted ahead of them.
private struct SteelTrail: View {
    let done: Double
    let usual: Double
    @State private var walked = 0.0

    var body: some View {
        SteelPrints(walked: walked, done: done, usual: usual)
            .steelSeen { withAnimation(SharpitMotion.gated(.linear(duration: min(2.4, 0.28 * max(1, done))))) { walked = done } }
            .onChange(of: done) { _, next in withAnimation(SharpitMotion.gated(.smooth)) { walked = next } }
            .accessibilityHidden(true)
    }
}

private struct SteelPrints: View, Animatable {
    var walked: Double
    let done: Double
    let usual: Double
    var animatableData: Double { get { walked } set { walked = newValue } }

    var body: some View {
        SteelLitCanvas { context, size in
            let count = max(1, Int(max(done, usual).rounded(.up))), stride = min(37, (size.height - 60) / CGFloat(max(1, count - 1))), scale = min(1.08, 0.5 + stride / 64)
            func middle(_ y: CGFloat) -> CGFloat { size.width / 2 + 58 * sin(y / size.height * .pi * 1.7 + 0.5) }
            let ink = SteelInk.hike.color, last = Int(done.rounded(.up)) - 1
            for index in 0..<count {
                let y = size.height - 30 - stride * CGFloat(index), lean = atan2(middle(y - 4) - middle(y + 4), 8), side: CGFloat = index.isMultiple(of: 2) ? -1 : 1
                var place = context
                place.translateBy(x: middle(y) + side * 20, y: y + side * 10 * sin(lean))
                place.rotate(by: .radians(lean + side * 0.087))
                place.scaleBy(x: side * scale, y: scale)
                let part = min(1, max(0, done - Double(index))), isSeen = walked > Double(index)
                // What is not walked yet, of a usual day or of this print.
                if part < 1, Double(index) < usual || part > 0 { place.stroke(Self.sole, with: .color(SharpitColor.slate), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [0.5, 3.4])) }
                guard part > 0, isSeen else { continue }
                // It lands: a little large, then in its place.
                let landing = min(1, (walked - Double(index)) * 1.6), swell = 1 + 0.25 * (1 - landing)
                place.scaleBy(x: swell, y: swell)
                place.opacity = landing * (last < 1 ? 1 : 0.3 + 0.7 * min(1, Double(index) / Double(max(1, last - 1))))
                if index >= last - 1, part == 1, index + 1 >= Int(done) { place.addFilter(.shadow(color: ink.opacity(0.6), radius: 9, y: 2)) }
                if part < 1 { place.clip(to: Path(CGRect(x: -14, y: 22 - 44 * part, width: 28, height: 48))) }
                place.fill(Self.sole, with: .color(ink))
            }
        }
    }

    /// A shoe's sole, toes up: the ball of the foot, then the heel.
    private static let sole: Path = {
        var path = Path()
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        path.move(to: point(1, -22))
        path.addCurve(to: point(10.5, -8), control1: point(8, -22), control2: point(11, -15))
        path.addCurve(to: point(6.8, 4), control1: point(10.1, -2.5), control2: point(8.2, 1.5))
        path.addQuadCurve(to: point(5.2, 5), control: point(6.3, 5))
        path.addLine(to: point(-3.4, 5))
        path.addQuadCurve(to: point(-5.1, 4), control: point(-4.5, 5))
        path.addCurve(to: point(-9.5, -10), control1: point(-7.4, 0.5), control2: point(-9.5, -4))
        path.addCurve(to: point(1, -22), control1: point(-9.5, -17), control2: point(-6, -22))
        path.closeSubpath()
        path.move(to: point(-2.8, 8.5))
        path.addLine(to: point(4.8, 8.5))
        path.addQuadCurve(to: point(6.2, 9.7), control: point(6, 8.5))
        path.addCurve(to: point(1.2, 22), control1: point(7, 15), control2: point(6.8, 22))
        path.addCurve(to: point(-4.1, 9.7), control1: point(-4.8, 22), control2: point(-5, 15))
        path.addQuadCurve(to: point(-2.8, 8.5), control: point(-3.9, 8.5))
        path.closeSubpath()
        return path
    }()
}

/// Seven days, a stroke a thousand steps.
private struct SteelWeekStacks: View {
    let days: [(date: Date, steps: Double?)]
    let usual: Double?

    var body: some View {
        VStack(spacing: SharpitSpacing.xs) {
            SteelLitCanvas { context, size in
                let most = max(usual ?? 0, days.compactMap(\.steps).max() ?? 0, 8_000) / 1_000, each = min(11.2, size.height / CGFloat(most.rounded(.up))), wide = size.width / CGFloat(days.count), ink = SteelInk.hike.color
                for (index, day) in days.enumerated() {
                    guard let steps = day.steps else { continue }
                    let isLast = index == days.count - 1, x = wide * (CGFloat(index) + 0.5)
                    var lit = context
                    if isLast { lit.addFilter(.shadow(color: ink.opacity(0.5), radius: 5, y: 1)) }
                    for stroke in 0..<Int((steps / 1_000).rounded()) {
                        let bar = CGRect(x: x - 9, y: size.height - each * CGFloat(stroke + 1), width: 18, height: each * 0.72)
                        lit.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), with: .color(ink.opacity(isLast ? 1 : 0.5)))
                    }
                }
                if let usual {
                    var line = Path()
                    let y = size.height - each * usual / 1_000
                    line.move(to: CGPoint(x: 0, y: y))
                    line.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(line, with: .color(SharpitColor.slate), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [0.5, 5]))
                }
            }
            .steelTraced()
            HStack(spacing: 0) {
                ForEach(days, id: \.date) { day in
                    let isToday = Calendar.current.isDateInToday(day.date)
                    Text(isToday ? String(localized: "auj.") : day.date.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)))
                        .font(SteelType.fixed(12, weight: isToday ? .semibold : .regular)).foregroundStyle(isToday ? SharpitColor.foreground : SharpitColor.slate).frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Ta semaine"))
        .accessibilityValue(days.compactMap { day in day.steps.map { "\(day.date.formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale))) \(SteelWalk.said($0))" } }.joined(separator: ", "))
    }
}

/// A bead a thousand steps, smaller when the longest line would not hold.
private struct SteelBeads: View {
    let count: Int
    let most: Int

    var body: some View {
        Canvas { context, size in
            let step = min(11, size.width / CGFloat(max(1, most))), bead = min(8, step * 0.75)
            for index in 0..<count { context.fill(Path(ellipseIn: CGRect(x: step * CGFloat(index), y: (size.height - bead) / 2, width: bead, height: bead)), with: .color(SteelInk.hike.color)) }
        }
        .steelTraced().accessibilityHidden(true)
    }
}

/// The months side by side, the greatest lit.
private struct SteelMonthBars: View {
    let months: [SteelWalk.Month]
    let greatest: SteelWalk.Month?

    var body: some View {
        SteelLitCanvas { context, size in
            let top = months.map(\.steps).max() ?? 1, wide = size.width / CGFloat(months.count), height = size.height - 24, ink = SteelInk.hike.color
            for (index, month) in months.enumerated() {
                let tall = height * month.steps / top, bar = CGRect(x: wide * CGFloat(index) + wide * 0.16, y: height - tall, width: wide * 0.68, height: tall), isGreatest = month == greatest
                var lit = context
                if isGreatest { lit.addFilter(.shadow(color: ink.opacity(0.55), radius: 9, y: 2)) }
                lit.fill(Path(roundedRect: bar, cornerRadius: min(bar.width, 24) / 2), with: .color(ink.opacity(isGreatest || greatest == nil ? 1 : 0.42)))
                // One name in three, and the last when it has room.
                if index.isMultiple(of: 3) || (index == months.count - 1 && index % 3 == 2) {
                    context.draw(Text(month.start.formatted(.dateTime.month(.abbreviated).locale(AppLanguage.locale))).font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate), at: CGPoint(x: bar.midX, y: size.height - 7))
                }
            }
        }
        .steelTraced()
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Mois par mois"))
        .accessibilityValue(months.map { "\($0.start.formatted(.dateTime.month(.wide).locale(AppLanguage.locale))) \(SteelWalk.said($0.steps))" }.joined(separator: ", "))
    }
}
