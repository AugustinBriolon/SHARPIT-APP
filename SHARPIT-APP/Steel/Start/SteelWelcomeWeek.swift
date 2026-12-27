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
        .init(days: [.init(sport: .run, load: 0.44), .rest(), .init(sport: .bike, load: 0.82), .init(sport: .swim, load: 0.36), .rest(), .init(sport: .hike, load: 0.74), .rest(0.18)], missed: 3, again: 4),
        .init(days: [.init(sport: .swim, load: 0.38), .init(sport: .strength, load: 0.32), .init(sport: .run, load: 0.86), .rest(), .init(sport: .bike, load: 0.5), .rest(0.12), .init(sport: .run, load: 0.7)], missed: 2, again: 3),
    ]

    /// The sessions touched, and how far each has gone to its new day, from 0 to 1.
    var touched: [Int: Double] = [:]

    private static func split(_ day: Int) -> (week: Week, first: Int, index: Int) {
        let week = Int((Double(day) / 7).rounded(.down)), count = weeks.count
        return (weeks[((week % count) + count) % count], week * 7, day - week * 7)
    }

    static func planned(_ day: Int) -> Day {
        let (week, _, index) = split(day)
        return week.days[index]
    }

    /// Where a session goes once it is missed; nil where the plan moves nothing.
    func again(_ day: Int) -> Int? {
        let (week, first, index) = Self.split(day)
        if index == week.missed { return first + week.again }
        guard touched[day] != nil else { return nil }
        // The first rest day that nothing else has been given.
        return (day + 1...day + 14).first { next in
            Self.planned(next).sport == nil && !Self.isPromised(next) && !touched.keys.contains { $0 < day && again($0) == next }
        }
    }

    private static func isPromised(_ day: Int) -> Bool {
        let (week, _, index) = split(day)
        return index == week.again
    }

    /// Whether a touch can miss it: any session still on its day.
    func canMiss(_ day: Int, at middle: Double) -> Bool { Self.planned(day).sport != nil && gone(day, at: middle) == 0 && touched[day] == nil }

    /// How far a session has left its day: what the plan misses by itself goes as it passes the middle.
    func gone(_ day: Int, at middle: Double) -> Double {
        if let touched = touched[day] { return Self.smooth(touched / 0.3) }
        return again(day) == nil ? 0 : Self.smooth((middle - Double(day) + 0.25) / 0.4)
    }

    func moved(_ day: Int, at middle: Double) -> Double {
        if let touched = touched[day] { return Self.smooth((touched - 0.35) / 0.65) }
        return again(day) == nil ? 0 : Self.smooth((middle - Double(day) - 0.35) / 0.8)
    }

    /// What a day asks, with what left it and what came.
    func load(_ day: Int, at middle: Double) -> Double {
        let here = Self.planned(day)
        if here.sport != nil { return here.load + (0.12 - here.load) * gone(day, at: middle) }
        guard let from = (day - 14..<day).last(where: { again($0) == day }) else { return here.load }
        return here.load + (Self.planned(from).load - here.load) * moved(from, at: middle)
    }

    static func smooth(_ share: Double) -> Double {
        let share = min(1, max(0, share))
        return share * share * (3 - 2 * share)
    }
}

/// Where the plan is: it goes by itself, follows the finger, and keeps its momentum once let go.
nonisolated struct SteelDrift: Equatable, Sendable {
    /// Days a second, left alone.
    static let pace = 0.42
    private static let calm = 0.55

    private(set) var place: Double
    private var since: Double
    private var push: Double
    private let pace: Double

    init(place: Double = 0, at time: Double = 0, speed: Double = 0, pace: Double = SteelDrift.pace) {
        (self.place, since, push, self.pace) = (place, time, speed - pace, pace)
    }

    func place(at time: Double) -> Double {
        let passed = max(0, time - since)
        return place + pace * passed + push * Self.calm * (1 - exp(-passed / Self.calm))
    }
}

struct SteelWelcomeWeek: View {
    /// Where the days are read, on the screen: the drawing itself goes from its top to under the words.
    let rows: ClosedRange<CGFloat>

