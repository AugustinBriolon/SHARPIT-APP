import SwiftUI

/// The weight on a scale's dial, then as the relief of the years, plate by plate on a bar, then its fat through time (mock-up chosen by the
/// athlete, 2027-01-01, `docs/adr/0122`).
struct SteelWeightPage: View {
    let store: SteelBodyStore

    @State private var points: [CorpsPoint] = []
    /// A year at most, on the scale of today: the server keeps the two apart (SHARPIT ADR-262).
    @State private var fat: [CorpsPoint] = []
    @State private var visceral: [CorpsPoint] = []
    @State private var isAiming = false
    @State private var aim = 0
    /// Where the rule opened: closed there, it has said nothing.
    @State private var opened = 0
    @State private var isWeighing = false
    @State private var weighed = 0

    private var marker: V1HealthMarker? { store.marker(.weight) }

    var body: some View {
        SteelLeaf(small: marker?.measuredAt.map { String(localized: "Pesée du \(SteelSeasonWords.day($0))") } ?? SteelMarkerWords.name(.weight), sky: .indigo) {
            if let marker {
                let known = SteelStrays.weight(points), target = store.profile == nil ? marker.target : store.profile?.targetWeightKg
                let year = known.filter { $0.date > Date.now.addingTimeInterval(-365 * 86_400) }
                SteelDial(value: isWeighing ? Double(weighed) / 10 : marker.value, usual: SteelUsual.range(year.dropLast().map(\.value), floor: SteelMarkerWords.floor(.weight)), target: isAiming ? Double(aim) / 2 : target)
                if let said = said(known) { Text(said).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 320).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.xs) }
                doors(marker, target).padding(.top, SharpitSpacing.md)
                if known.count > 2 { SteelRelief(points: known, target: target) }
                plates(known)
                fats
                Text(SanteReadout.explanation(.weight)).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
                if let source = store.corps.metric(.weight)?.source { Text("Mesuré par \(source)").font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm) }
            } else {
                SteelSentence(String(localized: "Pas encore mesuré."), size: 26).padding(.top, SharpitSpacing.xs)
            }
        }
        .task {
            if points.isEmpty { points = await SharpitLastAnswer.recalled { await store.series(of: .weight, range: .all) } ?? store.track(.weight, on: TrainingDayId.today()) }
            async let weight: Void = read()
            async let fats: Void = readFat()
            _ = await (weight, fats)
        }
    }

    private func readFat() async {
        if fat.isEmpty, let kept = await SharpitLastAnswer.recalled({ await (store.series(of: .bodyFatPct, range: .year), store.series(of: .visceralFat, range: .year)) }) { (fat, visceral) = kept }
        let read = await SharpitLastAnswer.keeping { await (store.series(of: .bodyFatPct, range: .year), store.series(of: .visceralFat, range: .year)) }
        withAnimation(.smooth) { (fat, visceral) = read }
    }

    private func read() async {
        let read = await SharpitLastAnswer.keeping { await store.series(of: .weight, range: .all) }
        withAnimation(.smooth) { points = read }
    }

    /// What the server finds worth watching, else the step since the weighing before.
    private func said(_ known: [CorpsPoint]) -> String? {
        if let watch = store.overview?.watch.first(where: { $0.key == V1HealthMarker.Key.weight.rawValue }) { return watch.detail }
        guard let last = known.last, let before = known.dropLast().last else { return nil }
        let step = last.value - before.value, day = SteelSeasonWords.day(before.date), size = SteelBodyWords.number(abs(step), digits: 1)
        if abs(step) < CorpsReadout.weightNoiseKg { return String(localized: "Comme à ta pesée du \(day).") }
        return step > 0 ? String(localized: "\(size) kg de plus qu’à ta pesée du \(day).") : String(localized: "\(size) kg de moins qu’à ta pesée du \(day).")
    }

    // MARK: - To weigh, to aim

    private func doors(_ marker: V1HealthMarker, _ target: Double?) -> some View {
        SteelBeside(spacing: 10) {
            GlassWord(String(localized: "Me peser"), size: 16) {
                weighed = Int((marker.value * 10).rounded())
                isWeighing = true
            }
            .steelPopover(isPresented: $isWeighing, width: 330) { weighing }
            if store.profile != nil {
                GlassWord((isAiming ? Double(aim) / 2 : target).map { String(localized: "Cible : \(SteelBodyWords.number($0, digits: 1)) kg") } ?? String(localized: "Viser un poids"), size: 16) {
                    opened = Int(((target ?? marker.value) * 2).rounded())
                    aim = opened
                    isAiming = true
                }
                .steelPopover(isPresented: $isAiming, width: 330) { aiming(isSet: target != nil) }
                .onChange(of: isAiming) { _, isOpen in if !isOpen, aim != opened { store.aim(kilograms: Double(aim) / 2) } }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var weighing: some View {
        VStack(spacing: 12) {
            SteelRule(name: String(localized: "Ton poids"), value: $weighed, scale: SteelRuleScale(range: 300...2_000, unit: .tenth))
            Button("Garder cette pesée") {
                isWeighing = false
                Task { if await store.weighed(Double(weighed) / 10) { await read() } }
            }
            .buttonStyle(.steelCold).padding(.horizontal, 16).padding(.bottom, 16)
        }
    }

    private func aiming(isSet: Bool) -> some View {
        VStack(spacing: 12) {
            SteelRule(name: String(localized: "Le poids que tu vises"), value: $aim, scale: SteelRuleScale(range: 60...400, unit: .halfKilogram))
            if isSet {
                Button("Ne plus viser de poids") {
                    // As it opened: closing must not write the rule's place over it.
                    aim = opened
                    isAiming = false
                    store.aim(kilograms: nil)
                }
                .buttonStyle(.steelCold).padding(.horizontal, 16).padding(.bottom, 16)
            }
        }
    }

    // MARK: - The fat

    @ViewBuilder
    private var fats: some View {
        if store.marker(.bodyFatPct) != nil || store.marker(.visceralFat) != nil {
            SteelPart(title: String(localized: "Ta graisse")) {
                strip(.bodyFatPct, fat, word: String(localized: "de ton poids"), ink: .gold)
                strip(.visceralFat, visceral, word: String(localized: "autour des organes"), ink: .flame).padding(.top, SharpitSpacing.md)
                Text("Une balance se trompe de 2 à 4 kg de graisse. Suis la tendance, pas le chiffre du jour.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm)
            }
        }
    }

    @ViewBuilder
    private func strip(_ key: V1HealthMarker.Key, _ points: [CorpsPoint], word: String, ink: SteelInk) -> some View {
        if let marker = store.marker(key) {
            let usual = SteelUsual.range(points.dropLast().map(\.value), floor: key == .visceralFat ? 0.15 : SteelMarkerWords.floor(key)), unit = key == .bodyFatPct ? " %" : ""
            SteelStrip(
                value: SteelHealthWords.says(marker), word: [word, marker.norm?.label.lowercasedFirst].compactMap(\.self).joined(separator: ", "), trace: SteelGrooved(points: points, usual: usual, ink: ink),
                usual: usual.map { String(localized: "\(SteelBodyWords.number(max(0, $0.lowerBound), digits: 1)) à \(SteelBodyWords.number($0.upperBound, digits: 1))") + unit }, span: points.last.map { String(localized: "relevé du \(SteelBodyWords.shortDay($0.date))") }
            )
        }
    }

    // MARK: - Plate by plate

    @ViewBuilder
    private func plates(_ known: [CorpsPoint]) -> some View {
        if let fat = store.corps.metric(.bodyFatPct), let day = fat.measuredAt, let whole = SteelWeight.reading(known, on: day) {
            let muscle = store.corps.metric(.musclePct)?.value, bone = store.corps.metric(.boneKg)?.value, water = store.corps.metric(.waterPct)?.value, rest = store.corps.metric(.bmr)?.value
            let loaded = [
                muscle.map { SteelPlates.Plate(name: String(localized: "muscle"), kilos: whole * $0 / 100, ink: .indigo) }, SteelPlates.Plate(name: String(localized: "graisse"), kilos: whole * fat.value / 100, ink: .gold),
                bone.map { SteelPlates.Plate(name: String(localized: "os"), kilos: $0, ink: .sky) },
            ].compactMap(\.self)
            SteelPart(title: String(localized: "Ce que tu soulèves chaque jour")) {
                Text("Toi, le \(SteelSeasonWords.day(day)), disque par disque.").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xxs)
                SteelPlates(plates: loaded).padding(.top, SharpitSpacing.sm)
                let more = [water.map { String(localized: "Et \(Int((whole * $0 / 100).rounded())) litres d’eau, répartis dans tout ça.") }, rest.map { String(localized: "Au repos, tu brûles \(Int($0.rounded()).formatted(.number.locale(AppLanguage.locale))) kcal par jour.") }].compactMap(\.self)
                if !more.isEmpty { Text(more.joined(separator: " ")).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm) }
            }
        }
    }
}

nonisolated enum SteelWeight {
    /// The weighing of that day, or the last before it.
    static func reading(_ points: [CorpsPoint], on day: Date) -> Double? { points.last { $0.date <= day.addingTimeInterval(86_400) }?.value }

    /// A dial twenty kilos wide at least, by fives, with room past what it shows.
    static func dial(_ shown: [Double]) -> ClosedRange<Double> {
        guard let least = shown.min(), let most = shown.max() else { return 60...80 }
        var low = ((least - 3) / 5).rounded(.down) * 5, high = ((most + 3) / 5).rounded(.up) * 5
        while high - low < 20 { if most - low > high - least { high += 5 } else { low -= 5 } }
        return max(0, low)...high
    }

    /// The years a relief crosses, each at its first day; the months when it is short.
    static func ticks(from start: Date, to end: Date, calendar: Calendar = .current) -> [SteelFactor.Tick] {
        let length = end.timeIntervalSince(start)
        guard length > 0 else { return [] }
        let isLong = length > 800 * 86_400
        guard isLong else {
            return [0.0, 1 / 3.0, 2 / 3.0, 1].map { share in .init(name: share == 1 ? String(localized: "auj.") : start.addingTimeInterval(length * share).formatted(.dateTime.month(.abbreviated).locale(AppLanguage.locale)), at: share) }
        }
        let first = calendar.component(.year, from: start), last = calendar.component(.year, from: end), stride = max(1, Int((Double(last - first) / 6).rounded(.up)))
        return Swift.stride(from: first, through: last, by: stride).compactMap { year in
            let day = year == first ? start : calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? start
            let at = day.timeIntervalSince(start) / length
            // A year that has just begun has no room for its name beside the one before.
            return year != first && (at < 0.1 || at > 0.94) ? nil : .init(name: "\(year)", at: at)
        }
    }
}

/// The needle of a scale, over what is usual and what is aimed at.
private struct SteelDial: View {
    let value: Double
    let usual: ClosedRange<Double>?
    let target: Double?
    @State private var shown: Double?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let range = SteelWeight.dial([value, target, usual?.lowerBound, usual?.upperBound].compactMap(\.self))
        ZStack(alignment: .bottom) {
            SteelNeedle(value: shown ?? range.lowerBound, range: range, usual: usual, target: target, isDark: colorScheme == .dark).frame(height: 232)
            VStack(spacing: -4) {
                Text(SteelBodyWords.number(value, digits: 1)).font(SteelType.fixed(56, weight: .semibold)).tracking(-2).monospacedDigit().contentTransition(.numericText(value: value))
                Text("kilos").font(SteelType.fixed(16, weight: .regular)).foregroundStyle(SharpitColor.slate)
            }
        }
        .frame(maxWidth: 400).frame(maxWidth: .infinity)
        .padding(.top, SharpitSpacing.md)
        .steelSeen { withAnimation(SharpitMotion.gated(.spring(duration: 1.1, bounce: 0.28))) { shown = value } }
        .onChange(of: value) { _, next in withAnimation(SharpitMotion.gated(.snappy)) { shown = next } }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Ton poids"))
        .accessibilityValue(["\(SteelBodyWords.number(value, digits: 1)) kg", usual.map { String(localized: "D’habitude, \(SteelBodyWords.number($0.lowerBound, digits: 1)) à \(SteelBodyWords.number($0.upperBound, digits: 1))") }, target.map { String(localized: "ta cible, \("\(SteelBodyWords.number($0, digits: 1)) kg")") }].compactMap(\.self).joined(separator: ", "))
    }
}

