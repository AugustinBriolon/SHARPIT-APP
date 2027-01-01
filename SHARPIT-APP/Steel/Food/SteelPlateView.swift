import SwiftUI

// The day's meals as a plate seen from above (`docs/adr/0126`): each food logged takes its place on it, as large as its energy.

/// Where the foods of a plate lie. The day's whole goal covers it; past the goal, the day itself does.
nonisolated enum SteelServing {
    struct Food: Equatable, Identifiable {
        let id: String
        let name: String
        let kcal: Double
        let kind: SteelMacros.Kind

        init(id: String, name: String, macros: SteelMacros) {
            (self.id, self.name, kcal) = (id, name, macros.kcal)
            kind = SteelMacros.Kind.allCases.max { macros[$0] * $0.kcalPerGram < macros[$1] * $1.kcalPerGram } ?? .carbs
        }

        init(_ entry: V1FoodLogEntry) { self.init(id: entry.id, name: entry.name, macros: SteelMacros([entry])) }
    }

    static func foods(of meal: V1NutritionMeal) -> [Food] {
        meal.entries.enumerated().map { index, entry in Food(id: "\(meal.name)-\(index)", name: entry.name, macros: SteelMacros(kcal: entry.calories, carbs: entry.carbs, protein: entry.protein, fat: entry.fat)) }
    }

    struct Spot: Equatable {
        var centre: CGPoint
        let radius: CGFloat
    }

    /// Circles cannot cover a plate: two thirds of it is as full as it gets.
    private static let fill = 0.66
    /// Under it a picture cannot be made out.
    private static let least = 0.1

    /// Around the middle of a plate of radius 1, in the order given. The same foods always lie the same way.
    static func laid(_ kcals: [Double], goal: Double) -> [Spot] {
        guard !kcals.isEmpty else { return [] }
        let whole = max(goal, kcals.reduce(0, +), 1)
        var radii = kcals.map { max(least, (max(0, $0) / whole * fill).squareRoot()) }
        let covered = radii.reduce(0) { $0 + $1 * $1 }
        if covered > fill { radii = radii.map { $0 * (fill / covered).squareRoot() } }
        // Two large dishes may be too wide side by side: everything shrinks together until all of it holds.
        for _ in 0..<12 {
            let spots = settled(radii)
            if holds(spots) { return spots }
            radii = radii.map { $0 * 0.95 }
        }
        return settled(radii)
    }

    /// Inside the plate and apart, but for a hair.
    private static func holds(_ spots: [Spot]) -> Bool {
        spots.indices.allSatisfy { one in
            hypot(spots[one].centre.x, spots[one].centre.y) + spots[one].radius <= 1 && spots.indices.dropFirst(one + 1).allSatisfy { other in
                hypot(spots[one].centre.x - spots[other].centre.x, spots[one].centre.y - spots[other].centre.y) >= (spots[one].radius + spots[other].radius) * 0.97
            }
        }
    }

    private static func settled(_ radii: [Double]) -> [Spot] {
        // The largest in the middle, the others turning around it, then pushed apart.
        let order = radii.indices.sorted { radii[$0] == radii[$1] ? $0 < $1 : radii[$0] > radii[$1] }
        var spots = radii.map { Spot(centre: .zero, radius: $0) }
        for (rank, index) in order.enumerated() {
            let away = 0.5 * (Double(rank) / Double(radii.count)).squareRoot(), turn = Double(rank) * 2.4
            spots[index].centre = CGPoint(x: away * cos(turn), y: away * sin(turn))
        }
        for _ in 0..<260 {
            for one in spots.indices {
                spots[one].centre.x *= 0.99
                spots[one].centre.y *= 0.99
                for other in 0..<one {
                    let dx = spots[one].centre.x - spots[other].centre.x, dy = spots[one].centre.y - spots[other].centre.y
                    let apart = max(0.0001, (dx * dx + dy * dy).squareRoot()), need = spots[one].radius + spots[other].radius + 0.016
                    guard apart < need else { continue }
                    let push = (need - apart) / 2 / apart
                    spots[one].centre.x += dx * push
                    spots[one].centre.y += dy * push
                    spots[other].centre.x -= dx * push
                    spots[other].centre.y -= dy * push
                }
                let out = (spots[one].centre.x * spots[one].centre.x + spots[one].centre.y * spots[one].centre.y).squareRoot(), most = 0.98 - spots[one].radius
                if out > most, most > 0 {
                    spots[one].centre.x *= most / out
                    spots[one].centre.y *= most / out
                }
            }
        }
        return spots
    }
}

/// A plate and what lies on it. A food added lands on it, the others make room.
struct SteelPlateView: View {
    let foods: [SteelServing.Food]
    /// What fills it.
    let goal: Double
    let side: CGFloat
    var isSmall = false
    @State private var spots: [SteelServing.Spot] = []
    @State private var laid: [Double] = []
    @State private var isServed = false
    @Environment(\.colorScheme) private var colorScheme

    /// The plate's own clay, light from above: the only colours here that are not the app's.
    private var rim: [Color] { colorScheme == .dark ? [Color(red: 0.42, green: 0.38, blue: 0.35), Color(red: 0.24, green: 0.22, blue: 0.19)] : [.white, Color(red: 0.94, green: 0.92, blue: 0.89)] }
    private var well: [Color] { colorScheme == .dark ? [Color(red: 0.29, green: 0.27, blue: 0.24), Color(red: 0.2, green: 0.18, blue: 0.16)] : [Color(red: 0.98, green: 0.97, blue: 0.96), Color(red: 0.94, green: 0.91, blue: 0.87)] }
    private var inner: CGFloat { side / 2 * (isSmall ? 0.94 : 0.8) }

