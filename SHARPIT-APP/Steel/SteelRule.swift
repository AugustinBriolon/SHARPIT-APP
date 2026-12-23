import SwiftUI

/// Where a rule stands, in values: the arithmetic of `SteelRule`, kept apart to be tested.
nonisolated struct SteelRuleScale: Equatable, Sendable {
    let range: ClosedRange<Int>
    /// Points from one mark to the next.
    var step: CGFloat = 15
    /// What a mark is worth, in words, when it is not the number itself: half kilos, five seconds.
    var unit: Unit = .one

    enum Unit: Equatable, Sendable { case one, halfKilogram, fiveSeconds }

    func words(_ value: Int) -> String {
        switch unit {
        case .one: "\(value)"
        case .halfKilogram: value.isMultiple(of: 2) ? "\(value / 2)" : (Double(value) / 2).formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))
        case .fiveSeconds: value < 12 ? "\(value * 5) s" : String(format: "%d:%02d", value / 12, value % 12 * 5)
        }
    }

    /// Marks between two written ones: every 5 kg, every half minute.
    var major: Int {
        switch unit {
        case .one: 5
        case .halfKilogram: 5
        case .fiveSeconds: 6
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
                guard phase == .interacting else { return }
                isTouched = true
                SharpitHaptics.prepare()
            }
            // Read under the needle itself: the scroll position's id can rest one mark away.
            .onScrollGeometryChange(for: Int.self) { geometry in
                scale.value(at: geometry.contentOffset.x + geometry.contentInsets.leading)
            } action: { _, passed in
                guard isTouched, passed != value else { return }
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
            Capsule().fill(SteelColor.needle).frame(width: 4, height: 44).padding(.top, 16).allowsHitTesting(false)
        }
        .frame(height: Self.height)
        .onAppear { target = scale.clamped(value) }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(Text(verbatim: scale.words(value)))
        .accessibilityAdjustableAction { direction in
            value = scale.clamped(value + (direction == .increment ? 1 : -1))
            target = value
        }
    }

    private func mark(_ number: Int) -> some View {
        let isMajor = number.isMultiple(of: scale.major)
        return VStack(spacing: 7) {
            Capsule()
                .fill(.primary.opacity(isMajor ? 0.75 : 0.38))
                .frame(width: isMajor ? 2 : 1.4, height: isMajor ? 34 : 20)
            if isMajor {
                Text(verbatim: scale.words(number))
                    .font(.custom(SteelType.family, fixedSize: 17).weight(number == value ? .semibold : .regular))
                    .fixedSize()
            }
        }
        .frame(width: scale.step, alignment: .top)
        .padding(.top, 21)
    }
}

extension View {
    /// Opens a rule under this line, out of the word that asked for it. `source` is where that word
    /// stands across the line, from 0 to 1.
    func steelRule(
        _ name: String,
        value: Binding<Int>,
        in range: ClosedRange<Int>,
        unit: SteelRuleScale.Unit = .one,
        isOpen: Bool,
        from source: CGFloat
    ) -> some View {
        // The glass grows on its own, under a rule already at its size: a finger that slides while
        // it opens is heard.
        overlay(alignment: .bottom) {
            ZStack {
                if isOpen {
                    Color.clear
                        .glassEffect(.regular, in: .rect(cornerRadius: 34))
                        .transition(.scale(scale: 0.3, anchor: UnitPoint(x: source, y: 0)).combined(with: .opacity))
                }
                if isOpen {
                    SteelRule(name: name, value: value, scale: SteelRuleScale(range: range, unit: unit))
                        .transition(.opacity)
                }
            }
            .frame(height: SteelRule.height)
            .offset(y: SteelRule.height + 10)
        }
        .zIndex(isOpen ? 1 : 0)
    }

    /// What waits behind an open rule steps back; a touch on it closes the rule.
    func stepsBack(behind isOpen: Binding<Bool>) -> some View {
        opacity(isOpen.wrappedValue ? 0.22 : 1)
            .blur(radius: isOpen.wrappedValue ? 5 : 0)
            .allowsHitTesting(!isOpen.wrappedValue)
            .accessibilityHidden(isOpen.wrappedValue)
            .overlay {
                if isOpen.wrappedValue {
                    Color.clear
                        .contentShape(.rect)
                        .onTapGesture { withAnimation(.spring(duration: 0.3)) { isOpen.wrappedValue = false } }
                        .accessibilityLabel("Fermer")
                        .accessibilityAddTraits(.isButton)
                }
            }
    }
}
