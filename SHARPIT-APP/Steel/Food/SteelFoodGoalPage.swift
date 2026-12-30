import SwiftUI

/// What the athlete aims for each day: an energy and its three parts, told in one sentence.
struct SteelFoodGoalPage: View {
    let store: SteelFoodStore

    /// Tens of kilocalories on the rule: nobody aims at one.
    @State private var tens = 240
    @State private var carbs = 0
    @State private var protein = 0
    @State private var fat = 0
    /// The parts slid as shares of the energy; the grams follow them.
    @State private var isPercent = false
    @State private var carbsPct = 0
    @State private var proteinPct = 0
    @State private var fatPct = 0
    @State private var open: Word?
    @State private var isRead = false
    @Environment(\.dismiss) private var dismiss

    private enum Word: Hashable { case kcal, macro(SteelMacros.Kind) }

    private var kcal: Int { tens * 10 }
    private var split: NutritionTargetSplit { NutritionTargetSplit(kcal: kcal, proteinPct: proteinPct, carbsPct: carbsPct, fatPct: fatPct) }
    private var made: Double { Double(carbs * 4 + protein * 4 + fat * 9) }

    var body: some View {
        if store.knowsGoal { form } else { unread }
    }

    private var unread: some View {
        SteelLeaf(small: String(localized: "Ton objectif")) {
            SteelWordFlow {
                SteelSentence(store.log.failure == nil ? String(localized: "Je lis ton objectif") : String(localized: "Je n’arrive pas à le lire,"), size: 26)
                if store.log.failure != nil { GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } } }
            }
            .padding(.top, SharpitSpacing.xs)
        }
    }

    private var form: some View {
        SteelLeaf(small: String(localized: "Ton objectif")) {
            SteelWordFlow {
                SteelSentence(String(localized: "Je vise"), size: 26)
                word("\(SteelFoodWords.kcal(Double(kcal))) kcal", .kcal, value: $tens, in: 80...800, unit: .tens)
                SteelSentence(String(localized: "par jour, dont"), size: 26)
                part(.carbs, grams: $carbs, in: 0...1_000, share: $carbsPct, end: ",")
                part(.protein, grams: $protein, in: 0...400, share: $proteinPct)
                SteelSentence(String(localized: "et"), size: 26)
                part(.fat, grams: $fat, in: 0...400, share: $fatPct, end: ".")
            }
            .padding(.top, SharpitSpacing.xs)
            GlassWord(isPercent ? String(localized: "en pourcentage") : String(localized: "en grammes"), size: 16) { withAnimation(.smooth) { turn() } }
                .accessibilityHint("Change l’unité des trois parts")
                .padding(.top, SharpitSpacing.md)
            if made > 0 {
                SteelTrack(parts: SteelMacros.Kind.allCases.map { .init(amount: Double(grams($0)) * $0.kcalPerGram, color: $0.ink.color) }, height: 34).padding(.top, SharpitSpacing.xl)
                HStack {
                    ForEach(SteelMacros.Kind.allCases, id: \.self) { kind in
                        Group {
                            // The other reading of what the sentence says.
                            if isPercent { Text(verbatim: "\(grams(kind)) g \(kind.name)") } else { Text("\(Int((Double(grams(kind)) * kind.kcalPerGram / made * 100).rounded())) % \(kind.name)") }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            if isPercent {
                if !split.isBalanced { Text("Les trois parts doivent faire 100 % (\(split.total) % pour l'instant).").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
            } else if abs(made - Double(kcal)) > Double(kcal) * 0.05 {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tes trois parts font \(SteelFoodWords.kcal(made)) kcal.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
                    HStack(spacing: 10) {
                        SteelSoftButton(String(localized: "Garder \(SteelFoodWords.kcal(Double(kcal)))")) { withAnimation(.smooth) { share(kcal) } }
                        SteelSoftButton(String(localized: "Prendre \(SteelFoodWords.kcal(made))")) { withAnimation(.smooth) { tens = min(800, max(80, Int((made / 10).rounded()))) } }
                    }
                }
                .padding(.top, SharpitSpacing.lg)
            }
            if store.trained > 0 { Text("Tes séances s’ajoutent à cet objectif, chaque jour.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
            if store.log.targets != .none {
                SteelSoftButton(String(localized: "Ne plus avoir d’objectif")) {
                    Task { await store.log.setTargets(.none) }
                    dismiss()
                }
                .padding(.top, SharpitSpacing.xl)
            }
        } action: {
            Button("Garder") { keep() }.buttonStyle(.steelTempered).disabled(isPercent && split.targets == nil)
        }
        .task { read() }
        .onChange(of: split) { if isPercent { withAnimation(.smooth) { weigh() } } }
        .onChange(of: open) { before, _ in
            // The energy moved: its parts follow it, as they stood.
            if before == .kcal, isRead, !isPercent { withAnimation(.smooth) { share(kcal) } }
        }
    }

    private func part(_ kind: SteelMacros.Kind, grams: Binding<Int>, in range: ClosedRange<Int>, share: Binding<Int>, end: String = "") -> some View {
        word("\(isPercent ? share.wrappedValue : grams.wrappedValue) \(isPercent ? "%" : "g") \(kind.of)\(end)", .macro(kind), value: isPercent ? share : grams, in: isPercent ? 0...100 : range)
    }

    private func turn() {
        if !isPercent { adopt(.shares(kcal: kcal, proteinG: Double(protein), carbsG: Double(carbs), fatG: Double(fat))) }
        isPercent.toggle()
        if isPercent { weigh() }
    }

    private func adopt(_ split: NutritionTargetSplit) {
        // A share past what its rule holds would stand under no mark.
        (carbsPct, proteinPct, fatPct) = (min(100, split.carbsPct ?? 0), min(100, split.proteinPct ?? 0), min(100, split.fatPct ?? 0))
    }

    /// The grams the shares make, as the server will work them out.
    private func weigh() { (carbs, protein, fat) = (split.carbsG ?? 0, split.proteinG ?? 0, split.fatG ?? 0) }

    private func word(_ text: String, _ word: Word, value: Binding<Int>, in range: ClosedRange<Int>, unit: SteelRuleScale.Unit = .one) -> some View {
        GlassWord(text) { open = word }
            .steelRule(text, value: value, in: range, unit: unit, isPresented: Binding(get: { open == word }, set: { if !$0, open == word { open = nil } }))
    }

    private func grams(_ kind: SteelMacros.Kind) -> Int {
        switch kind {
        case .carbs: carbs
        case .protein: protein
        case .fat: fat
        }
    }

    private func read() {
        guard !isRead else { return }
        let targets = store.log.targets
        tens = (targets.kcal ?? 2_400) / 10
        // Without an answer yet, a usual split to start from: half, a fifth, the rest.
        let split = NutritionTargetSplit(kcal: kcal, proteinPct: 20, carbsPct: 50, fatPct: 30)
        carbs = targets.carbsG.map { Int($0.rounded()) } ?? split.carbsG ?? 0
        protein = targets.proteinG.map { Int($0.rounded()) } ?? split.proteinG ?? 0
        fat = targets.fatG.map { Int($0.rounded()) } ?? split.fatG ?? 0
        if targets.mode == .percent {
            adopt(.prefill(from: targets))
            isPercent = true
        }
        isRead = true
    }

    /// The same parts of another energy.
    private func share(_ kcal: Int) {
        guard made > 0 else { return }
        (carbs, protein, fat) = Self.scaled(carbs: carbs, protein: protein, fat: fat, to: kcal)
    }

    nonisolated static func scaled(carbs: Int, protein: Int, fat: Int, to kcal: Int) -> (Int, Int, Int) {
        let made = Double(carbs * 4 + protein * 4 + fat * 9)
        guard made > 0 else { return (carbs, protein, fat) }
        let ratio = Double(kcal) / made
        func scale(_ grams: Int) -> Int { Int((Double(grams) * ratio).rounded()) }
        return (scale(carbs), scale(protein), scale(fat))
    }

    private func keep() {
        guard let targets = isPercent ? split.targets : V1NutritionTargets(kcal: kcal, proteinG: Double(protein), carbsG: Double(carbs), fatG: Double(fat)) else { return }
        Task { await store.log.setTargets(targets) }
        dismiss()
    }
}

/// What the athlete does not eat: every food is read against it.
struct SteelDietPage: View {
    let journal: JournalStore

    private var diets: [JournalTrackable] { JournalCatalogue.all.filter { $0.kind == .diet } }

    var body: some View {
        let chosen = diets.filter { journal.prefs.isEnabled($0.id) }
        SteelLeaf(small: String(localized: "Ce que tu manges")) {
            SteelSentence(chosen.isEmpty ? String(localized: "Je mange de tout.") : chosen.map(\.label).formatted(.list(type: .and).locale(AppLanguage.locale)) + ".", size: 26).padding(.top, SharpitSpacing.xs)
            Text("Chaque aliment est lu avec ça : je te dis quand il n’y entre pas.").font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
            VStack(spacing: 0) { ForEach(diets) { SteelSignalSwitch(journal: journal, trackable: $0) } }.padding(.top, SharpitSpacing.md)
            if let failure = journal.saveFailure { Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm) }
        }
        .task { if !journal.hasReadPrefs { await journal.load() } }
    }
}
