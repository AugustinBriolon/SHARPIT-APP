import SwiftUI

/// One answer to a question, or one thing to do. With `children`, it opens them.
struct SteelChoice: Identifiable {
    var title: String
    var effect: String?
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
            } else {
                // Not a `Toggle`: given a second line, it splits into as many rows as it has pieces.
                Button(role: choice.isDestructive ? .destructive : nil, action: choice.action) {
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
    }
}

/// The glass word of a sentence that opens its answers.
struct GlassMenu: View {
    let text: String
    let choices: [SteelChoice]
    var size: CGFloat = 26

    init(_ text: String, size: CGFloat = 26, choices: [SteelChoice]) {
        self.text = text
        self.size = size
        self.choices = choices
    }

    var body: some View {
        SteelMenu(choices: choices) { GlassLabel(text: text, size: size).glassEffect(.regular.interactive(), in: .capsule) }
    }
}

/// What else can be done with a page, at its top right.
struct SteelMore: View {
    let choices: [SteelChoice]

    var body: some View {
        SteelMenu(choices: choices) {
            Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .accessibilityLabel("Plus d’actions")
    }
}

extension View {
    /// The head of a page: this line, and what else can be done at its right, on a row of their own. Laid
    /// over the title instead, it covered a long one.
    func steelHead(_ choices: [SteelChoice], shown: Double = 1) -> some View {
        HStack(alignment: .top, spacing: 10) {
            frame(maxWidth: .infinity, alignment: .leading)
            SteelMore(choices: choices).opacity(shown)
        }
        .frame(minHeight: 44)
    }

    /// The system's popover out of this word, for what a menu cannot hold: days, an hour, a rule.
    func steelPopover<Panel: View>(isPresented: Binding<Bool>, width: CGFloat = 320, @ViewBuilder panel: @escaping () -> Panel) -> some View {
        popover(isPresented: isPresented, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            panel()
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true)
                .fontDesign(.default)
                .foregroundStyle(.primary)
                .presentationCompactAdaptation(.popover)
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
