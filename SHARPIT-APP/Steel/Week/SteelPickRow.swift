import SwiftUI

/// A session the coach offers, taken or left at its end. The line opens it when it has more to say; else the
/// whole line answers.
struct SteelPickRow: View {
    let sport: V1ActivityType
    let name: String
    let when: String
    var detail: String?
    /// Nil while there is nothing to choose yet.
    var isKept: Bool?
    /// The session goes: its name is struck out.
    var isGone = false
    var isKey = false
    var open: (() -> Void)?
    var toggle: () -> Void = {}

    var body: some View {
        HStack(spacing: 6) {
            Button(action: open ?? toggle) { words }
                .buttonStyle(.sharpitPressable)
                .disabled(open == nil && isKept == nil)
                .accessibilityHint(open == nil ? "" : String(localized: "Ouvre le détail de la séance"))
            if let isKept {
                Button(action: toggle) {
                    Image(systemName: isKept ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24)).foregroundStyle(isKept ? SharpitColor.foreground : SharpitColor.outline)
                        .contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityValue(isKept ? Text("Gardée") : Text("Écartée"))
                .accessibilityAddTraits(isKept ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) { CliniqueDivider() }
    }

    private var words: some View {
        HStack(alignment: .top, spacing: 14) {
            SteelEngraving(mark: .symbol(sport.steelSymbol), ink: sport.steelInk, isLit: isKept != false && !isGone, size: 26).frame(width: 38)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(SteelType.font(16, weight: .medium)).strikethrough(isGone)
                    if isKey { Image(systemName: "key.fill").font(.system(size: 11, weight: .semibold)).rotationEffect(.degrees(-45)).foregroundStyle(SharpitColor.slate).accessibilityLabel("séance clé") }
                }
                Text(when).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                if let detail, !detail.isEmpty { Text(detail).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.foreground.opacity(0.84)).padding(.top, 3) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .opacity(isKept == false ? 0.55 : 1)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// What the athlete tells the coach: what is said most in a touch, the rest in their own words.
struct SteelTellField: View {
    let prompt: String
    let wishes: [String]
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SteelWordFlow(gap: 8) { ForEach(wishes, id: \.self, content: wish) }
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(SteelColor.prompt), axis: .vertical)
                .font(SteelType.label).lineLimit(2...6).padding(18).steelTile(in: .rect(cornerRadius: SharpitRadius.large))
        }
    }

    /// Added to what is typed, or taken back out of it.
    private func wish(_ wish: String) -> some View {
        let isOn = PlanGeneratorReadout.holds(wish, in: text)
        return Button { withAnimation(.snappy) { text = PlanGeneratorReadout.toggling(wish, in: text) } } label: {
            Text(wish).font(SteelType.font(16, weight: .medium, relativeTo: .subheadline))
                .foregroundStyle(isOn ? SharpitColor.primaryForeground : SharpitColor.foreground)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .glassEffect(.regular.tint(isOn ? SharpitColor.primary : SharpitColor.slate.opacity(0.09)).interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The coach's work on the plan is in SharpIt Pro: said in a sentence, whose word opens the offer.
struct SteelProAsk: View {
    let lead: String
    let note: String
    @State private var isAsking = false
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SteelWordFlow {
                SteelSentence(lead, size: 26)
                GlassWord("SharpIt Pro.") { isAsking = true }
            }
            Text(note).steelProse()
        }
        .sheet(isPresented: $isAsking) { if let pro { SteelProPage(store: pro) } }
    }
}
