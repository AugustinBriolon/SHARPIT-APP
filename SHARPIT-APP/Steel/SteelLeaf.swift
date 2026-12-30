import SwiftUI

// The parts a page is made of: one sentence with one word to touch, then what it speaks of.

/// A page opened from another: pushed in its tab, whose bar stays; what commits the body or the plan is
/// docked over it.
struct SteelLeaf<Content: View, Action: View>: View {
    let small: String
    var width = SteelWidth.reading
    var openCoach: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let action: Action

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .steelColumn(width)
                .padding(.top, SharpitSpacing.xxs)
                .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .steelScroll()
        .steelDock { action }
        .steelBar(small, openCoach: openCoach)
        .steelPage()
    }
}

extension SteelLeaf where Action == EmptyView {
    init(small: String, width: SteelWidth = .reading, openCoach: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(small: small, width: width, openCoach: openCoach, content: content) { EmptyView() }
    }
}

extension View {
    /// What commits a page, floating at its foot over what scrolls.
    @ViewBuilder
    func steelDock<Action: View>(@ViewBuilder _ action: () -> Action) -> some View {
        if Action.self == EmptyView.self { self } else {
            let action = action()
            safeAreaBar(edge: .bottom, spacing: 0) { action.steelColumn().padding(.vertical, 8) }
        }
    }
}

/// A session's title: its sport's sign before its words, as on its row.
struct SteelTitle<Words: View>: View {
    let sport: V1ActivityType
    @ViewBuilder let words: Words

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            SteelEngraving(mark: .symbol(sport.steelSymbol), ink: sport.steelInk, isLit: true, size: 26)
                .frame(width: 30, height: 44)
                .accessibilityLabel(sport.label)
            SteelWordFlow { words }
        }
    }
}

/// A sentence whose glass word opens its answers.
struct SteelAsk: View {
    let lead: String
    let word: String
    let choices: [SteelChoice]
    var size: CGFloat = 26

    var body: some View {
        SteelWordFlow {
            if !lead.isEmpty { SteelSentence(lead, size: size) }
            GlassMenu(word, size: size, choices: choices)
        }
    }
}

extension EnvironmentValues {
    /// The last row of a card has nothing to be parted from.
    @Entry var steelIsLastRow = false
}

/// One line of a list: no box, no rule, no mark in the margin.
struct SteelItem<Trailing: View>: View {
    let name: String
    var note: String?
    var mark: SteelEngraving?
    var isStrong = false
    /// The note is not known yet: only its place shows.
    var lacksNote = false
    /// Touched, it leads to a page: a point at its end says so.
    var opens = false
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.steelIsLastRow) private var isLast

    var body: some View {
        // Side by side, two long words at the largest sizes would break in the middle of a letter.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        HStack(spacing: 14) {
            if let mark { mark.frame(width: 38) }
            layout {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(SteelType.font(16, weight: .medium))
                    if let note {
                        Text(note).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                            .redacted(reason: lacksNote ? .placeholder : []).accessibilityHidden(lacksNote)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing.layoutPriority(1)
            }
            if opens { SteelPoint() }
        }
        .padding(.vertical, 8)
        .frame(minHeight: note == nil ? 52 : 60)
        .overlay(alignment: .bottom) { if !isLast { CliniqueDivider() } }
        .contentShape(.rect)
    }
}

extension SteelItem where Trailing == SteelItemValue {
    init(_ name: String, _ value: String = "", note: String? = nil, mark: SteelEngraving? = nil, isStrong: Bool = false, opens: Bool = false) {
        self.init(name: name, note: note, mark: mark, isStrong: isStrong, opens: opens) { SteelItemValue(text: value, isStrong: isStrong) }
    }
}

/// The point at the end of a row that opens a page.
struct SteelPoint: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
    }
}

struct SteelItemValue: View {
    let text: String
    var isStrong = false

    var body: some View {
        Text(text).font(SteelType.font(16, weight: .medium)).tracking(-0.4).monospacedDigit()
            .multilineTextAlignment(.trailing).contentTransition(.numericText())
    }
}

/// A line that opens on what it names, under itself.
struct SteelFoldedItem<Content: View>: View {
    let name: String
    @ViewBuilder let content: Content
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.snappy(duration: 0.28)) { isOpen.toggle() } } label: {
                SteelItem(name: name) {
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).opacity(0.6).rotationEffect(.degrees(isOpen ? 180 : 0))
                }
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? String(localized: "Ouvert") : String(localized: "Fermé"))
            if isOpen {
                content.font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
    }
}

struct SteelHead: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(SteelType.font(19, weight: .semibold, relativeTo: .title3)).tracking(-0.2).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing { Text(trailing).font(SteelType.note).foregroundStyle(SharpitColor.slate).contentTransition(.opacity) }
        }
    }
}

/// A figure over its name.
struct SteelFact: View {
    let value: String
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(SteelType.font(23, weight: .semibold, relativeTo: .title3)).tracking(-0.4).lineLimit(1).minimumScaleFactor(0.7)
            Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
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
    /// From 0 to 1 along the rule, nil before it is known.
    let place: Double?
    let usual: ClosedRange<Double>
    let ink: SteelInk
    /// Off where a card already says it.
    var isNamed = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isNamed { Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
            Text(value).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.4).contentTransition(.numericText()).padding(.top, 1)
            SteelMarks(ink: ink.color, place: place, usual: usual).frame(height: 20).padding(.top, SharpitSpacing.xs)
            Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(name)
        .accessibilityValue("\(value), \(note)")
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
            Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            Text(value).font(SteelType.font(26, weight: .medium, relativeTo: .title2)).tracking(-0.4)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// A slim line, its usual range darker, and the value a dot in its hue.
struct SteelMarks: View {
    let ink: Color
    let place: Double?
    let usual: ClosedRange<Double>
    @State private var isPlaced = false
    @Environment(\.steelIsTurned) private var isTurned

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, middle = proxy.size.height / 2
            Capsule().fill(SharpitColor.divider).frame(height: 4).position(x: width / 2, y: middle)
            Capsule().fill(SharpitColor.slate.opacity(0.32))
                .frame(width: max(4, width * (usual.upperBound - usual.lowerBound)), height: 4)
                .position(x: width * (usual.lowerBound + usual.upperBound) / 2, y: middle)
            if let place {
                Circle().fill(ink).stroke(SharpitColor.card, lineWidth: 2).frame(width: 12, height: 12).position(x: 6 + (width - 12) * (isPlaced || isTurned ? place : 0), y: middle)
            }
        }
        .animation(.smooth, value: place)
        .animation(SharpitMotion.gated(.spring(duration: 0.8, bounce: 0.12)), value: isPlaced)
        // Only the dot moves along its rule: a rule moved by the page never slides to its new place.
        .geometryGroup()
        .steelSeen { isPlaced = true }
        .accessibilityHidden(true)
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
            Text(value).font(SteelType.font(16, weight: .medium)).monospacedDigit().contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 62)
            button("plus", String(localized: "Plus, \(name)")) { step(1) }
        }
        .steelGlass()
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
        Button(action: action) { SteelSoftLabel(title: title, symbol: symbol).steelGlass() }.buttonStyle(.plain)
    }
}

struct SteelSoftLabel: View {
    let title: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 9) {
            if let symbol { Image(systemName: symbol).font(.system(size: 14, weight: .semibold)) }
            Text(title).font(SteelType.font(16, weight: .medium))
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 44)
        .contentShape(.capsule)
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
