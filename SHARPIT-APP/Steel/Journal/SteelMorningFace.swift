import SwiftUI

// How the morning feels, as a face (`docs/adr/0128`): the mouth is the mood, the eyes the energy, the brows the stress, the
// plasters the soreness. What is not answered is not drawn: the face comes to life an answer at a time.

/// The four answers as places on their scales, from 0 to 4; nil while one was not given.
struct SteelMorningAnswers: Hashable {
    var mood: Int?
    var energy: Int?
    var soreness: Int?
    var stress: Int?

    init(mood: Int? = nil, energy: Int? = nil, soreness: Int? = nil, stress: Int? = nil) { (self.mood, self.energy, self.soreness, self.stress) = (mood, energy, soreness, stress) }

    init(_ picks: [WellnessDimension: WellnessScore]) {
        func place(_ dimension: WellnessDimension) -> Int? { picks[dimension].map { $0.rawValue - 1 } }
        self.init(mood: place(.mood), energy: place(.energy), soreness: place(.soreness), stress: place(.stress))
    }

    /// The face on the journal's « Humeur »: the whole check-in, or its mood until it is read. Nil without a mood.
    init?(checkin: V1WellnessEntry?, moodLabel: String?) {
        if let checkin {
            self.init(checkin.picks)
        } else if let mood = WellnessScore.allCases.first(where: { WellnessDimension.mood.label(for: $0) == moodLabel }) {
            // Plain open eyes meanwhile: a face with holes for eyes looked unfinished.
            self.init(mood: mood.rawValue - 1, energy: 3)
        } else {
            return nil
        }
    }

    /// Read aloud: « moral : Top, énergie : En forme… ».
    var said: String {
        [(mood, WellnessDimension.mood), (energy, .energy), (soreness, .soreness), (stress, .stress)].compactMap { place, dimension in
            place.flatMap { WellnessScore(rawValue: $0 + 1) }.map { "\(dimension.title) : \(dimension.label(for: $0))" }
        }.joined(separator: ", ")
    }
}

struct SteelMorningFace: View, Animatable {
    /// -1 while not answered, then the place on the scale: in between, a feature is on its way.
    private var mood: Double
    private var energy: Double
    private var soreness: Double
    private var stress: Double

