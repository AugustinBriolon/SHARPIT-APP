import SwiftUI

/// A food's picture on its round tile. A name the words do not know is read by Apple's model.
struct SteelDish: View {
    let name: String
    var side: CGFloat = 44
    @Environment(\.redactionReasons) private var redaction

    init(_ name: String, side: CGFloat = 44) { (self.name, self.side) = (name, side) }

    var body: some View {
        let sign = SteelFoodSigns.shared.sign(name)
        Text(sign)
            .font(.system(size: side * 0.5))
            .id(sign).transition(.scale(scale: 0.4).combined(with: .opacity))
            // On its way, a food is a bare tile: the system would draw a grey block for its picture.
            .opacity(redaction.contains(.placeholder) ? 0 : 1)
            .frame(width: side, height: side)
            .background(SharpitColor.tile, in: .circle)
            .accessibilityHidden(true)
            .task(id: name) {
                // A name being written is read once it rests.
                try? await Task.sleep(for: .milliseconds(500))
                if !Task.isCancelled { SteelFoodSigns.shared.ask(name) }
            }
    }
}

/// One food: its dish, its name over its weight, and what stands at its end.
struct SteelFoodRow<Trailing: View>: View {
    let name: String
    let note: String
    var isToCheck = false
    /// False where the picture is a button of its own, beside the row.
    var showsDish = true
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 14) {
            if showsDish, !typeSize.isAccessibilitySize { SteelDish(name) }
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(SteelType.row).tracking(-0.4).lineLimit(2)
                Text(note).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                if isToCheck { Text("à vérifier").font(SteelType.font(14, weight: .medium, relativeTo: .subheadline)).foregroundStyle(SteelInk.gold.color) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing.layoutPriority(1)
        }
        .frame(minHeight: 60)
        .contentShape(.rect)
    }
}

extension SteelFoodRow where Trailing == SteelEnergy {
    init(_ name: String, note: String, kcal: Double, isToCheck: Bool = false, showsDish: Bool = true) {
        self.init(name: name, note: note, isToCheck: isToCheck, showsDish: showsDish) { SteelEnergy(kcal: kcal) }
    }
}

/// The foods on their way: their own rows, blank and breathing.
struct SteelFoodWait: View {
    var count = 5
    /// Whether the rows to come end with a « + ».
    var hasPlus = true
    /// Names the words know, so none is read by the model; only their length shows.
    private static let names = ["Pain complet", "Yaourt nature, brebis", "Riz basmati", "Pavé de saumon", "Pomme"]

    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<count, id: \.self) { index in
                SteelFoodRow(name: Self.names[index % Self.names.count], note: "100 g, 250 kcal") {
                    if hasPlus { Circle().fill(SharpitColor.tile).frame(width: 44, height: 44) }
                }
                .redacted(reason: .placeholder)
                .sharpitPlaceholderPulse(index: index)
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recherche…")
    }
}

struct SteelEnergy: View {
    let kcal: Double

    var body: some View {
        Text(SteelFoodWords.kcal(kcal)).font(SteelType.font(21, weight: .medium)).tracking(-0.6).contentTransition(.numericText())
            .accessibilityLabel("\(SteelFoodWords.kcal(kcal)) kcal")
    }
}

/// The hour a food was eaten, on the system's wheels: setting it makes it the athlete's own.
struct SteelClockPanel: View {
    @Binding var time: FoodEatenTime

    var body: some View {
        DatePicker("Heure", selection: Binding(get: {
            Calendar.current.date(byAdding: .minute, value: time.minute, to: Calendar.current.startOfDay(for: .now)) ?? .now
        }, set: { date in
            time.minute = FoodEatenTime.minuteOfDay(date)
            time.isSet = true
        }), displayedComponents: .hourAndMinute)
            .datePickerStyle(.wheel).labelsHidden().padding(8)
    }
}

/// The round « + » at the end of a line, that becomes a check for a moment once touched.
struct SteelPlus: View {
    let name: String
    /// False when it only opens the food, which must be read before it is added.
    var adds = true
    let action: () -> Void
    @State private var isDone = false

