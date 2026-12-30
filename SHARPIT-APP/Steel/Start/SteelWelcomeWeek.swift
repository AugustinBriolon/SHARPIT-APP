import SwiftUI

/// A plan without end, a day a row: weeks that are never the same twice in a row, each with a session missed
/// that finds another day. Everything is a function of the place, so a finger can take it back and forth.
nonisolated struct SteelEndlessPlan: Sendable {
    struct Day: Equatable, Sendable {
        var sport: V1ActivityType?
        var load: Double

        static func rest(_ load: Double = 0.1) -> Day { Day(sport: nil, load: load) }
    }

    private struct Week: Sendable {
        let days: [Day]
        /// The day that is missed, and the rest day that takes it in.
        let missed: Int, again: Int
    }

    private static let weeks: [Week] = [
        .init(days: [.init(sport: .swim, load: 0.42), .init(sport: .bike, load: 0.7), .rest(), .init(sport: .run, load: 0.55), .rest(0.16), .init(sport: .bike, load: 1), .rest()], missed: 1, again: 2),
        .init(days: [.init(sport: .strength, load: 0.34), .init(sport: .run, load: 0.78), .init(sport: .swim, load: 0.46), .rest(), .init(sport: .run, load: 0.4), .rest(0.14), .init(sport: .bike, load: 0.92)], missed: 2, again: 3),
        .init(days: [.rest(), .init(sport: .swim, load: 0.5), .init(sport: .bike, load: 0.62), .init(sport: .strength, load: 0.3), .rest(0.12), .init(sport: .run, load: 0.96), .rest()], missed: 2, again: 4),
        .init(days: [.init(sport: .strength, load: 0.44), .rest(), .init(sport: .bike, load: 0.82), .init(sport: .swim, load: 0.36), .rest(), .init(sport: .run, load: 0.74), .rest(0.18)], missed: 3, again: 4),
        .init(days: [.init(sport: .swim, load: 0.38), .init(sport: .strength, load: 0.32), .init(sport: .run, load: 0.86), .rest(), .init(sport: .bike, load: 0.5), .rest(0.12), .init(sport: .run, load: 0.7)], missed: 2, again: 3),
    ]

    /// The sessions missed, and how far each has gone to its new day, from 0 to 1.
    var missed: [Int: Double] = [:]

    private static func split(_ day: Int) -> (week: Week, first: Int, index: Int) {
        let week = Int((Double(day) / 7).rounded(.down)), count = weeks.count
        return (weeks[((week % count) + count) % count], week * 7, day - week * 7)
    }

    static func planned(_ day: Int) -> Day {
        let (week, _, index) = split(day)
        return week.days[index]
    }

    /// The rest day that takes a missed session in; nil where there is no session.
    func again(_ day: Int) -> Int? {
        let (week, first, index) = Self.split(day)
        if index == week.missed { return first + week.again }
        guard missed[day] != nil else { return nil }
        // The first rest day that nothing else has been given.
        return (day + 1...day + 14).first { next in
            Self.planned(next).sport == nil && !Self.isPromised(next) && !missed.keys.contains { $0 < day && again($0) == next }
        }
    }

    private static func isPromised(_ day: Int) -> Bool {
        let (week, _, index) = split(day)
        return index == week.again
    }

    /// Whether a touch can miss it: any session still on its day.
    func canMiss(_ day: Int) -> Bool { Self.planned(day).sport != nil && missed[day] == nil }

    /// The session the plan misses by itself as it is read.
    func due(at place: Double) -> Int? {
        let day = Int(place.rounded()), (week, _, index) = Self.split(day)
        return index == week.missed && canMiss(day) ? day : nil
    }

    /// How far a session has lost its colour.
    func gone(_ day: Int) -> Double { Self.smooth((missed[day] ?? 0) / 0.3) }

    func moved(_ day: Int) -> Double { Self.smooth(((missed[day] ?? 0) - 0.35) / 0.65) }

    /// What a day asks, with what left it and what came.
    func load(_ day: Int) -> Double {
        let here = Self.planned(day)
        if here.sport != nil { return here.load + (0.12 - here.load) * moved(day) }
        guard let from = arrival(on: day) else { return here.load }
        return here.load + (Self.planned(from).load - here.load) * moved(from)
    }

    /// The missed session a rest day takes in.
    func arrival(on day: Int) -> Int? { (day - 14..<day).last { missed[$0] != nil && again($0) == day } }

    static func smooth(_ share: Double) -> Double {
        let share = min(1, max(0, share))
        return share * share * (3 - 2 * share)
    }
}