    @State private var drift = SteelDrift(place: -1.4)
    /// The place under the finger, and where it was when the finger came.
    @State private var held: (from: Double, now: Double)?
    @GestureState private var isDown = false
    @State private var touches: [Int: Date] = [:]
    @State private var began: Date = .now
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let row: CGFloat = 76
    /// The day read, a little over the middle.
    private var middle: CGFloat { rows.lowerBound + (rows.upperBound - rows.lowerBound) * 0.46 }

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation) { line in
                let time = line.date.timeIntervalSince(began), place = held?.now ?? drift.place(at: time)
                let plan = SteelEndlessPlan(touched: touches.mapValues { min(1, max(0, line.date.timeIntervalSince($0) / 1.5)) })
                let first = Int((place - Double(middle / Self.row)).rounded(.down)) - 1, last = Int((place + Double((proxy.size.height - middle) / Self.row)).rounded(.up)) + 1
                let loads = (first...last).map { plan.load($0, at: place) }
                scene(plan, place: place, first: first, loads: loads, size: proxy.size)
            }
            .contentShape(.rect)
            .gesture(slide)
            .simultaneousGesture(SpatialTapGesture().onEnded { miss(at: $0.location.y) })
            // A gesture the system takes away ends without a word.
            .onChange(of: isDown) { _, isDown in if !isDown, let held { release(held.now, speed: 0) } }
        }
        .onAppear { if reduceMotion { drift = SteelDrift(place: 0, pace: 0) } }
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // a drawing
        .accessibilityHidden(true)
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
        guard SteelEndlessPlan(touched: touches.mapValues { _ in 1 }).canMiss(day, at: place) else { return }
        touches[day] = .now
    }

    // MARK: - The drawing

    private func y(_ day: Double, _ place: Double) -> CGFloat { middle + CGFloat(day - place) * Self.row }

    private func across(_ day: Double, first: Int, loads: [Double], width: CGFloat) -> CGFloat {
        let at = min(Double(loads.count - 1), max(0, day - Double(first))), low = min(loads.count - 2, Int(at))
        return width * (0.13 + 0.42 * (loads[low] + (loads[low + 1] - loads[low]) * SteelEndlessPlan.smooth(at - Double(low))))
    }

    /// 1 on the day read, 0 a day and a half away.
    private func near(_ day: Double, _ place: Double) -> Double { exp(-pow((day - place) / 0.8, 2)) }

    /// What stands on the line leaves before the bar and before the words.
    private func shown(_ y: CGFloat) -> Double {
        SteelEndlessPlan.smooth(Double((y - rows.lowerBound) / 60)) * SteelEndlessPlan.smooth(Double((rows.upperBound - y) / 50))
    }

    private func scene(_ plan: SteelEndlessPlan, place: Double, first: Int, loads: [Double], size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            relief(place: place, first: first, loads: loads)
            ForEach(Array(loads.indices), id: \.self) { index in
                let day = first + index, y = y(Double(day), place), near = near(Double(day), place)
                Text(Self.name(of: day)).font(SteelType.fixed(30, weight: .semibold)).tracking(-0.6).fixedSize()
                    .scaleEffect(0.5 + 0.5 * near, anchor: .trailing)
                    .opacity((0.4 + 0.6 * near) * shown(y))
                    .frame(width: size.width - 24, height: Self.row, alignment: .trailing)
                    .offset(y: y - Self.row / 2)
                if SteelEndlessPlan.planned(day).sport == nil {
                    Circle().fill(SteelColor.plate).strokeBorder(SteelColor.line(0.34 + 0.6 * loads[index], isDark: colorScheme == .dark), lineWidth: 3).frame(width: 14, height: 14)
                        .position(x: across(Double(day), first: first, loads: loads, width: size.width), y: y)
                        .opacity(shown(y))
                }
            }
            .allowsHitTesting(false)
            ForEach(Array(loads.indices), id: \.self) { index in
                let day = first + index
                if let sport = SteelEndlessPlan.planned(day).sport {
                    let moved = plan.moved(day, at: place), stand = Double(day) + Double((plan.again(day) ?? day) - day) * moved
                    let gone = plan.gone(day, at: place) * (1 - SteelEndlessPlan.smooth((moved - 0.6) / 0.4)), y = y(stand, place)
                    ball(sport, gone: gone, near: near(stand, place))
                        .position(x: across(stand, first: first, loads: loads, width: size.width), y: y)
                        .opacity(shown(y))
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Its colour, or bare once missed.
    private func ball(_ sport: V1ActivityType, gone: Double, near: Double) -> some View {
        ZStack {
            SteelKnob(symbol: sport.steelSymbol, tint: nil, ink: SharpitColor.slate, diameter: 60).opacity(gone)
            SteelKnob(symbol: sport.steelSymbol, tint: sport.steelInk.color, diameter: 60).opacity(1 - gone)
        }
        .scaleEffect((0.72 + 0.28 * near) * (1 - 0.16 * gone))
        .frame(width: 64, height: 64)
    }

    /// The load as a relief: the same shore three times, each a little further in, warm where a day asks much.
    private func relief(place: Double, first: Int, loads: [Double]) -> some View {
        Canvas { context, size in
            let isDark = colorScheme == .dark
            var shore: [CGPoint] = []
            for y in stride(from: 0, through: size.height, by: 4) {
                shore.append(CGPoint(x: across(place + Double((y - middle) / Self.row), first: first, loads: loads, width: size.width), y: y))
            }
            let top = y(Double(first), place), foot = y(Double(first + loads.count - 1), place)
            let warmth = GraphicsContext.Shading.linearGradient(
                Gradient(stops: loads.enumerated().map { .init(color: SteelColor.line(0.34 + 0.62 * $1, isDark: isDark), location: Double($0) / Double(loads.count - 1)) }),
                startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: foot)
            )
            for (share, strength) in [(1.0, 0.34), (0.7, 0.38), (0.42, 0.46)] {
                var land = Path()
                land.move(to: .zero)
                for point in shore { land.addLine(to: CGPoint(x: point.x * share, y: point.y)) }
                land.addLine(to: CGPoint(x: 0, y: size.height))
                land.closeSubpath()
                context.drawLayer { layer in
                    layer.opacity = strength
                    layer.fill(land, with: warmth)
                }
            }
            var line = Path()
            line.addLines(shore)
            context.drawLayer { layer in
                layer.opacity = 0.2
                layer.stroke(line, with: warmth, style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round))
            }
            context.stroke(line, with: warmth, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        }
        // It leaves before the words begin.
        .mask {
            VStack(spacing: 0) {
                Color.black.frame(height: rows.upperBound - 70)
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 90)
                Spacer(minLength: 0)
            }
        }
        .allowsHitTesting(false)
    }

    private static let names: [String] = {
        let monday = Calendar(identifier: .iso8601).date(from: DateComponents(weekOfYear: 2, yearForWeekOfYear: 2027)) ?? .now
        return (0..<7).map { monday.addingTimeInterval(Double($0) * 86_400 + 43_200).sharpitFormatted(.dateTime.weekday(.wide)).capitalizedFirst }
    }()

    private static func name(of day: Int) -> String { names[((day % 7) + 7) % 7] }
}
