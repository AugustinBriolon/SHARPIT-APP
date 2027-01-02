import SwiftUI

/// Time under the finger (`docs/adr/0129`): one muscle's freshness through the days around, what was done standing on it, what
/// is planned dotted ahead. Slid, the body above takes the colours of that moment.
struct SteelMuscleRail: View {
    let course: SteelMuscleCourse
    let muscle: String
    /// Nil at now.
    @Binding var moment: Date?
    @State private var width: CGFloat = 1
    @State private var isHeld = false

    private static let height: CGFloat = 78, marks: CGFloat = 26

    /// The lowest the rail has to show, never closer than two fifths: a light week must not read as a fall.
    private var floor: Double { Double(min(40, (course.freshness[muscle]?.min() ?? 40) - 6)) }
    private var at: Date { moment ?? course.now }

    private func x(_ date: Date) -> CGFloat { width * date.timeIntervalSince(course.span.lowerBound) / course.span.upperBound.timeIntervalSince(course.span.lowerBound) }
    private func y(_ percent: Double) -> CGFloat { 8 + (Self.height - 16) * (100 - percent) / (100 - floor) }

    var body: some View {
        let percent = course.percent(muscle, at: at) ?? 100
        VStack(spacing: SharpitSpacing.xxs) {
            curve.overlay(alignment: .topLeading) {
                ZStack {
                    SharpitColor.slate.opacity(0.4).frame(width: 1.5, height: Self.height).position(x: x(at), y: Self.height / 2)
                    SteelGrip(isHeld: isHeld, diameter: 26).overlay { Circle().fill(SteelColor.heat(SteelFreshness.heat(percent))).frame(width: 12, height: 12) }.position(x: x(at), y: y(Double(percent)))
                }
                .frame(width: width, height: Self.height)
            }
            sessions
            days
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .contentShape(.rect)
        .onTapGesture { point in slide(to: point.x) }
        .gesture(SteelReadingPan { x in
            if let x { slide(to: x) }
            if isHeld != (x != nil) { isHeld = x != nil }
        })
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Tes muscles dans le temps"))
        .accessibilityValue("\(SteelMuscleWords.moment(at, from: course.now)), \(ExerciseAnatomy.muscle(muscle)) \(percent) %")
        .accessibilityAdjustableAction { direction in go(to: at.addingTimeInterval((direction == .increment ? 6 : -6) * 3_600)) }
    }

    private var curve: some View {
        Canvas { context, size in
            guard let values = course.freshness[muscle] else { return }
            let points = zip(course.times, values).map { (date: $0, place: CGPoint(x: x($0), y: y(Double($1)))) }
            let stops = stride(from: 100, through: Int(floor), by: -10).map { Gradient.Stop(color: SteelColor.heat(SteelFreshness.heat($0)), location: (100 - Double($0)) / (100 - floor)) }
            let ink = GraphicsContext.Shading.linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: 0, y: y(100)), endPoint: CGPoint(x: 0, y: y(floor)))
            func line(_ places: [CGPoint]) -> Path { Path { $0.addLines(places) } }
            let ready = y(Double(SteelMuscleCourse.ready))
            context.stroke(line([CGPoint(x: 0, y: ready), CGPoint(x: size.width, y: ready)]), with: .color(SharpitColor.slate.opacity(0.4)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
            context.draw(Text("en forme").font(SteelType.fixed(12)).foregroundStyle(SharpitColor.slate), at: CGPoint(x: 0, y: ready + 2), anchor: .topLeading)
            context.stroke(line(points.filter { $0.date <= course.now }.map(\.place)), with: ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            context.stroke(line(points.filter { $0.date >= course.now }.map(\.place)), with: ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [0.1, 7]))
        }
        .frame(height: Self.height)
        .steelTraced()
        .accessibilityHidden(true)
    }

    /// Done, a session is filled; planned, it is only drawn round.
    private var sessions: some View {
        ZStack {
            ForEach(course.shown.filter { !$0.doses.isEmpty }) { session in
                let ink = session.type.steelInk.color
                Image(systemName: session.type.steelSymbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(session.isPlanned ? ink : .white)
                    .frame(width: 24, height: 24)
                    .background { if session.isPlanned { Circle().strokeBorder(ink, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5])) } else { Circle().fill(ink) } }
                    .position(x: min(width - 12, max(12, x(session.at))), y: Self.marks / 2)
            }
        }
        .frame(height: Self.marks)
    }

    private var days: some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { index in
                let day = course.span.lowerBound.addingTimeInterval((Double(index) + 0.5) * 86_400), isShown = SteelMuscleCourse.calendar.isDate(day, inSameDayAs: at)
                Text(day.formatted(Date.FormatStyle(locale: AppLanguage.locale, calendar: SteelMuscleCourse.calendar, timeZone: .gmt).weekday(.abbreviated)))
                    .font(SteelType.fixed(12, weight: isShown ? .semibold : .regular)).foregroundStyle(isShown ? Color.primary : SharpitColor.slate).frame(maxWidth: .infinity)
            }
        }
    }

    private func slide(to x: CGFloat) {
        let span = course.span, seconds = span.upperBound.timeIntervalSince(span.lowerBound), asked = span.lowerBound.addingTimeInterval(seconds * min(1, max(0, x / max(1, width))))
        // Now is a place one comes back to: it holds the finger a little.
        go(to: abs(self.x(asked) - self.x(course.now)) < 8 ? course.now : asked)
    }

    private func go(to asked: Date) {
        let before = at, next = min(course.span.upperBound, max(course.span.lowerBound, asked))
        guard next != before else { return }
        if (course.shown.map(\.at) + [course.now]).contains(where: { (before < $0) != (next < $0) }) { SharpitHaptics.play(.notch(major: false)) }
        moment = next == course.now ? nil : next
    }
}