    init(_ answers: SteelMorningAnswers) {
        func place(_ answer: Int?) -> Double { answer.map(Double.init) ?? -1 }
        (mood, energy, soreness, stress) = (place(answers.mood), place(answers.energy), place(answers.soreness), place(answers.stress))
    }

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { .init(.init(mood, energy), .init(soreness, stress)) }
        set { (mood, energy, soreness, stress) = (newValue.first.first, newValue.first.second, newValue.second.first, newValue.second.second) }
    }

    /// Its own colours, those of the system's faces.
    private static let brown = Color(red: 0.357, green: 0.204, blue: 0.063)
    private static let skin = [Color(red: 1, green: 0.906, blue: 0.518), Color(red: 1, green: 0.796, blue: 0.227), Color(red: 0.949, green: 0.604, blue: 0.094)]
    private static let bare = [Color(red: 0.953, green: 0.945, blue: 0.925), Color(red: 0.886, green: 0.875, blue: 0.847), Color(red: 0.788, green: 0.773, blue: 0.737)]

    /// The same yellow on its tracks, by day as by night: the app's gold turned brown on white.
    static let glow = [Color(red: 1, green: 0.84, blue: 0.4), Color(red: 0.96, green: 0.71, blue: 0.17)]

    /// Between two steps of a scale.
    private static func between(_ steps: [Double], _ place: Double) -> Double {
        let place = min(Double(steps.count - 1), max(0, place)), low = Int(place), high = min(steps.count - 1, low + 1)
        return steps[low] + (steps[high] - steps[low]) * (place - Double(low))
    }

    private static func part(_ value: Double) -> Double { min(1, max(0, value)) }

    var body: some View {
        Canvas { context, size in
            // Drawn on 200 points, whatever its size.
            context.scaleBy(x: size.width / 200, y: size.height / 200)
            context.fill(Self.round(100, 100, 97), with: .color(.white))
            let head = Self.round(100, 100, 88), life = Self.part(max(mood, energy, soreness, stress) + 1)
            func paint(_ colors: [Color]) -> GraphicsContext.Shading { .radialGradient(Gradient(stops: [.init(color: colors[0], location: 0), .init(color: colors[1], location: 0.62), .init(color: colors[2], location: 1)]), center: CGPoint(x: 82, y: 65), startRadius: 0, endRadius: 141) }
            context.fill(head, with: paint(Self.bare))
            var alive = context
            alive.opacity = life
            alive.fill(head, with: paint(Self.skin))
            var shine = context
            shine.translateBy(x: 78, y: 44)
            shine.rotate(by: .degrees(-16))
            shine.fill(Path(ellipseIn: CGRect(x: -40, y: -17, width: 80, height: 34)), with: .color(.white.opacity(0.32)))
            mouth(context)
            for side in [-1.0, 1] {
                eye(context, side)
                brow(context, side)
            }
            marks(context, head)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private static func round(_ x: Double, _ y: Double, _ radius: Double) -> Path { Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)) }

    private static func curve(_ from: CGPoint, _ control: CGPoint, _ to: CGPoint) -> Path {
        Path { path in
            path.move(to: from)
            path.addQuadCurve(to: to, control: control)
        }
    }

    private func line(_ context: GraphicsContext, _ path: Path, _ width: Double, opacity: Double = 1, color: Color = brown) {
        guard opacity > 0 else { return }
        context.stroke(path, with: .color(color.opacity(opacity)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// Where a feature will be.
    private func ghost(_ context: GraphicsContext, _ path: Path, _ opacity: Double) {
        context.stroke(path, with: .color(Self.brown.opacity(0.16 * opacity)), style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [0.1, 10]))
    }

    private func mouth(_ context: GraphicsContext) {
        let there = Self.part(mood + 1), open = Self.part(mood - 3)
        ghost(context, Self.curve(CGPoint(x: 66, y: 134), CGPoint(x: 100, y: 142), CGPoint(x: 134, y: 134)), 1 - there)
        let half = Self.between([26, 26, 27, 36], mood), ends = Self.between([142, 138, 136, 130], mood), bend = Self.between([-30, -14, 0, 30], mood)
        line(context, Self.curve(CGPoint(x: 100 - half, y: ends), CGPoint(x: 100, y: ends + bend), CGPoint(x: 100 + half, y: ends)), 8, opacity: there * (1 - open))
        guard open > 0 else { return }
        // It opens downwards from the line of its lips.
        var laugh = context
        laugh.opacity = min(1, open * 2)
        laugh.translateBy(x: 0, y: 122)
        laugh.scaleBy(x: 1, y: max(0.02, open))
        laugh.translateBy(x: 0, y: -122)
        let lips = Path { path in
            path.move(to: CGPoint(x: 58, y: 120))
            path.addQuadCurve(to: CGPoint(x: 142, y: 120), control: CGPoint(x: 100, y: 128))
            path.addQuadCurve(to: CGPoint(x: 100, y: 166), control: CGPoint(x: 138, y: 166))
            path.addQuadCurve(to: CGPoint(x: 58, y: 120), control: CGPoint(x: 62, y: 166))
            path.closeSubpath()
        }
        laugh.fill(lips, with: .color(Self.brown))
        laugh.clip(to: lips)
        laugh.fill(Path(ellipseIn: CGRect(x: 76, y: 149, width: 48, height: 30)), with: .color(Color(red: 0.91, green: 0.28, blue: 0.306)))
        laugh.fill(Path { path in
            path.move(to: CGPoint(x: 63, y: 122.5))
            path.addQuadCurve(to: CGPoint(x: 137, y: 122.5), control: CGPoint(x: 100, y: 130))
            path.addQuadCurve(to: CGPoint(x: 133, y: 137), control: CGPoint(x: 136, y: 134))
            path.addQuadCurve(to: CGPoint(x: 67, y: 137), control: CGPoint(x: 100, y: 143))
            path.addQuadCurve(to: CGPoint(x: 63, y: 122.5), control: CGPoint(x: 64, y: 134))
            path.closeSubpath()
        }, with: .color(.white))
    }

    private func eye(_ context: GraphicsContext, _ side: Double) {
        let x = 100 + 32 * side, there = Self.part(energy + 1), awake = Self.part(energy)
        ghost(context, Self.round(x, 88, 11), 1 - there)
        // Shut, with the rings of a short night.
        line(context, Self.curve(CGPoint(x: x - 13, y: 88), CGPoint(x: x, y: 99), CGPoint(x: x + 13, y: 88)), 7, opacity: there * (1 - awake))
        line(context, Self.curve(CGPoint(x: x - 10, y: 106), CGPoint(x: x, y: 111), CGPoint(x: x + 10, y: 106)), 3, opacity: 0.7 * there * (1 - awake), color: Color(red: 0.79, green: 0.47, blue: 0.1))
        guard awake > 0 else { return }
        let wide = Self.between([11, 11, 11, 11.5, 13.5], energy), high = Self.between([4, 13, 14, 16, 19], energy), lid = Self.between([88, 87, 79, 66, 60], energy)
        var ball = context
        ball.opacity = awake
        ball.clip(to: Path(CGRect(x: x - 20, y: lid, width: 40, height: 60)))
        ball.fill(Path(ellipseIn: CGRect(x: x - wide, y: 88 - high, width: 2 * wide, height: 2 * high)), with: .color(Self.brown))
        let light = Self.part(energy - 2), glint = Self.between([4, 4, 4, 4, 5.5], energy) * light
        ball.fill(Self.round(x + 4, 88 - high * 0.4, glint), with: .color(.white))
        ball.fill(Self.round(x - 4, 95, 3 * Self.part(energy - 3)), with: .color(.white))
        // The lid, heavier the less there is.
        let half = Self.between([13, 13, 11, 9], energy)
        line(context, Path { path in
            path.move(to: CGPoint(x: x - half, y: lid))
            path.addLine(to: CGPoint(x: x + half, y: lid))
        }, Self.between([4, 4, 3], energy), opacity: awake * (1 - light))
    }

    /// High and round at rest, its inner end going up with worry.
    private func brow(_ context: GraphicsContext, _ side: Double) {
        let x = 100 + 32 * side, level = Self.between([53, 57, 60, 57, 56], stress)
        let inner = level + Self.between([-3, 0, 0, -6, -11], stress), outer = level + Self.between([3, 2, 0, 5, 8], stress)
        line(context, Self.curve(CGPoint(x: x - 13 * side, y: inner), CGPoint(x: x, y: level - Self.between([5, 5, 2, 2, 2], stress)), CGPoint(x: x + 15 * side, y: outer)), 6.5, opacity: Self.part(stress + 1))
    }

    private func marks(_ context: GraphicsContext, _ head: Path) {
        plaster(context, x: 160, y: 104, turn: -52, size: 0.9, Self.part(soreness))
        plaster(context, x: 38, y: 112, turn: 46, size: 0.85, Self.part(soreness - 1))
        plaster(context, x: 118, y: 32, turn: 14, size: 0.95, Self.part(soreness - 2) * (1 - Self.part(soreness - 3)))
        let bandage = Self.part(soreness - 3)
        if bandage > 0 {
            var wrap = context
            wrap.clip(to: head)
            wrap.opacity = bandage
            wrap.translateBy(x: 0, y: -30 * (1 - bandage))
            wrap.fill(Path { path in
                path.move(to: CGPoint(x: 0, y: 52))
                path.addQuadCurve(to: CGPoint(x: 200, y: 44), control: CGPoint(x: 100, y: 14))
                path.addLine(to: CGPoint(x: 200, y: 0))
                path.addLine(to: CGPoint(x: 0, y: 0))
                path.closeSubpath()
            }, with: .color(.white))
            for lift in [0.0, 9] { wrap.stroke(Self.curve(CGPoint(x: 0, y: 42 - lift), CGPoint(x: 100, y: 6 - lift), CGPoint(x: 200, y: 34 - lift)), with: .color(Color(white: 0.84)), lineWidth: 2) }
        }
        // One drop, when it is too much.
        let drop = Self.part(stress - 3)
        guard drop > 0 else { return }
        var sweat = context
        sweat.opacity = drop
        sweat.translateBy(x: 160, y: 40 - 10 * (1 - drop))
        sweat.fill(Path { path in
            path.move(to: .zero)
            path.addCurve(to: CGPoint(x: 12, y: 25), control1: CGPoint(x: 8, y: 12), control2: CGPoint(x: 12, y: 18))
            path.addArc(center: CGPoint(x: 0, y: 25), radius: 12, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
            path.addCurve(to: .zero, control1: CGPoint(x: -12, y: 18), control2: CGPoint(x: -8, y: 12))
        }, with: .color(Color(red: 0.357, green: 0.722, blue: 0.961)))
        line(sweat, Self.curve(CGPoint(x: -6, y: 26), CGPoint(x: -5, y: 31), CGPoint(x: -1, y: 32)), 2.6, color: .white)
    }

    private func plaster(_ context: GraphicsContext, x: Double, y: Double, turn: Double, size: Double, _ there: Double) {
        guard there > 0 else { return }
        var strip = context
        strip.opacity = there
        strip.translateBy(x: x, y: y)
        strip.rotate(by: .degrees(turn))
        strip.scaleBy(x: size * (1.5 - 0.5 * there), y: size * (1.5 - 0.5 * there))
        let band = Path(roundedRect: CGRect(x: -23, y: -8.5, width: 46, height: 17), cornerRadius: 8.5)
        strip.fill(band, with: .color(Color(red: 0.953, green: 0.788, blue: 0.627)))
        strip.stroke(band, with: .color(Color(red: 0.85, green: 0.624, blue: 0.424)), lineWidth: 1.4)
        strip.fill(Path(roundedRect: CGRect(x: -8.5, y: -8, width: 17, height: 16), cornerRadius: 2), with: .color(Color(red: 0.91, green: 0.698, blue: 0.522)))
        for across in [-4.0, 0, 4] { for down in [-3.0, 3] { strip.fill(Self.round(across, down, 1.3), with: .color(Color(red: 0.725, green: 0.494, blue: 0.298))) } }
    }
}

/// Five steps under the finger. Nothing is answered until it is touched; a finger going down the page leaves it alone.
struct SteelStepTrack: View {
    let name: String
    let words: [String]
    @Binding var value: Int?
    /// What its length is worth, from one end to the other; nil in one plain yellow.
    var hues: [Color]?
    @State private var isHeld = false
    @State private var width: CGFloat = 1

    private static let inset: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(SteelType.font(16, weight: .medium))
                Spacer(minLength: SharpitSpacing.xs)
                Text(value.map { words[$0] } ?? " ").font(SteelType.font(16, weight: .semibold)).contentTransition(.opacity).id(value).transition(.blurReplace)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(SharpitColor.slate.opacity(0.18)).frame(height: 26)
                ForEach(words.indices, id: \.self) { step in Circle().fill(SharpitColor.slate.opacity(0.75)).frame(width: 6, height: 6).offset(x: place(step) - 3) }
                if let value {
                    Group {
                        if let hues { Rectangle().fill(LinearGradient(colors: hues, startPoint: .leading, endPoint: .trailing)) } else { Rectangle().fill(LinearGradient(colors: SteelMorningFace.glow, startPoint: .top, endPoint: .bottom)) }
                    }
                    .frame(width: width, height: 26)
                    .mask(alignment: .leading) { Capsule().frame(width: place(value) + Self.inset) }
                    .transition(.opacity)
                    SteelGrip(isHeld: isHeld).offset(x: place(value) - 15).transition(.scale.combined(with: .opacity))
                }
            }
            .frame(height: SharpitSpacing.minimumTouchTarget)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .contentShape(.rect)
            .onTapGesture { point in answer(at: point.x) }
            .gesture(SteelReadingPan { x in
                if let x { answer(at: x) }
                if isHeld != (x != nil) { isHeld = x != nil }
            })
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(value.map { words[$0] } ?? String(localized: "pas de réponse"))
        .accessibilityAdjustableAction { direction in value = min(words.count - 1, max(0, (value ?? words.count / 2) + (direction == .increment ? 1 : -1))) }
    }

    private func place(_ step: Int) -> CGFloat { Self.inset + (width - 2 * Self.inset) * CGFloat(step) / CGFloat(max(1, words.count - 1)) }

    private func answer(at x: CGFloat) {
        let step = Self.step(at: x, width: width, of: words.count)
        guard step != value else { return }
        SharpitHaptics.play(.notch(major: false))
        withAnimation(SharpitMotion.gated(.spring(duration: 0.35, bounce: 0.25))) { value = step }
    }

    nonisolated static func step(at x: CGFloat, width: CGFloat, of count: Int) -> Int {
        let inset: CGFloat = 16, share = (x - inset) / max(1, width - 2 * inset)
        return min(count - 1, max(0, Int((share * CGFloat(count - 1)).rounded())))
    }
}