    var body: some View {
        // Read here so that the first frame is already laid.
        let kcals = foods.map(\.kcal), spots = laid == kcals ? spots : SteelServing.laid(kcals, goal: goal)
        ZStack {
            Circle().fill(RadialGradient(colors: rim, center: UnitPoint(x: 0.42, y: 0.34), startRadius: 0, endRadius: side * 0.75))
                .shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.16), radius: isSmall ? 3 : 22, y: isSmall ? 1 : 15)
                .overlay { if !isSmall { Circle().strokeBorder(.white.opacity(colorScheme == .dark ? 0.3 : 0.9), lineWidth: 1.2) } }
            Circle().fill(RadialGradient(colors: well, center: UnitPoint(x: 0.58, y: 0.66), startRadius: 0, endRadius: side * 0.6)).frame(width: inner * 2, height: inner * 2)
            ForEach(Array(zip(foods, spots).enumerated()), id: \.element.0.id) { index, served in
                food(served.0, radius: served.1.radius * inner)
                    .scaleEffect(isServed || isSmall ? 1 : 0.01)
                    .animation(SharpitMotion.gated(.spring(duration: 0.5, bounce: 0.35).delay(min(1.1, Double(index) * 0.07))), value: isServed)
                    .offset(x: served.1.centre.x * inner, y: served.1.centre.y * inner)
                    .transition(.scale(scale: 0.01).combined(with: .opacity))
            }
        }
        .frame(width: side, height: side)
        .animation(SharpitMotion.gated(.spring(duration: 0.5, bounce: 0.25)), value: foods)
        .onChange(of: kcals, initial: true) { _, next in (laid, self.spots) = (next, spots) }
        .steelSeen { isServed = true }
        .accessibilityHidden(true)
    }

    private func food(_ food: SteelServing.Food, radius: CGFloat) -> some View {
        let ink = food.kind.ink.color
        return ZStack {
            Circle().fill(ink.opacity(colorScheme == .dark ? 0.42 : 0.26))
            Circle().strokeBorder(ink.opacity(0.85), lineWidth: isSmall ? 0.8 : 1.5)
            if radius > 5 { Text(SteelFoodSigns.shared.sign(food.name)).font(.system(size: radius * 1.02)) }
        }
        .frame(width: radius * 2, height: radius * 2)
        .task(id: food.name) { SteelFoodSigns.shared.ask(food.name) }
    }
}

/// A meal nothing is written in: its place, waiting.
struct SteelPlatePlace: View {
    let side: CGFloat
    let isSkipped: Bool

    var body: some View {
        Circle().strokeBorder(SharpitColor.slate.opacity(0.8), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [0.5, 4]))
            .overlay { Image(systemName: isSkipped ? "forward.end" : "plus").font(.system(size: 15, weight: .medium)).foregroundStyle(SharpitColor.slate) }
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

/// A food the athlete comes back to, added in one touch.
struct SteelUsualFood: View {
    let food: V1FoodLogRecentFood
    let add: () -> Void
    @State private var isDone = false

    var body: some View {
        Button {
            add()
            withAnimation(.snappy(duration: 0.2)) { isDone = true }
            Task {
                try? await Task.sleep(for: .seconds(1.4))
                withAnimation(.snappy(duration: 0.3)) { isDone = false }
            }
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    Text(SteelFoodSigns.shared.sign(food.product.name)).opacity(isDone ? 0 : 1)
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).opacity(isDone ? 1 : 0)
                }
                Text(SteelFoodWords.brief(food.product.name)).fontWeight(.medium)
            }
            .font(SteelType.font(16)).lineLimit(1)
            .padding(.leading, 12).padding(.trailing, 15).frame(minHeight: 44)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .steelGlass()
        .disabled(isDone)
        .accessibilityLabel("Ajouter \(food.product.name)")
    }
}

/// Five weeks of days: the more was eaten, the larger the round; dotted, nothing was logged.
struct SteelFoodWeeks: View {
    let days: [(date: Date, kcal: Double?)]
    let goal: Double
    let shown: Date?

    var body: some View {
        let calendar = Calendar.current, first = days.first.map { (calendar.component(.weekday, from: $0.date) + 5) % 7 } ?? 0
        VStack(spacing: SharpitSpacing.xxs) {
            HStack(spacing: 0) {
                // Monday first, as the weeks of the plan.
                ForEach(0..<7, id: \.self) { index in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[(index + 1) % 7]).font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate).frame(maxWidth: .infinity)
                }
            }
            SteelLitCanvas { context, size in
                let wide = size.width / 7, ink = SteelInk.flame.color
                for (index, day) in days.enumerated() {
                    let place = index + first, middle = CGPoint(x: wide * (CGFloat(place % 7) + 0.5), y: 22 + 44 * CGFloat(place / 7))
                    func round(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius)) }
                    guard let kcal = day.kcal else {
                        context.stroke(round(14), with: .color(SharpitColor.slate.opacity(0.7)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [0.5, 3.6]))
                        continue
                    }
                    let isShown = shown.map { calendar.isDate($0, inSameDayAs: day.date) } == true
                    context.fill(round(14), with: .color(SharpitColor.slate.opacity(0.16)))
                    var lit = context
                    if isShown { lit.addFilter(.shadow(color: ink.opacity(0.6), radius: 6, y: 1)) }
                    lit.fill(round(14 * min(1.2, (kcal / max(1, goal)).squareRoot())), with: .color(ink.opacity(isShown ? 1 : 0.62)))
                }
            }
            .frame(height: 44 * CGFloat((days.count + first + 6) / 7))
            .steelTraced(.vertical)
        }
        .frame(maxWidth: 420)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Tes cinq semaines"))
        .accessibilityValue(String(localized: "\(days.filter { $0.kcal != nil }.count) jours notés sur \(days.count)"))
    }
}