/// Where the plan is: it goes by itself, follows the finger, and keeps its momentum once let go.
nonisolated struct SteelDrift: Equatable, Sendable {
    /// Days a second, left alone.
    static let pace = 0.42
    /// A throw crosses a few days, never whole weeks.
    static let fastest = 7.0
    private static let calm = 0.55

    private(set) var place: Double
    private var since: Double
    private var push: Double
    private let pace: Double

    init(place: Double = 0, at time: Double = 0, speed: Double = 0, pace: Double = SteelDrift.pace) {
        (self.place, since, push, self.pace) = (place, time, min(Self.fastest, max(-Self.fastest, speed)) - pace, pace)
    }

    func place(at time: Double) -> Double {
        let passed = max(0, time - since)
        return place + pace * passed + push * Self.calm * (1 - exp(-passed / Self.calm))
    }
}

/// The line of the plan: it goes through every day without a corner, and never past the load of one.
nonisolated struct SteelShore: Sendable {
    private let values: [Double], slopes: [Double]

    init(_ values: [Double]) {
        self.values = values
        slopes = values.indices.map { index in
            guard index > 0, index < values.count - 1 else { return 0 }
            let before = values[index] - values[index - 1], after = values[index + 1] - values[index]
            return before * after <= 0 ? 0 : 2 * before * after / (before + after)
        }
    }

    func value(at place: Double) -> Double {
        let place = min(Double(values.count - 1), max(0, place)), low = min(values.count - 2, Int(place)), t = place - Double(low)
        let (a, b) = (values[low], values[low + 1]), span = t * t * (3 - 2 * t)
        return a + (b - a) * span + slopes[low] * t * (1 - t) * (1 - t) - slopes[low + 1] * t * t * (1 - t)
    }
}

struct SteelWelcomeWeek: View {
    /// Where the days are read, on the screen: the drawing itself goes from its top to under the words.
    let rows: ClosedRange<CGFloat>

    @State private var drift = SteelDrift(place: -1.4)
    /// The place under the finger, and where it was when the finger came.
    @State private var held: (from: Double, now: Double)?
    @GestureState private var isDown = false
    @State private var misses: [Int: Date] = [:]
    @State private var began: Date = .now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let row: CGFloat = 76, ball: CGFloat = 56
    /// The day read, a little over the middle.
    private var middle: CGFloat { rows.lowerBound + (rows.upperBound - rows.lowerBound) * 0.46 }

    var body: some View {
        TimelineView(.animation) { line in
            let place = held?.now ?? drift.place(at: line.date.timeIntervalSince(began)), plan = plan(at: line.date)
            // One drawing: two would not always reach the screen on the same frame.
            Canvas { context, size in draw(plan, at: place, in: &context, size: size) }
                .onChange(of: plan.due(at: place)) { _, day in if let day, held == nil { misses[day] = .now } }
                .onChange(of: held == nil) { _, isFree in if isFree, let day = plan.due(at: place) { misses[day] = .now } }
        }
        .mask { edges }
        .contentShape(.rect)
        .gesture(slide)
        .simultaneousGesture(SpatialTapGesture().onEnded { miss(at: $0.location.y) })
        // A gesture the system takes away ends without a word; one that ends well has been let go by then.
        .onChange(of: isDown) { _, isDown in if !isDown { Task { if let held { release(held.now, speed: 0) } } } }
        .onAppear { if reduceMotion { drift = SteelDrift(place: 0, pace: 0) } }
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // a drawing
        .accessibilityHidden(true)
    }