/// The morning said whole: a face that takes a feature with each answer, one word more if need be.
struct SteelMorningPage: View {
    @State var store: MorningWellnessStore
    let open: SteelOpener
    /// The day told: today, or one gone by.
    var day = TrainingDayId.today()
    /// What was answered, for the day's journal.
    var onSaid: (V1WellnessEntry) -> Void = { _ in }

    @State private var isWriting = false
    @State private var isKept = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let answers = SteelMorningAnswers(store.picks)
        SteelLeaf(small: TrainingDayId.displayName(day), sky: .gold) {
            SteelMorningFace(answers).frame(width: 204, height: 204).rotationEffect(.degrees(-4))
                .shadow(color: .black.opacity(0.22), radius: 12, y: 9)
                .keyframeAnimator(initialValue: 1.0, trigger: isKept) { $0.scaleEffect($1) } keyframes: { _ in
                    SpringKeyframe(1.14, duration: 0.18)
                    SpringKeyframe(1, duration: 0.34)
                }
                .frame(maxWidth: .infinity).padding(.top, SharpitSpacing.xs)
                .accessibilityElement().accessibilityLabel(isToday ? String(localized: "Comment tu vas ce matin ?") : String(localized: "Comment tu allais ce matin-là ?")).accessibilityValue(answers.said)
            VStack(spacing: SharpitSpacing.sm) {
                track(String(localized: "Ton moral"), .mood)
                track(String(localized: "Ton énergie"), .energy)
                track(String(localized: "Tes courbatures"), .soreness)
                track(String(localized: "Ton stress"), .stress)
            }
            .padding(.top, SharpitSpacing.lg)
            SteelWordFlow(gap: 8) {
                if isToday {
                    chip("🤒", String(localized: "Malade")) { leave(.status) }
                    chip("🩹", String(localized: "J’ai mal")) { leave(.zones) }
                }
                chip("✏️", store.notes.isEmpty ? String(localized: "Un mot") : store.notes) { isWriting = true }
                    .steelPopover(isPresented: $isWriting) { SteelTextPanel(prompt: String(localized: "Ce que ton coach doit savoir"), text: $store.notes, isLong: true) }
            }
            .frame(maxWidth: .infinity).padding(.top, SharpitSpacing.md)
            if case .failed(let message) = store.phase { Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            Button("C’est noté") {
                guard store.submit() != nil, let said = store.said else { return }
                isKept = true
                SharpitHaptics.play(.success)
                Task {
                    try? await Task.sleep(for: SharpitWinTiming.seal)
                    dismiss()
                    onSaid(said)
                }
            }
            .buttonStyle(.steelTempered).disabled(!store.canSubmit || isKept)
        }
        .task { await store.load() }
    }

    private var isToday: Bool { day == TrainingDayId.today() }

    private func leave(_ opening: SteelOpening) {
        dismiss()
        open(opening)
    }

    private func chip(_ emoji: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Text(emoji)
                Text(name).fontWeight(.medium).lineLimit(1)
            }
            .font(SteelType.font(16)).padding(.horizontal, 14).frame(minHeight: 44).contentShape(.capsule)
        }
        .buttonStyle(.plain).steelGlass()
        .accessibilityLabel(name)
    }

    private func track(_ name: String, _ dimension: WellnessDimension) -> some View {
        SteelStepTrack(name: name, words: WellnessScore.allCases.map(dimension.label), value: Binding(
            get: { store.picks[dimension].map { $0.rawValue - 1 } },
            set: { step in if let score = step.flatMap({ WellnessScore(rawValue: $0 + 1) }) { store.pick(score, for: dimension) } }
        ))
    }
}
