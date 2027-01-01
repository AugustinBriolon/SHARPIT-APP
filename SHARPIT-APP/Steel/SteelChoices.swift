import SwiftUI

/// One answer to a question, or one thing to do. With `children`, it opens them.
struct SteelChoice: Identifiable {
    var title: String
    var effect: String?
    /// What stands for the act; the answers to a question have none.
    var symbol: String?
    var isChosen = false
    var isDestructive = false
    var children: [SteelChoice] = []
    var action: () -> Void = {}

    /// Two sessions may bear the same name: what tells them apart is under it.
    var id: String { "\(title)|\(effect ?? "")" }
}

/// The system's own menu, on a label of ours: it answers at the touch, slides under a held finger, and
/// VoiceOver knows it.
struct SteelMenu<Label: View>: View {
    let choices: [SteelChoice]
    @ViewBuilder let label: Label

    var body: some View {
        Menu { SteelMenuItems(choices: choices) } label: { label }
            .menuOrder(.fixed)
            .buttonStyle(.plain)
    }
}

private struct SteelMenuItems: View {
    let choices: [SteelChoice]

    var body: some View {
        ForEach(choices) { choice in
            if !choice.children.isEmpty {
                Menu { SteelMenuItems(choices: choice.children) } label: { words(choice) }
            } else if choice.isDestructive {
                SharpitDeleteMenuButton(title: choice.title, action: choice.action)
            } else if choice.isChosen, let symbol = choice.symbol, choice.effect == nil {
                // Beside a sign, only the system's own mark keeps its place. The app's own switch would
                // split into as many rows as it has pieces.
                Toggle(isOn: Binding(get: { true }, set: { _ in choice.action() })) { Label(choice.title, systemImage: symbol) }.toggleStyle(.automatic)
            } else {
                // Not a `Toggle`: given a second line, it splits into as many rows as it has pieces.
                Button(action: choice.action) {
                    words(choice)
                    if choice.isChosen { Image(systemName: "checkmark") }
                }
                .accessibilityAddTraits(choice.isChosen ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    private func words(_ choice: SteelChoice) -> some View {
        Text(choice.title)
        if let effect = choice.effect { Text(effect) }
        if let symbol = choice.symbol ?? (choice.isDestructive ? "trash" : nil) { Image(systemName: symbol) }
    }
}

/// The glass word of a sentence that opens its answers.
struct GlassMenu: View {
    let text: String
    let choices: [SteelChoice]
    var size: CGFloat = 26
    var sign: SteelSign?

    init(_ text: String, size: CGFloat = 26, sign: SteelSign? = nil, choices: [SteelChoice]) {
        self.text = text
        self.size = size
        self.sign = sign
        self.choices = choices
    }

    var body: some View {
        SteelMenu(choices: choices) { GlassLabel(text: text, size: size, opensMenu: true, sign: sign) }
    }
}

/// What else can be done with a page, at its top right.
struct SteelMore: View {
    let choices: [SteelChoice]

    var body: some View {
        SteelMenu(choices: choices) {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(width: 36, height: 36).contentShape(.circle)
        }
        .accessibilityLabel("Plus d’actions")
    }
}

extension View {
    /// What else can be done with a page, in its bar.
    func steelHead(_ choices: [SteelChoice]) -> some View { modifier(SteelHeadMenu(choices: choices)) }

    /// The system's popover out of this word, for what a menu cannot hold: days, an hour, a rule.
    /// It opens under the word or over it, on the side with room: always under, it was crushed against the
    /// foot of the page (the athlete's captures, 2026-12-26).
    func steelPopover<Panel: View>(isPresented: Binding<Bool>, width: CGFloat = 320, @ViewBuilder panel: @escaping () -> Panel) -> some View {
        modifier(SteelPopover(isPresented: isPresented, width: width, panel: panel))
    }

    /// The popover of a page's own menu, under its bar whatever is scrolled. Hung on the page itself, it
    /// would have the whole screen for an anchor and no room left to open in.
    func steelBarPopover<Panel: View>(isPresented: Binding<Bool>, width: CGFloat = 320, @ViewBuilder panel: @escaping () -> Panel) -> some View {
        overlay(alignment: .topTrailing) {
            Color.clear.frame(width: 44, height: 1).padding(.trailing, 12).allowsHitTesting(false).accessibilityHidden(true)
                .steelPopover(isPresented: isPresented, width: width, panel: panel)
        }
    }

    /// A rule out of the word that asked for it.
    func steelRule(
        _ name: String, value: Binding<Int>, in range: ClosedRange<Int>, unit: SteelRuleScale.Unit = .one, step: CGFloat = 15, isPresented: Binding<Bool>
    ) -> some View {
        steelPopover(isPresented: isPresented, width: 330) {
            SteelRule(name: name, value: value, scale: SteelRuleScale(range: range, step: step, unit: unit))
        }
    }
}

/// Which side of a word a panel opens on.
nonisolated enum SteelRoom {
    /// What the bar takes at the foot of the screen, and the title at its head.
    static let foot: CGFloat = 96, head: CGFloat = 100
    /// The tallest panel, its arrow included.
    static let panel: CGFloat = 340

    /// The arrow's edge: `.top` hangs the panel under the word, `.bottom` stands it over. Under, as long as
    /// it fits; else where there is more room.
    static func edge(of word: CGRect, in height: CGFloat) -> Edge {
        let under = height - foot - word.maxY, over = word.minY - head
        return under >= panel || under >= over ? .top : .bottom
    }

    /// The most a panel may take on the side it opens on.
    static func tallest(of word: CGRect, in height: CGFloat) -> CGFloat {
        let room = edge(of: word, in: height) == .top ? height - foot - word.maxY : word.minY - head
        return max(240, room)
    }
}

private struct SteelHeadMenu: ViewModifier {
    let choices: [SteelChoice]
    @Environment(\.steelIsBeside) private var isBeside

    func body(content: Content) -> some View {
        content.toolbar { if !isBeside { ToolbarItem(placement: .topBarTrailing) { SteelMore(choices: choices) } } }
    }
}

extension EnvironmentValues {
    /// A page drawn beside the one shown, while a finger turns the days: it is a picture, the bar is not its
    /// own. Each one put its « … » there, three in a row that pushed the date out (the athlete, 2026-12-26).
    @Entry var steelIsBeside = false
    /// The page came by a turn: its drawings stand complete, none is traced again.
    @Entry var steelIsTurned = false
}

/// As tall as what it holds, up to the room there is: past it, what it holds is told how little it has, and slides. Cut by
/// the screen, the last lines of a long panel could not be read at all (the athlete, 2027-01-01).
private struct SteelPanelRoom: Layout {
    let tallest: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let panel = subviews.first else { return .zero }
        let size = panel.sizeThatFits(.init(width: proposal.width, height: nil))
        return CGSize(width: size.width, height: min(size.height, tallest))
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(bounds.size))
    }
}

private struct SteelPopover<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    let width: CGFloat
    @ViewBuilder let panel: () -> Panel
    /// Kept without redrawing anything: a scroll moves every word of a page.
    @State private var place = Place()

    private final class Place {
        var word = CGRect.zero
        var opened: CGRect?
    }

    /// The word as it stood when the panel opened. What is set in a panel may move the page under it: measured again, the
    /// panel changed size under the finger and its rule went back to zero (the athlete's recording, 2027-01-01).
    private var word: CGRect {
        guard isPresented else {
            place.opened = nil
            return place.word
        }
        if place.opened == nil { place.opened = place.word }
        return place.opened ?? place.word
    }

    func body(content: Content) -> some View {
        let word = word
        return content
            .onGeometryChange(for: [CGFloat].self) { proxy in
                let word = proxy.frame(in: .global)
                return [word.minY, word.maxY]
            } action: { place.word = CGRect(x: 0, y: $0[0], width: 0, height: $0[1] - $0[0]) }
            .popover(isPresented: $isPresented, attachmentAnchor: .rect(.bounds), arrowEdge: isPresented ? SteelRoom.edge(of: word, in: screen) : .top) {
                SteelPanelRoom(tallest: SteelRoom.tallest(of: word, in: screen)) {
                    ViewThatFits(in: .vertical) {
                        panel().frame(width: width)
                        ScrollView { panel().frame(width: width) }.scrollBounceBehavior(.basedOnSize)
                    }
                }
                    .frame(width: width)
                    .foregroundStyle(SharpitColor.foreground)
                    .presentationCompactAdaptation(.popover)
            }
    }

    private var screen: CGFloat { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.bounds.height }.first ?? 852 }
}
