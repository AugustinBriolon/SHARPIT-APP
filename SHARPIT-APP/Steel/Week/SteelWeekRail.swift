import SwiftUI

/// Seven days on a straight length of the day's own track. A session still to do is moved to another
/// day by the finger.
struct SteelWeekRail: View {
    let sessions: [SteelSession]
    /// The dates of the week, Monday first.
    let days: [Date]
    /// 0 for Monday; negative when the week is ahead, past 6 when it is over.
    let today: Int
    /// Changes when the athlete says yes to the week.
    var cheer = 0
    let open: (SteelSession) -> Void
    let move: (SteelSession, Int) -> Void

    @State private var held: String?
    @State private var pull: CGFloat = 0
    @State private var isFilled = false

    private static let trackHeight: CGFloat = 104
    private static let seatHeight: CGFloat = 52

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { proxy in
                let width = proxy.size.width
                SteelFilledRail(filled: isFilled ? filled : 0, width: width, height: Self.trackHeight)
                .frame(width: width + 48, height: Self.trackHeight)
                .offset(x: -24, y: (Self.seatHeight - Self.trackHeight) / 2)
                .accessibilityHidden(true)
                ForEach(sessions) { seat($0, width: width) }
            }
            .frame(height: Self.seatHeight)
            .steelSeen { isFilled = true }
            .animation(SharpitMotion.gated(.smooth(duration: 0.8)), value: isFilled)
            .animation(SharpitMotion.gated(.smooth(duration: 0.5)), value: filled)
            labels
        }
    }

    /// The rail is filled up to the middle of today.
    private var filled: Double {
        switch today {
        case ..<0: 0
        case 0..<7: (Double(today) + 0.5) / 7
        default: 1
        }
    }

    private func seat(_ session: SteelSession, width: CGFloat) -> some View {
        let isHeld = held == session.id
        let place = SteelTrackGeometry.seat(ofDay: session.day, contentWidth: width) + SteelWeekReading.aside(session, among: sessions)
        return SteelSeat(look: session.look)
            .frame(width: 48, height: 48)
            .contentShape(.circle)
            .scaleEffect(isHeld ? 1.3 : 1)
            // A yes runs along the week, from Monday on.
            .keyframeAnimator(initialValue: 0.0, trigger: cheer) { ball, lift in ball.offset(y: -16 * lift).scaleEffect(1 + 0.16 * lift) } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0, duration: 0.01 + 0.07 * Double(session.day))
                    SpringKeyframe(SharpitMotion.reduceMotion ? 0 : 1, duration: 0.18)
                    SpringKeyframe(0, duration: 0.45, spring: .init(duration: 0.4, bounce: 0.45))
                }
            }
            .scaleEffect(isFilled ? 1 : 0.2)
            .opacity(isFilled ? 1 : 0)
            .animation(SharpitMotion.gated(.spring(duration: 0.45, bounce: 0.35).delay(Double(session.day) * 0.07)), value: isFilled)
            .offset(y: isHeld ? -9 : 0)
            .position(x: place + (isHeld ? pull : 0), y: Self.seatHeight / 2)
            .zIndex(isHeld ? 2 : 1)
            .gesture(grip(on: session, width: width), isEnabled: session.canMove && today < 7)
            .onTapGesture { open(session) }
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("\(name(of: session.day)), \(session.name)")
            .accessibilityValue(state(of: session))
            .accessibilityAdjustableAction { direction in
                guard session.canMove else { return }
                move(session, clamped(session.day + (direction == .increment ? 1 : -1)))
            }
    }

    private func grip(on session: SteelSession, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { touch in
                guard session.canMove else { return }
                if held == nil {
                    SharpitHaptics.prepare()
                    withAnimation(.snappy(duration: 0.2)) { held = session.id }
                }
                let before = day(under: session, pulled: pull, width: width)
                pull = touch.translation.width
                if day(under: session, pulled: pull, width: width) != before { SharpitHaptics.play(.notch(major: false)) }
            }
            .onEnded { _ in
                guard held == session.id else { return }
                let landed = day(under: session, pulled: pull, width: width)
                withAnimation(.spring(duration: 0.45, bounce: 0.2)) {
                    held = nil
                    pull = 0
                    if landed != session.day || session.state == .missed { move(session, landed) }
                }
            }
    }

    private func day(under session: SteelSession, pulled: CGFloat, width: CGFloat) -> Int {
        clamped(Int((SteelTrackGeometry.seat(ofDay: session.day, contentWidth: width) + pulled) / (width / 7)))
    }

    /// Never before today: a session is not planned in the past.
    private func clamped(_ day: Int) -> Int { min(6, max(max(0, today), day)) }

    private var labels: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, date in
                // The day opens what it holds first.
                Button { if let first = sessions.filter({ $0.day == index }).min(by: { ($0.hour ?? 24) < ($1.hour ?? 24) }) { open(first) } } label: {
                    VStack(spacing: 0) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: ""))
                            .font(SteelType.font(12, relativeTo: .caption))
                            .foregroundStyle(SharpitColor.slate)
                        Text(date.formatted(.dateTime.day()))
                            .font(SteelType.font(14, weight: index == today ? .bold : .regular, relativeTo: .subheadline))
                        Capsule().frame(width: 16, height: 2.4).opacity(index == today ? 1 : 0).padding(.top, 2)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).day().locale(AppLanguage.locale)))
            }
        }
    }

    private func name(of day: Int) -> String {
        days.indices.contains(day) ? days[day].formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale)).capitalizedFirst : ""
    }

    private func state(of session: SteelSession) -> String {
        switch session.state {
        case .ahead: String(localized: "à venir")
        case .done: String(localized: "faite")
        case .missed: String(localized: "pas faite")
        }
    }
}

/// A trip under the days it covers, the plane standing at today.
struct SteelTripLine: View {
    let days: ClosedRange<Int>
    let today: Int
    let label: String
    let open: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let start = SteelTrackGeometry.seat(ofDay: days.lowerBound, contentWidth: proxy.size.width)
            let end = SteelTrackGeometry.seat(ofDay: days.upperBound, contentWidth: proxy.size.width)
            let plane = SteelTrackGeometry.seat(ofDay: min(days.upperBound, max(days.lowerBound, today)), contentWidth: proxy.size.width)
            ZStack(alignment: .leading) {
                Capsule().opacity(0.26).frame(width: max(8, end - start), height: 2.4).offset(x: start)
                Capsule().opacity(0.8).frame(width: max(0, plane - start), height: 2.4).offset(x: start)
                ForEach([start, end], id: \.self) { Circle().opacity(0.8).frame(width: 7, height: 7).offset(x: $0 - 3.5) }
                Button(action: open) {
                    Image(systemName: "airplane").font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 34).contentShape(.rect.inset(by: -6))
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .offset(x: plane - 22)
                .accessibilityLabel(label)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 44)
    }
}

private struct SteelFilledRail: View, Animatable {
    var filled: Double
    let width: CGFloat
    let height: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: Double {
        get { filled }
        set { filled = newValue }
    }

    var body: some View {
        SteelTrackSurface(pose: .init(
            fold: 1, crown: .zero, rail: CGPoint(x: width / 2 + 24, y: height / 2),
            railLength: width - SteelTrackGeometry.thickness, filled: filled, bead: 0, isDark: colorScheme == .dark
        ))
    }
}
