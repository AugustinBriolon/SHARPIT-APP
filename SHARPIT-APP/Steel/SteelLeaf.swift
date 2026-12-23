import SwiftUI

// The parts a page opened over the times is made of: a small line, one sentence with one glass word,
// then steel, and at its foot the way back.

/// The bar of a page opened from another: the way back says where it goes, the coach stays on the right,
/// and what commits the plan stands between them.
struct SteelLeafBar<Action: View>: View {
    let back: String
    let close: () -> Void
    var openCoach: (() -> Void)?
    @ViewBuilder var action: Action

    var body: some View {
        let isAlone = Action.self == EmptyView.self
        HStack(spacing: 10) {
            Button(action: close) {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold))
                    if isAlone { Text(back).font(SteelType.font(17, weight: .medium)).lineLimit(1) }
                }
                .padding(.horizontal, isAlone ? 24 : 0)
                .frame(width: isAlone ? nil : 60, height: 60)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityLabel("Revenir à \(back)")
            if isAlone { Spacer(minLength: 0) } else { action }
            if let openCoach {
                Button(action: openCoach) {
                    Image(systemName: "bubble").font(.system(size: 21)).frame(width: 60, height: 60).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Coach")
            }
        }
        .frame(maxWidth: 362)
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

extension SteelLeafBar where Action == EmptyView {
    init(back: String, close: @escaping () -> Void, openCoach: (() -> Void)? = nil) {
        self.init(back: back, close: close, openCoach: openCoach) { EmptyView() }
    }
}

/// A page opened over another one, grown from what was touched by the system's own zoom.
struct SteelLeaf<Content: View, Action: View>: View {
    let small: String
    let back: String
    /// Nil for a page the system closes.
    var close: (() -> Void)?
    var openCoach: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let action: Action
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(small).font(SteelType.note).opacity(0.78).frame(minHeight: 20).accessibilityAddTraits(.isHeader)
                content
            }
            .steelColumn()
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
        .scrollDismissesKeyboard(.interactively)
        .steelScroll()
        .overlay(alignment: .bottom) { SteelLeafBar(back: back, close: close ?? { dismiss() }, openCoach: openCoach) { action } }
        .steelPage()
    }
}

extension SteelLeaf where Action == EmptyView {
    init(small: String, back: String, close: (() -> Void)? = nil, openCoach: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(small: small, back: back, close: close, openCoach: openCoach, content: content) { EmptyView() }
    }
}

/// A sentence whose glass word opens its answers.
struct SteelAsk<Lead: View, Word: View>: View {
    let lead: String
    let word: String
    let choices: [SteelChoice]
    @Binding var isOpen: Bool
    var size: CGFloat = 26
    var width: CGFloat = 300
    var opensUp = false
    /// What the page adds to the two halves: where they fly in from.
    @ViewBuilder let dressLead: (SteelSentence) -> Lead
    @ViewBuilder let dressWord: (GlassWord) -> Word

    init(
        lead: String, word: String, choices: [SteelChoice], isOpen: Binding<Bool>, size: CGFloat = 26, width: CGFloat = 300,
        opensUp: Bool = false, @ViewBuilder lead dressLead: @escaping (SteelSentence) -> Lead,
        @ViewBuilder word dressWord: @escaping (GlassWord) -> Word
    ) {
        self.lead = lead
        self.word = word
        self.choices = choices
        _isOpen = isOpen
        self.size = size
        self.width = width
        self.opensUp = opensUp
        self.dressLead = dressLead
        self.dressWord = dressWord
    }

    var body: some View {
        SteelWordFlow {
            if !lead.isEmpty { dressLead(SteelSentence(lead, size: size)) }
            dressWord(GlassWord(word, size: size) { withAnimation(.snappy) { isOpen.toggle() } })
        }
        .steelChoices(choices, isOpen: $isOpen, width: width, from: 0.4, opensUp: opensUp)
    }
}

extension SteelAsk where Lead == SteelSentence, Word == GlassWord {
    init(
        lead: String, word: String, choices: [SteelChoice], isOpen: Binding<Bool>, size: CGFloat = 26, width: CGFloat = 300, opensUp: Bool = false
    ) {
        self.init(lead: lead, word: word, choices: choices, isOpen: isOpen, size: size, width: width, opensUp: opensUp) { $0 } word: { $0 }
    }
}

/// One line of a list: no box, no rule, no mark in the margin.
struct SteelItem<Trailing: View>: View {
    let name: String
    var note: String?
    var mark: SteelEngraving?
    var isStrong = false
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Side by side, two long words at the largest sizes would break in the middle of a letter.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        HStack(spacing: 14) {
            if let mark { mark.frame(width: 34) }
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(SteelType.font(19, weight: isStrong ? .medium : .regular)).tracking(-0.4)
                    if let note { Text(note).font(SteelType.font(14, relativeTo: .subheadline)).opacity(0.78) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing.layoutPriority(1)
            }
        }
        .padding(.vertical, typeSize.isAccessibilitySize ? 6 : 0)
        .frame(minHeight: note == nil ? 48 : 58)
        .contentShape(.rect)
    }
}

extension SteelItem where Trailing == SteelItemValue {
    init(_ name: String, _ value: String = "", note: String? = nil, mark: SteelEngraving? = nil, isStrong: Bool = false) {
        self.init(name: name, note: note, mark: mark, isStrong: isStrong) { SteelItemValue(text: value, isStrong: isStrong) }
    }
}

