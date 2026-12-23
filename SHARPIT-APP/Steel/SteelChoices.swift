import SwiftUI

/// The answers a glass word opens, in one glass panel growing out of it.
struct SteelChoice: Identifiable {
    var title: String
    var effect: String?
    var isChosen = false
    var action: () -> Void

    var id: String { title }
}

struct SteelChoicePanel: View {
    let choices: [SteelChoice]
    var width: CGFloat = 300

    var body: some View {
        VStack(spacing: 0) {
            ForEach(choices) { choice in
                Button(action: choice.action) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(choice.title).font(SteelType.font(18, weight: .medium))
                            if let effect = choice.effect {
                                Text(effect).font(SteelType.font(14, relativeTo: .subheadline)).opacity(0.8)
                            }
                        }
                        Spacer(minLength: 0)
                        if choice.isChosen { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)) }
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 8)
                    .frame(minHeight: choice.effect == nil ? 50 : 62)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice.isChosen ? .isSelected : [])
            }
        }
        .padding(.vertical, 8)
        .frame(width: width)
        .glassEffect(.regular, in: .rect(cornerRadius: 30))
    }
}

extension View {
    /// Opens `choices` under this line, out of the word at `source` (0 to 1 across the line). A touch
    /// anywhere else closes them. `opensUp` for a word near the foot of the screen.
    func steelChoices(
        _ choices: [SteelChoice], isOpen: Binding<Bool>, width: CGFloat = 300, from source: CGFloat = 0.5, drop: CGFloat = 54,
        opensUp: Bool = false
    ) -> some View {
        steelPanel(isOpen: isOpen, width: width, from: source, drop: drop, opensUp: opensUp) {
            SteelChoicePanel(choices: choices, width: width)
        }
    }

    /// The same, for a panel that holds something else than answers.
    func steelPanel<Panel: View>(
        isOpen: Binding<Bool>, width: CGFloat = 340, from source: CGFloat = 0.5, drop: CGFloat = 54,
        opensUp: Bool = false, @ViewBuilder panel: () -> Panel
    ) -> some View {
        // The innermost `zIndex` wins: in a stack of its own, a line may carry several panels.
        ZStack { self }.overlay(alignment: opensUp ? .bottom : .top) {
            if isOpen.wrappedValue {
                ZStack(alignment: opensUp ? .bottom : .top) {
                    Color.clear
                        .contentShape(.rect)
                        .frame(width: 2000, height: 4000)
                        .onTapGesture { withAnimation(.snappy) { isOpen.wrappedValue = false } }
                        .accessibilityLabel("Fermer")
                        .accessibilityAddTraits(.isButton)
                    panel()
                        .fixedSize(horizontal: false, vertical: true)
                        .offset(y: opensUp ? -2000 : 2000)
                }
                .frame(width: width, height: 0, alignment: opensUp ? .bottom : .top)
                .offset(y: opensUp ? 2000 - drop : drop - 2000)
                .transition(.scale(scale: 0.5, anchor: UnitPoint(x: source, y: opensUp ? 1 : 0)).combined(with: .opacity))
            }
        }
        .zIndex(isOpen.wrappedValue ? 1 : 0)
    }
}