private struct SteelNeedle: View, Animatable {
    var value: Double
    let range: ClosedRange<Double>
    let usual: ClosedRange<Double>?
    let target: Double?
    let isDark: Bool
    var animatableData: Double { get { value } set { value = newValue } }

    var body: some View {
        let small = SteelType.fixed(12, weight: .medium)
        return SteelLitCanvas { context, size in
            let radius = min(size.width / 2 - 12, size.height - 46), centre = CGPoint(x: size.width / 2, y: radius + 30)
            func angle(_ kilos: Double) -> Double { (200 + 140 * (kilos - range.lowerBound) / (range.upperBound - range.lowerBound)) * .pi / 180 }
            func point(_ kilos: Double, _ away: CGFloat) -> CGPoint { CGPoint(x: centre.x + away * cos(angle(kilos)), y: centre.y + away * sin(angle(kilos))) }
            func spoke(_ kilos: Double, _ from: CGFloat, _ to: CGFloat) -> Path {
                var path = Path()
                path.move(to: point(kilos, from))
                path.addLine(to: point(kilos, to))
                return path
            }
            if let usual {
                var arc = Path()
                arc.addArc(center: centre, radius: radius - 28, startAngle: .radians(angle(usual.lowerBound)), endAngle: .radians(angle(usual.upperBound)), clockwise: false)
                context.stroke(arc, with: .color(SteelInk.indigo.color.opacity(0.5)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            }
            for half in Int(range.lowerBound * 2)...Int(range.upperBound * 2) {
                let kilos = Double(half) / 2, isFive = half.isMultiple(of: 10)
                context.stroke(spoke(kilos, radius, radius - (isFive ? 22 : half.isMultiple(of: 2) ? 13 : 7)), with: .color(isFive ? SharpitColor.foreground : SharpitColor.slate.opacity(0.55)), style: StrokeStyle(lineWidth: isFive ? 2 : 1.2, lineCap: .round))
                if isFive { context.draw(Text(verbatim: "\(half / 2)").font(SteelType.fixed(14, weight: .medium)).foregroundStyle(SharpitColor.foreground), at: point(kilos, radius + 17)) }
            }
            if let target { context.stroke(spoke(target, radius - 26, radius + 3), with: .color(SteelInk.moss.color), style: StrokeStyle(lineWidth: 3.5, lineCap: .round)) }
            // A word keeps to its side of the needle.
            func word(_ text: String, at kilos: Double, _ away: CGFloat) {
                let drawn = context.resolve(Text(text).font(small).foregroundStyle(SharpitColor.slate)), half = drawn.measure(in: size).width / 2
                var place = point(kilos, away)
                let needle = point(value, away).x
                place.x = kilos <= value ? min(place.x, needle - half - 9) : max(place.x, needle + half + 9)
                context.draw(drawn, at: place)
            }
            if let usual { word(String(localized: "ton habitude"), at: (usual.lowerBound + usual.upperBound) / 2, radius - 46) }
            if let target { word(String(localized: "cible"), at: target, radius - 46 - (usual == nil ? 0 : 16)) }
            var lit = context
            lit.addFilter(.shadow(color: SteelInk.indigo.color.opacity(0.65), radius: 8))
            lit.stroke(spoke(value, 82, radius - 3), with: .color(SteelInk.indigo.color.mix(with: isDark ? .white : .black, by: isDark ? 0.25 : 0.12)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
    }
}

/// Every weighing as the ground walked: its summit, its hollow, the target across it. A finger reads any of them.
private struct SteelRelief: View {
    let points: [CorpsPoint]
    let target: Double?
    @State private var reach = Reach.all
    @State private var finger: Int?

    private enum Reach: CaseIterable { case quarter, year, all
        var name: String { switch self { case .quarter: String(localized: "3 mois"); case .year: String(localized: "1 an"); case .all: String(localized: "Tout") } }
        var days: Double? { switch self { case .quarter: 91; case .year: 365; case .all: nil } }
    }

    var body: some View {
        let offered = Reach.allCases.filter { one in one == .all || points.count { $0.date > cut(one) } > 2 }
        let shown = points.filter { $0.date > cut(reach) }
        SteelPart(title: points.first.map { String(localized: "Ton relief depuis \(Calendar.current.component(.year, from: $0.date).formatted(.number.grouping(.never)))") } ?? "") {
            if offered.count > 1 { Picker("Durée", selection: $reach) { ForEach(offered, id: \.self) { Text($0.name).tag($0) } }.pickerStyle(.segmented).padding(.top, SharpitSpacing.sm) }
            if let first = shown.first?.date, let last = shown.last?.date, let low = shown.map(\.value).min(), let high = shown.map(\.value).max() {
                Text(finger.flatMap { shown.indices.contains($0) ? shown[$0] : nil }.map { "\(SteelBodyWords.number($0.value, digits: 1)) kg, \($0.date.sharpitFormatted(.dateTime.day().month(.wide).year()))" } ?? String(localized: "\(shown.count) pesées, de \(SteelBodyWords.number(low, digits: 1)) à \(SteelBodyWords.number(high, digits: 1)) kg."))
                    .font(SteelType.note).foregroundStyle(finger == nil ? SharpitColor.slate : SharpitColor.foreground).monospacedDigit().padding(.top, SharpitSpacing.sm)
                GeometryReader { proxy in
                    SteelLitCanvas { context, size in draw(shown, in: context, size: size) }
                        .steelTraced(duration: 0.9).id(reach).transition(.opacity).contentShape(.rect)
                        .gesture(SteelReadingPan { x in
                            let share = x.map { min(1, max(0, $0 / max(1, proxy.size.width))) }
                            let next = share.flatMap { share in shown.indices.min { abs(at(shown[$0].date, first, last) - share) < abs(at(shown[$1].date, first, last) - share) } }
                            guard next != finger else { return }
                            finger = next
                            if next != nil { SharpitHaptics.play(.point) }
                        })
                }
                .frame(height: 206)
                .accessibilityHidden(true)
                SteelAxis(ticks: SteelWeight.ticks(from: first, to: last)).padding(.top, SharpitSpacing.xs)
            }
        }
        .onChange(of: reach) { finger = nil }
    }

    private func cut(_ reach: Reach) -> Date { reach.days.map { Date.now.addingTimeInterval(-$0 * 86_400) } ?? .distantPast }
    private func at(_ date: Date, _ first: Date, _ last: Date) -> Double { date.timeIntervalSince(first) / max(1, last.timeIntervalSince(first)) }

    private func draw(_ shown: [CorpsPoint], in context: GraphicsContext, size: CGSize) {
        guard shown.count > 1, let first = shown.first?.date, let last = shown.last?.date else { return }
        let values = shown.map(\.value), top = values.max() ?? 0, bottom = min(values.min() ?? 0, target ?? .infinity), room = max(top - bottom, 1), ink = SteelInk.indigo
        func y(_ value: Double) -> CGFloat { 38 + (size.height - 92) * CGFloat((top - value) / room) }
        let places = shown.map { CGPoint(x: size.width * at($0.date, first, last), y: y($0.value)) }
        var crest = Path()
        crest.addLines(places)
        func ground(_ drop: CGFloat) -> Path {
            var path = Path()
            path.addLines([CGPoint(x: 0, y: size.height)] + places.map { CGPoint(x: $0.x, y: min(size.height, $0.y + drop)) } + [CGPoint(x: size.width, y: size.height)])
            path.closeSubpath()
            return path
        }
        context.fill(ground(0), with: .linearGradient(Gradient(colors: [ink.color.opacity(0.5), ink.color.opacity(0.04)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        context.fill(ground(18), with: .color(ink.color.opacity(0.10)))
        context.stroke(crest, with: .color(ink.color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        if let target {
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y(target)))
            line.addLine(to: CGPoint(x: size.width, y: y(target)))
            context.stroke(line, with: .color(SteelInk.moss.color), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0.5, 5]))
        }
        func flag(_ index: Int, _ name: String, isUnder: Bool) {
            let place = places[index], share = place.x / size.width, anchorX = share < 0.25 ? 0.0 : share > 0.75 ? 1 : 0.5
            context.fill(Path(ellipseIn: CGRect(x: place.x - 4, y: place.y - 4, width: 8, height: 8)), with: .color(SharpitColor.foreground))
            let words = Text("\(Text(verbatim: "\(SteelBodyWords.number(values[index], digits: 1)) kg").font(SteelType.fixed(14, weight: .semibold)).foregroundStyle(SharpitColor.foreground))\n\(Text("\(name), \(shown[index].date.formatted(.dateTime.month(.abbreviated).year().locale(AppLanguage.locale)))").font(SteelType.fixed(12, weight: .regular)).foregroundStyle(SharpitColor.slate))")
            context.draw(words, at: CGPoint(x: place.x, y: place.y + (isUnder ? 8 : -8)), anchor: UnitPoint(x: anchorX, y: isUnder ? 0 : 1))
        }
        if finger == nil, let high = values.firstIndex(of: top), let low = values.firstIndex(of: values.min() ?? 0), high != low {
            flag(high, String(localized: "le sommet"), isUnder: false)
            flag(low, String(localized: "le creux"), isUnder: true)
        }
        let read = finger.flatMap { places.indices.contains($0) ? places[$0] : nil } ?? places[places.count - 1]
        context.fillLit(CGRect(x: read.x - 6, y: read.y - 6, width: 12, height: 12), radius: 6, ink: ink)
    }
}

/// What the body is made of, loaded on a bar.
private struct SteelPlates: View {
    struct Plate: Identifiable {
        let name: String
        let kilos: Double
        let ink: SteelInk
        var id: String { name }
    }

    let plates: [Plate]

    var body: some View {
        VStack(spacing: SharpitSpacing.sm) {
            SteelLitCanvas { context, size in
                let middle = size.height / 2, room = size.width - 64 - 44, all = max(1, plates.reduce(0) { $0 + $1.kilos })
                context.fill(Path(roundedRect: CGRect(x: 0, y: middle - 4, width: size.width, height: 8), cornerRadius: 4), with: .color(SharpitColor.slate.opacity(0.5)))
                context.fill(Path(roundedRect: CGRect(x: 44, y: middle - 14, width: 10, height: 28), cornerRadius: 4), with: .color(SharpitColor.slate))
                var x: CGFloat = 64
                for plate in plates {
                    let wide = max(14, room * plate.kilos / all), tall = 42 + 50 * min(1, plate.kilos / all * 1.25).squareRoot()
                    context.fillLit(CGRect(x: x, y: middle - tall / 2, width: wide, height: tall), radius: min(9, wide / 2), ink: plate.ink)
                    x += wide + 5
                }
            }
            .frame(height: 104).steelTraced(duration: 0.8).accessibilityHidden(true)
            SteelBeside(alignment: .top) {
                ForEach(plates) { plate in
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(SteelBodyWords.number(plate.kilos, digits: 1)) kg").font(SteelType.font(19, weight: .semibold))
                        HStack(spacing: 5) {
                            Circle().fill(plate.ink.color).frame(width: 8, height: 8).accessibilityHidden(true)
                            Text(plate.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