    private func plan(at date: Date) -> SteelEndlessPlan {
        SteelEndlessPlan(missed: misses.mapValues { min(1, max(0, date.timeIntervalSince($0) / 1.6)) })
    }

    /// It comes from under the name of the app and leaves before the words.
    private var edges: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: max(0, rows.lowerBound - 50))
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 90)
            Color.black.frame(height: max(0, rows.upperBound - rows.lowerBound - 120))
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 80)
            Spacer(minLength: 0)
        }
    }

    // MARK: - The finger

    private var slide: some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($isDown) { _, isDown, _ in isDown = true }
            .onChanged { touch in
                let time = Date.now.timeIntervalSince(began), from = held?.from ?? drift.place(at: time) + Double(touch.translation.height / Self.row)
                let next = from - Double(touch.translation.height / Self.row)
                if let held, Int(held.now.rounded()) != Int(next.rounded()) { SharpitHaptics.play(.notch(major: false)) }
                held = (from, next)
            }
            .onEnded { touch in
                guard let held else { return }
                release(held.now, speed: Double(-touch.velocity.height / Self.row))
            }
    }

    private func release(_ place: Double, speed: Double) {
        drift = SteelDrift(place: place, at: Date.now.timeIntervalSince(began), speed: speed, pace: reduceMotion ? 0 : SteelDrift.pace)
        held = nil
    }

    /// The whole row answers: a ball that moves is hard to aim at.
    private func miss(at y: CGFloat) {
        guard rows.contains(y) else { return }
        let place = held?.now ?? drift.place(at: Date.now.timeIntervalSince(began)), day = Int((place + Double((y - middle) / Self.row)).rounded())
        if plan(at: .now).canMiss(day) { misses[day] = .now }
    }

    // MARK: - The drawing

    /// 1 on the day read, 0 a day and a half away.
    private func near(_ day: Double, _ place: Double) -> Double { exp(-pow((day - place) / 0.8, 2)) }

    private struct Session {
        let sign: String, tint: Color, at: CGPoint, near: Double, gone: Double, isMoving: Bool
    }

    private func draw(_ plan: SteelEndlessPlan, at place: Double, in context: inout GraphicsContext, size: CGSize) {
        let first = Int((place - Double(middle / Self.row)).rounded(.down)) - 2, last = Int((place + Double((size.height - middle) / Self.row)).rounded(.up)) + 2
        let shore = SteelShore((first...last).map { plan.load($0) })
        func y(_ day: Double) -> CGFloat { middle + CGFloat(day - place) * Self.row }
        func point(_ day: Double) -> CGPoint { CGPoint(x: size.width * (0.15 + 0.38 * shore.value(at: day - Double(first))), y: y(day)) }

        let sessions = (first...last).compactMap { day -> Session? in
            guard let sport = SteelEndlessPlan.planned(day).sport else { return nil }
            let moved = plan.moved(day), leap = Double((plan.again(day) ?? day) - day), stand = Double(day) + leap * moved
            var at = point(stand)
            // It goes round what stands between its two days.
            at.x += CGFloat(sin(.pi * moved) * (leap > 1 ? 62 : 26))
            return Session(sign: sport.steelSymbol, tint: sport.steelInk.color, at: at, near: near(stand, place), gone: plan.gone(day) * (1 - SteelEndlessPlan.smooth((moved - 0.6) / 0.4)), isMoving: moved > 0 && moved < 1)
        }

        var line = Path()
        line.addLines(stride(from: Double(first), through: Double(last), by: 0.04).map(point))
        light(sessions, along: line, in: context, size: size)
        for day in first...last {
            let near = near(Double(day), place)
            rest(at: point(Double(day)), shown: SteelEndlessPlan.planned(day).sport == nil ? 1 - (plan.arrival(on: day).map(plan.moved) ?? 0) : plan.moved(day), in: context)
            name(of: day, at: CGPoint(x: size.width - 24, y: y(Double(day))), near: near, in: context)
        }
        for session in sessions.sorted(by: { !$0.isMoving && $1.isMoving }) { ball(session, in: context) }
    }

    /// Each session lights the land under the line, and its light goes where it goes.
    private func light(_ sessions: [Session], along line: Path, in context: GraphicsContext, size: CGSize) {
        var land = line
        land.addLine(to: CGPoint(x: 0, y: land.currentPoint?.y ?? size.height))
        land.addLine(to: CGPoint(x: 0, y: line.boundingRect.minY))
        land.closeSubpath()
        func shading(_ session: Session, reach: CGFloat, strength: Double) -> GraphicsContext.Shading {
            .radialGradient(Gradient(colors: [session.tint.opacity(strength * (1 - session.gone)), session.tint.opacity(0)]), center: session.at, startRadius: 0, endRadius: reach)
        }
        var inland = context
        inland.clip(to: land)
        for session in sessions {
            let reach: CGFloat = 170
            inland.fill(Path(CGRect(x: session.at.x - reach, y: session.at.y - reach, width: reach * 2, height: reach * 2)), with: shading(session, reach: reach, strength: 0.5))
        }
        let stroke = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
        context.stroke(line, with: .color(SharpitColor.slate.opacity(0.35)), style: stroke)
        for session in sessions { context.stroke(line, with: shading(session, reach: 74, strength: 1), style: stroke) }
    }

    private func rest(at point: CGPoint, shown: Double, in context: GraphicsContext) {
        guard shown > 0.01 else { return }
        var context = context
        context.opacity = shown
        context.fill(Path(ellipseIn: CGRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18)), with: .color(SharpitColor.card))
        context.fill(Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)), with: .color(SharpitColor.slate.opacity(0.6)))
    }

    private func name(of day: Int, at point: CGPoint, near: Double, in context: GraphicsContext) {
        var context = context
        // The name of the app stands above, on the same side.
        context.opacity = (0.35 + 0.65 * near) * SteelEndlessPlan.smooth(Double((point.y - rows.lowerBound - 14) / 40))
        context.translateBy(x: point.x, y: point.y)
        context.scaleBy(x: 0.55 + 0.45 * near, y: 0.55 + 0.45 * near)
        context.draw(Text(Self.name(of: day)).font(SteelType.fixed(34, weight: .semibold)).tracking(-0.6).foregroundStyle(SharpitColor.foreground), at: .zero, anchor: .trailing)
    }

    /// Its colour, or a bare ring once missed.
    private func ball(_ session: Session, in context: GraphicsContext) {
        var context = context
        let scale = (0.7 + 0.3 * session.near) * (1 - 0.14 * session.gone), half = Self.ball / 2
        context.translateBy(x: session.at.x, y: session.at.y)
        context.scaleBy(x: scale, y: scale)
        let round = Path(ellipseIn: CGRect(x: -half, y: -half, width: Self.ball, height: Self.ball))
        // A rim of the page keeps it clear of the line.
        context.fill(Path(ellipseIn: CGRect(x: -half - 5, y: -half - 5, width: Self.ball + 10, height: Self.ball + 10)), with: .color(SharpitColor.card))
        context.stroke(Path(ellipseIn: CGRect(x: -half + 1.5, y: -half + 1.5, width: Self.ball - 3, height: Self.ball - 3)), with: .color(SharpitColor.slate.opacity(0.6 * session.gone)), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [5, 7]))
        context.fill(round, with: .color(session.tint.opacity(1 - session.gone)))
        func sign(_ ink: Color) -> Text { Text(Image(systemName: session.sign)).font(.system(size: 24, weight: .semibold)).foregroundStyle(ink) }
        context.draw(sign(SharpitColor.slate.opacity(session.gone)), at: .zero)
        context.draw(sign(.white.opacity(1 - session.gone)), at: .zero)
    }

    private static let names: [String] = {
        let monday = Calendar(identifier: .iso8601).date(from: DateComponents(weekOfYear: 2, yearForWeekOfYear: 2027)) ?? .now
        return (0..<7).map { monday.addingTimeInterval(Double($0) * 86_400 + 43_200).sharpitFormatted(.dateTime.weekday(.wide)).capitalizedFirst }
    }()

    private static func name(of day: Int) -> String { names[((day % 7) + 7) % 7] }
}