struct SteelItemValue: View {
    let text: String
    var isStrong = false

    var body: some View {
        Text(text).font(SteelType.font(19, weight: isStrong ? .medium : .regular)).tracking(-0.4).monospacedDigit()
            .multilineTextAlignment(.trailing).contentTransition(.numericText())
    }
}

struct SteelHead: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing { Text(trailing).contentTransition(.opacity) }
        }
        .font(SteelType.note)
        .opacity(0.78)
    }
}

/// A figure over its name.
struct SteelFact: View {
    let value: String
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(SteelType.font(23, relativeTo: .title3)).tracking(-0.8).lineLimit(1).minimumScaleFactor(0.7)
            Text(name).font(SteelType.caption).opacity(0.76)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Facts side by side, three to a row and one under the other once the words no longer fit.
struct SteelFacts: View {
    let facts: [(value: String, name: String)]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .topLeading), count: typeSize.isAccessibilitySize ? 1 : 3)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
            ForEach(facts, id: \.name) { SteelFact(value: $0.value, name: $0.name) }
        }
    }
}

/// A figure against the athlete's own range, on a straight rule.
struct SteelWideRule: View {
    let name: String
    let value: String
    let note: String
    /// From 0 to 1 along the rule.
    let place: Double
    let usual: ClosedRange<Double>
    let ink: SteelInk

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(SteelType.caption).opacity(0.78)
            Text(value).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.9).contentTransition(.numericText()).padding(.top, 1)
            SteelMarks(ink: ink.color, place: place, usual: usual, count: 30).frame(height: 20).padding(.top, 6)
            Text(note).font(SteelType.caption).opacity(0.78).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    /// A session's load against a usual day's, which stands at 1.
    static func load(_ load: Double, usualDay: Double, isEstimate: Bool = false) -> SteelWideRule {
        let ratio = load / usualDay
        let times = ratio.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale))
        return SteelWideRule(
            name: String(localized: "Charge"), value: (isEstimate ? "≈ " : "") + "\(Int(load.rounded()))",
            note: String(localized: "\(times) × ton jour habituel"), place: min(1, max(0, ratio / 2.5)), usual: 0.32...0.52, ink: .copper
        )
    }
}

/// A figure under its name, where no rule can stand under it.
struct SteelFigure: View {
    let name: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(SteelType.caption).opacity(0.78)
            Text(value).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.9)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// The marks of a straight rule, taller and inked over the usual range, and the needle.
struct SteelMarks: View {
    let ink: Color
    let place: Double?
    let usual: ClosedRange<Double>
    let count: Int

    var body: some View {
        Canvas { context, size in
            for index in 0...count {
                let share = Double(index) / Double(count)
                let isUsual = usual.contains(share)
                mark(at: 1 + (size.width - 2) * share, tall: isUsual ? 11 : 6, in: context, size: size,
                     with: isUsual ? ink : .primary.opacity(0.4), width: isUsual ? 1.7 : 1)
            }
            if let place {
                mark(at: 1.5 + (size.width - 3) * place, tall: size.height - 2, in: context, size: size, with: .primary, width: 3.2)
            }
        }
        .animation(.smooth, value: place)
        .accessibilityHidden(true)
    }

    private func mark(at x: Double, tall: Double, in context: GraphicsContext, size: CGSize, with color: Color, width: Double) {
        var path = Path()
        path.move(to: CGPoint(x: x, y: size.height - 1))
        path.addLine(to: CGPoint(x: x, y: size.height - tall))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// − value + in one piece of glass, a held finger repeating.
struct SteelStepper: View {
    let name: String
    let value: String
    let step: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            button("minus", String(localized: "Moins, \(name)")) { step(-1) }
            Text(value).font(SteelType.font(18, weight: .medium)).monospacedDigit().contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 62)
            button("plus", String(localized: "Plus, \(name)")) { step(1) }
        }
        .glassEffect(.regular, in: .capsule)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            SharpitHaptics.play(.notch(major: false))
            action()
        } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).frame(width: 46, height: 46).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}

/// A plain action laid in the page, as wide as its words.
struct SteelSoftButton: View {
    let title: String
    var symbol: String?
    let action: () -> Void

    init(_ title: String, symbol: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if let symbol { Image(systemName: symbol).font(.system(size: 14, weight: .semibold)) }
                Text(title).font(SteelType.font(17, weight: .medium))
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// What a panel of glass holds when it is not a list of answers.
struct SteelPanel<Content: View>: View {
    var width: CGFloat = 340
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.vertical, 8)
            .frame(width: width)
            .glassEffect(.regular, in: .rect(cornerRadius: 30))
    }
}

/// How hard a session was, in the five words the athlete answers with, over the 1 to 10 the server keeps.
nonisolated enum SteelEffortWord: Int, CaseIterable, Sendable {
    case veryEasy = 2, easy = 4, right = 6, hard = 8, veryHard = 9

    init(rpe: Double) {
        self = switch rpe {
        case ..<2.5: .veryEasy
        case ..<4.5: .easy
        case ..<6.5: .right
        case ..<8.5: .hard
        default: .veryHard
        }
    }

    var name: String {
        switch self {
        case .veryEasy: String(localized: "Très facile")
        case .easy: String(localized: "Facile")
        case .right: String(localized: "Correct")
        case .hard: String(localized: "Dur")
        case .veryHard: String(localized: "Très dur")
        }
    }
}
