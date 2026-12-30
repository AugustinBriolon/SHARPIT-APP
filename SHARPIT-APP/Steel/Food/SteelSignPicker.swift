import SwiftUI

/// A food's picture that opens on the others: touched, it is changed for this food wherever it is listed.
struct SteelDishButton: View {
    let name: String
    var side: CGFloat = 104
    /// False where the page draws the picture itself, over the button.
    var isDrawn = true
    @State private var isPicking = false

    var body: some View {
        Button { isPicking = true } label: {
            SteelDish(name, side: side)
                .opacity(isDrawn ? 1 : 0)
                .overlay(alignment: .bottomTrailing) {
                    // On a line the pencil would hide the picture: large ones alone carry it.
                    if side >= 80 {
                        Image(systemName: "pencil")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SharpitColor.primaryForeground)
                            .frame(width: 30, height: 30)
                            .background(SharpitColor.primary, in: .circle)
                    }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Changer l’emoji")
        .accessibilityValue(SteelFoodSigns.shared.sign(name))
        .steelPopover(isPresented: $isPicking) {
            SteelSignPanel(name: name) { isPicking = false }
        }
    }
}

private struct SteelSignPanel: View {
    let name: String
    let close: () -> Void
    @State private var text = ""

    var body: some View {
        let signs = SteelFoodSigns.shared, current = signs.sign(name)
        VStack(spacing: 14) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 6), spacing: 4) {
                    ForEach(SteelFoodSigns.offered, id: \.self) { sign in
                        Button { choose(sign) } label: {
                            Text(sign)
                                .font(.system(size: 26))
                                .frame(width: 44, height: 44)
                                .background(sign == current ? SharpitColor.tile : .clear, in: .circle)
                                .overlay { if sign == current { Circle().strokeBorder(SharpitColor.foreground, lineWidth: 1.5) } }
                                .contentShape(.circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(sign == current ? .isSelected : [])
                    }
                }
                .padding(.top, SharpitSpacing.md)
            }
            // Short enough to open whole under a line in the middle of the page.
            .frame(height: 210)
            // Any other one, from the emoji keyboard.
            TextField("Un autre emoji", text: $text, prompt: Text("Un autre emoji").foregroundStyle(SteelColor.prompt))
                .font(SteelType.row)
                .autocorrectionDisabled()
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).frame(height: 46)
                .steelTile()
                .onChange(of: text) { _, typed in
                    if let sign = SteelFoodSigns.emoji(in: typed) { choose(sign) } else if !typed.isEmpty { text = "" }
                }
            if signs.isOwn(name) {
                Button("Automatique") { choose(nil) }
                    .font(SteelType.label).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func choose(_ sign: String?) {
        SteelFoodSigns.shared.choose(sign, for: name)
        close()
    }
}

extension SteelFoodSigns {
    /// The pictures offered: those of the model's list, and what a plate may also hold.
    nonisolated static let offered: [String] = SteelFoodSignModel.pictures.map(\.sign) + [
        "🥓", "🍖", "🌭", "🫔", "🥙", "🧆", "🍛", "🍱", "🍤", "🦑", "🐙", "🦞", "🦀", "🦪", "🍳", "🥯", "🥨", "🫓", "🧇", "🍩", "🧁", "🥧", "🍭",
        "🍌", "🍐", "🍓", "🍒", "🍇", "🍉", "🍋", "🍍", "🥭", "🍑", "🥝", "🥥", "🥑", "🥒", "🌽", "🌶️", "🧄", "🌰", "🍵", "🧋", "🥛", "🫖",
    ].filter { extra in !SteelFoodSignModel.pictures.contains { $0.sign == extra } }
}
