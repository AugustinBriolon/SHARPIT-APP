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
            } else if choice.isChosen, let symbol = choice.symbol, choice.effect == nil {
                // Beside a sign, only the system's own mark keeps its place. The app's own switch would
                // split into as many rows as it has pieces.
                Toggle(isOn: Binding(get: { true }, set: { _ in choice.action() })) { Label(choice.title, systemImage: symbol) }.toggleStyle(.automatic)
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
        if let symbol = choice.symbol ?? (choice.isDestructive ? "trash" : nil) { Image(systemName: symbol) }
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
        SteelMenu(choices: choices) { GlassLabel(text: text, size: size, opensMenu: true) }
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
    func steelHead(_ choices: [SteelChoice]) -> some View {
        toolbar { ToolbarItem(placement: .topBarTrailing) { SteelMore(choices: choices) } }
    }

    /// The system's popover out of this word, for what a menu cannot hold: days, an hour, a rule.
    func steelPopover<Panel: View>(isPresented: Binding<Bool>, width: CGFloat = 320, @ViewBuilder panel: @escaping () -> Panel) -> some View {
        popover(isPresented: isPresented, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            panel()
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(SharpitColor.foreground)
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
