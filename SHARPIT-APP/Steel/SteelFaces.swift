import SwiftUI

/// One answer on a scale that is felt rather than measured.
struct SteelFace: Equatable {
    let emoji: String
    let name: String
}

extension [SteelFace] {
    static let feelings = SessionFeeling.allCases.map { SteelFace(emoji: $0.emoji, name: $0.storedValue) }
    /// In the order of `SteelEffortWord.allCases`.
    static let efforts = zip(SteelEffortWord.allCases, ["😌", "🙂", "😮‍💨", "😤", "🥵"]).map { SteelFace(emoji: $1, name: $0.name) }
    static func scale(of dimension: WellnessDimension) -> [SteelFace] {
        WellnessScore.allCases.map { SteelFace(emoji: dimension.emoji(for: $0), name: dimension.label(for: $0)) }
    }
}

/// The same rule as `SteelRule`, its marks turned into faces: they slide under the finger, and the one that
/// stops in the middle is the answer. Nothing is answered until it is touched.
struct SteelFaceRule: View {
    let name: String
    let faces: [SteelFace]
    /// The face's place in the scale; nil while nothing was said.
    @Binding var value: Int?
    /// Ends the answer from beside its name; nil where the page has its own button.
    var done: (() -> Void)?

    @State private var target: Int?
    @State private var isHeld = false

    private static let step: CGFloat = 74
    private var middle: Int { faces.count / 2 }

    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(faces.indices, id: \.self) { index in face(index) }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, (proxy.size.width - Self.step) / 2, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $target, anchor: .center)
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting {
                        isHeld = true
                        SharpitHaptics.prepare()
                        if value == nil { withAnimation(.snappy) { value = target ?? middle } }
                    } else if phase == .idle { isHeld = false }
                }
                .onScrollGeometryChange(for: Int.self) { geometry in
                    min(faces.count - 1, max(0, Int(((geometry.contentOffset.x + geometry.contentInsets.leading) / Self.step).rounded())))
                } action: { _, passed in
                    guard isHeld, passed != value else { return }
                    withAnimation(.snappy(duration: 0.2)) { value = passed }
                    SharpitHaptics.play(.notch(major: true))
                }
            }
            .frame(height: 78)
            .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2), .init(color: .black, location: 0.8), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
            Text(value.map { faces[$0].name } ?? String(localized: "Glisse pour répondre"))
                .font(value == nil ? SteelType.note : SteelType.font(17, weight: .semibold)).foregroundStyle(value == nil ? SharpitColor.slate : SharpitColor.foreground)
                .id(value).transition(.blurReplace)
                .frame(maxWidth: .infinity, minHeight: done == nil ? 24 : 44)
                .overlay(alignment: .trailing) {
                    if let done, value != nil {
                        Button("C’est ça", systemImage: "checkmark", action: done).labelStyle(.iconOnly).font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(SteelColor.fill, in: .circle).contentShape(.circle).buttonStyle(.plain).transition(.scale.combined(with: .opacity))
                    }
                }
        }
        .frame(maxWidth: .infinity)
        .onAppear { target = value ?? middle }
        // Set from elsewhere, the rule slides there.
        .onChange(of: value) { _, next in if !isHeld, let next, next != target { withAnimation(SharpitMotion.gated(.snappy(duration: 0.4))) { target = next } } }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(value.map { faces[$0].name } ?? String(localized: "pas de réponse"))
        .accessibilityAdjustableAction { direction in value = min(faces.count - 1, max(0, (value ?? middle) + (direction == .increment ? 1 : -1))) }
    }

    private func face(_ index: Int) -> some View {
        Button { withAnimation(SharpitMotion.gated(.snappy(duration: 0.35))) { (value, target) = (index, index) } } label: {
            Text(verbatim: faces[index].emoji).font(.system(size: 50)).frame(width: Self.step, height: 78).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .grayscale(value == nil ? 0.85 : 0)
        // The nearer the middle, the larger.
        .scrollTransition(.interactive, axis: .horizontal) { face, phase in
            face.scaleEffect(1 - 0.12 * abs(phase.value))
        }
        .visualEffect { face, proxy in
            let whole = proxy.bounds(of: .scrollView(axis: .horizontal))?.width ?? 0
            let away = min(1, abs(proxy.frame(in: .scrollView(axis: .horizontal)).midX - whole / 2) / (Self.step * 1.4))
            return face.scaleEffect(1.08 - 0.56 * away).opacity(1 - 0.55 * away)
        }
    }
}

/// The whole scale on the page, answered in one touch: the face chosen stands out and says its word.
struct SteelFaceRow: View {
    let name: String
    let faces: [SteelFace]
    let chosen: Int?
    let answer: (Int) -> Void
    @Namespace private var seat

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(SteelType.label)
                Spacer(minLength: 8)
                if let chosen { Text(faces[chosen].name).font(SteelType.row).id(chosen).transition(.blurReplace) }
            }
            HStack(spacing: 0) {
                ForEach(faces.indices, id: \.self) { index in
                    let isChosen = index == chosen
                    Button { if !isChosen { answer(index) } } label: {
                        Text(verbatim: faces[index].emoji).font(.system(size: 32))
                            .scaleEffect(isChosen ? 1.12 : 0.86)
                            .grayscale(chosen == nil || isChosen ? 0 : 1)
                            .opacity(chosen == nil || isChosen ? 1 : 0.4)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background { if isChosen { Capsule().fill(SharpitColor.card).shadow(color: .black.opacity(0.1), radius: 5, y: 2).matchedGeometryEffect(id: "seat", in: seat) } }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .steelTile()
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(chosen.map { faces[$0].name } ?? String(localized: "pas de réponse"))
        .accessibilityAdjustableAction { direction in
            let next = min(faces.count - 1, max(0, (chosen ?? faces.count / 2) + (direction == .increment ? 1 : -1)))
            if next != chosen { answer(next) }
        }
    }
}

/// The glass word of a sentence that opens a `SteelFaceRule`; what it stopped on is sent once it closes.
struct GlassFaces: View {
    let name: String
    let text: String
    let faces: [SteelFace]
    let chosen: Int?
    var size: CGFloat = 26
    let answer: (Int) -> Void

    @State private var isOpen = false
    @State private var value: Int?

    var body: some View {
        GlassWord([chosen.map { faces[$0].emoji }, text].compactMap(\.self).joined(separator: " "), size: size) {
            value = chosen
            isOpen = true
        }
        .steelPopover(isPresented: $isOpen, width: 330) {
            SteelFaceRule(name: name, faces: faces, value: $value) { isOpen = false }.padding(.horizontal, 16).padding(.vertical, 12)
        }
        .onChange(of: isOpen) { _, isOpen in
            guard !isOpen, let value else { return }
            if value != chosen { answer(value) }
            self.value = nil
        }
    }
}
