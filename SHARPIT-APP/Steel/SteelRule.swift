import SwiftUI

/// Where a rule stands, in values: the arithmetic of `SteelRule`, kept apart to be tested.
nonisolated struct SteelRuleScale: Equatable, Sendable {
    let range: ClosedRange<Int>
    /// Points from one mark to the next.
    var step: CGFloat = 15
    /// What a mark is worth, in words, when it is not the number itself: half kilos, five seconds, a time.
    var unit: Unit = .one

    enum Unit: Equatable, Sendable {
        case one, halfKilogram, tenth, tens, fiftyMillilitres, quarterHours, fiveSeconds, minutes, fiveMinutes
        /// Steps the server only knows by name, each written under its mark.
        case named([String])
        /// The time of a day, counted in steps of so many minutes.
        case clock(Int)
        /// Seconds, read as a pace.
        case pace
    }

    func words(_ value: Int) -> String {
        switch unit {
        case .one: "\(value)"
        case .halfKilogram: value.isMultiple(of: 2) ? "\(value / 2)" : (Double(value) / 2).formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))
        case .tenth: (Double(value) / 10).formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))
        case .tens: (value * 10).formatted(.number.locale(AppLanguage.locale))
        case .fiftyMillilitres: SteelJournalWords.litres(value * 50)
        case .quarterHours: value == 0 ? "0" : SteelWords.duration(value * 15)
        case .fiveSeconds: value < 12 ? "\(value * 5) s" : String(format: "%d:%02d", value / 12, value % 12 * 5)
        case .minutes: SteelWords.duration(value)
        case .fiveMinutes: SteelWords.duration(value * 5)
        case .named(let names): names.indices.contains(value) ? names[value] : ""
        case .clock(let step): SteelWords.clock(Double(value * step) / 60)
        case .pace: String(format: "%d:%02d", value / 60, value % 60)
        }
    }

    /// Marks between two written ones: every 5 kg, every half minute.
    var major: Int {
        switch unit {
        case .one: 5
        case .halfKilogram: 5
        case .tenth, .tens, .fiftyMillilitres: 10
        case .quarterHours: 4
        case .fiveSeconds, .fiveMinutes: 6
        case .minutes: 5
        case .named: 1
        case .clock(let step): 60 / step
        case .pace: 5
        }
    }

    /// The value under the needle once the rule has slid `offset` points from its first mark.
    func value(at offset: CGFloat) -> Int {
        clamped(range.lowerBound + Int((offset / step).rounded()))
    }

    func clamped(_ value: Int) -> Int {
        min(range.upperBound, max(range.lowerBound, value))
    }
}

/// An engraved rule sliding under one needle, on the system's own scrolling: a number is never
/// picked from a list.
struct SteelRule: View {
    let name: String
    @Binding var value: Int
    let scale: SteelRuleScale

    /// Which mark to open on, and to go to from VoiceOver.
    @State private var target: Int?
    /// Before the first touch the rule is still finding its place, so what it passes is not an answer.
    @State private var isTouched = false
    /// The value the finger last left: another one was set from elsewhere, and the rule slides to it.
    @State private var passed: Int?
    @State private var sliding: Task<Void, Never>?

    static let height: CGFloat = 100

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 0) {
                    ForEach(scale.range, id: \.self) { mark($0) }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, (proxy.size.width - scale.step) / 2, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $target, anchor: .center)
            .onScrollPhaseChange { _, phase in
                if phase == .idle || phase == .animating { isTouched = false }
                guard phase == .interacting else { return }
                sliding?.cancel()
                isTouched = true
                SharpitHaptics.prepare()
            }
            // Read under the needle itself: the scroll position's id can rest one mark away.
            .onScrollGeometryChange(for: Int.self) { geometry in
                scale.value(at: geometry.contentOffset.x + geometry.contentInsets.leading)
            } action: { _, passed in
                guard isTouched, passed != value else { return }
                self.passed = passed
                withAnimation(.snappy(duration: 0.16)) { value = passed }
                SharpitHaptics.play(.notch(major: passed.isMultiple(of: 10)))
            }
        }
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.03), .init(color: .black, location: 0.24),
                    .init(color: .black, location: 0.76), .init(color: .clear, location: 0.97),
                ],
                startPoint: .leading, endPoint: .trailing
            )
        }
        .overlay(alignment: .top) {
            Capsule().fill(SharpitColor.foreground).frame(width: 4, height: 44).padding(.top, SharpitSpacing.md).allowsHitTesting(false)
        }
        .frame(height: Self.height)
        .onAppear { target = scale.clamped(value) }
        .onChange(of: value) { _, next in
            guard next != passed else { return }
            passed = next
            slide(to: scale.clamped(next))
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(Text(verbatim: scale.words(value)))
        .accessibilityAdjustableAction { direction in
            value = scale.clamped(value + (direction == .increment ? 1 : -1))
            target = value
        }
    }

    /// Mark by mark, slowing down: asked for in one go, the system jumps over the marks not drawn yet.
    private func slide(to end: Int) {
        sliding?.cancel()
        let start = target ?? end
        guard start != end, !SharpitMotion.reduceMotion else { return target = end }
        sliding = Task {
            let frames = min(36, 14 + abs(end - start))
            for frame in 1...frames {
                let left = 1 - Double(frame) / Double(frames), place = end + Int((Double(start - end) * left * left * left).rounded())
                if place != target { withAnimation(.linear(duration: 0.03)) { target = place } }
                try? await Task.sleep(for: .milliseconds(18))
                guard !Task.isCancelled else { return }
            }
        }
    }

    private func mark(_ number: Int) -> some View {
        let isMajor = number.isMultiple(of: scale.major)
        return VStack(spacing: 7) {
            Capsule()
                .fill(SharpitColor.foreground.opacity(isMajor ? 0.75 : 0.38))
                .frame(width: isMajor ? 2 : 1.4, height: isMajor ? 34 : 20)
            if isMajor {
                Text(verbatim: scale.words(number))
                    .font(SteelType.fixed(17, weight: number == value ? .semibold : .regular))
                    .fixedSize()
            }
        }
        .frame(width: scale.step, alignment: .top)
        .padding(.top, 21) // aligned: the long lines on the cursor
    }
}