    var body: some View {
        Button {
            action()
            guard adds else { return }
            withAnimation(.snappy(duration: 0.2)) { isDone = true }
            Task {
                try? await Task.sleep(for: .seconds(1.4))
                withAnimation(.snappy(duration: 0.3)) { isDone = false }
            }
        } label: {
            Image(systemName: isDone ? "checkmark" : "plus").font(.system(size: 16, weight: .semibold)).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .steelGlass(in: .circle)
        .accessibilityLabel("Ajouter \(name)")
    }
}

/// The three parts poured in one length of track, each with its grams under it.
struct SteelMacroTrack: View {
    let macros: SteelMacros
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 0))
        VStack(alignment: .leading, spacing: 12) {
            SteelTrack(parts: SteelMacros.Kind.allCases.map { .init(amount: macros[$0] * $0.kcalPerGram, color: $0.ink.color) }, height: 34)
            layout {
                ForEach(SteelMacros.Kind.allCases, id: \.self) { kind in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(SteelFoodWords.whole(macros[kind])).font(SteelType.font(23, weight: .medium, relativeTo: .title3)).tracking(-0.4).contentTransition(.numericText())
                        HStack(spacing: 5) {
                            Circle().fill(kind.ink.color).frame(width: 8, height: 8)
                            Text(kind.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// A weight: slid on the rule, taken from what is usual, or written when it is known to the gram.
struct SteelGramsPanel: View {
    @Binding var grams: Int
    var presets: [FoodPortion.Preset] = []
    @State private var text = ""
    /// Another rule once a weight was chosen elsewhere: this one opens where it stands.
    @State private var rule = 0
    @FocusState private var isWriting: Bool

    var body: some View {
        VStack(spacing: 14) {
            SteelRule(name: String(localized: "Ton poids en grammes"), value: $grams, scale: SteelRuleScale(range: 1...2_000)).id(rule)
            ForEach(presets) { preset in
                Button(preset.label.replacingOccurrences(of: " · ", with: ", ")) { set(Int(preset.grams.rounded())) }.font(SteelType.label).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 36).contentShape(.rect)
            }
            HStack(spacing: 6) {
                TextField("Écrire", text: $text, prompt: Text("Écrire").foregroundStyle(SteelColor.prompt)).sharpitKeyboard(.numberPad).multilineTextAlignment(.trailing).focused($isWriting).frame(width: 90)
                Text(verbatim: "g")
            }
            .font(SteelType.row)
            .padding(.horizontal, 20).frame(height: 46)
            .steelTile()
            .onChange(of: text) { _, typed in if isWriting, let value = Int(typed), (1...2_000).contains(value) { grams = value } }
            .onChange(of: isWriting) { _, isWriting in if !isWriting { rule += 1 } }
        }
        .padding(.bottom, 16)
    }

    private func set(_ value: Int) {
        grams = min(2_000, max(1, value))
        text = ""
        rule += 1
    }
}

/// A round button over its name: the ways to add a food.
struct SteelFoodWay: View {
    let name: String
    let symbol: String
    /// What it asks first, in a menu; empty when it does one thing.
    var choices: [SteelChoice] = []
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 8) {
            // The glass is the circle's alone: a menu lifts its whole label, name included.
            Group {
                if choices.isEmpty { Button(action: action) { circle }.buttonStyle(.plain) } else { SteelMenu(choices: choices) { circle } }
            }
            .accessibilityLabel(name)
            Text(name).font(SteelType.note).lineLimit(1).minimumScaleFactor(0.7).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var circle: some View {
        Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).frame(width: 60, height: 60).contentShape(.circle).steelGlass(in: .circle)
    }
}

/// The acts of a line held under the finger.
struct SteelHeldChoices: View {
    let choices: [SteelChoice]

    var body: some View {
        ForEach(choices) { choice in
            Button(role: choice.isDestructive ? .destructive : nil, action: choice.action) {
                Label(choice.title, systemImage: choice.symbol ?? "trash")
            }
        }
    }
}

/// A dish's name over its foods, and what can be done with the whole of it.
struct SteelDishHead: View {
    let title: String
    let choices: [SteelChoice]

    var body: some View {
        HStack {
            SteelHead(title: title)
            SteelMenu(choices: choices) {
                Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).foregroundStyle(SharpitColor.slate).frame(width: 44, height: 44).contentShape(.rect)
            }
            .accessibilityLabel("Plus d’actions, \(title)")
        }
    }
}

extension SteelFoodStore {
    func copyChoice(_ meal: FoodLogMeal) -> SteelChoice {
        SteelChoice(title: String(localized: "Copier celui de la veille"), symbol: "doc.on.doc") { Task { await self.log.copyFromPreviousDay(meal) } }
    }

    /// What can be done with a meal nothing is written in.
    func emptyMealChoices(_ meal: FoodLogMeal) -> [SteelChoice] {
        let isSkipped = log.isSkipped(meal)
        return [
            copyChoice(meal),
            SteelChoice(
                title: isSkipped ? String(localized: "Je ne l’ai pas sauté") : String(localized: "J’ai sauté ce repas"), symbol: isSkipped ? "arrow.uturn.backward" : "forward.end"
            ) { Task { await self.log.setSkipped(meal, !isSkipped) } },
        ]
    }
}
