import SwiftUI

/// What the habits change, mornings with against mornings without: what is sure or worth following in full, every gap
/// on one scale, what changes nothing, and what cannot be compared yet (mock-up chosen by the athlete, 2027-01-01,
/// `docs/adr/0121`). Going together is not causing, and the page says so.
struct SteelEffectsPage: View {
    let store: JournalAnalysesStore

    /// What the gaps are read on; nil follows what stands in full.
    @State private var outcome: V1JournalAnalysesDomain.Outcome?
    @State private var told: String?

    var body: some View {
        SteelLeaf(small: store.analyses.map { String(localized: "D’après \($0.daysWithSignal) jours notés") } ?? String(localized: "Ce que ça change"), sky: .gold) {
            if let read = store.analyses {
                if let habits = read.habits {
                    page(habits)
                } else if let reading = read.reading {
                    // A server that does not say yet what it compared.
                    SteelWhy(lead: "", word: reading.headline, reasons: [(reading.verdict, reading.actionHint)].filter { !$0.0.isEmpty }).padding(.top, SharpitSpacing.xs)
                } else {
                    SteelSentence(String(localized: "Encore \(read.remainingDays) jours à noter."), size: 26).padding(.top, SharpitSpacing.xs)
                    SteelTrack(parts: [.init(amount: Double(read.daysWithSignal), color: SteelColor.fill)], total: Double(max(1, read.minDays)), height: 34).padding(.top, SharpitSpacing.lg)
                    quiet(String(localized: "Je compare alors tes jours avec et tes jours sans.")).padding(.top, SharpitSpacing.sm)
                }
            } else if case .failed(let message) = store.phase {
                SteelWordFlow {
                    SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                    GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
                }
                .padding(.top, SharpitSpacing.xs)
                quiet(message)
            } else {
                SteelSentence(String(localized: "Je compare tes jours"), size: 26).padding(.top, SharpitSpacing.xs)
            }
        }
        .task { await SharpitLastAnswer.load(store) { await store.load() } }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
    }

    @ViewBuilder
    private func page(_ habits: V1JournalHabits) -> some View {
        let said = SteelEffectWords.head(habits), sure = habits.contrasts.filter(\.isSure), lead = habits.contrasts.first(where: \.isLead)
        SteelWhy(lead: said.lead, word: said.word, reasons: [
            (String(localized: "Sûr"), String(localized: "L’écart revient trop souvent pour être un hasard")),
            (String(localized: "À confirmer"), String(localized: "Il peut encore venir du hasard : il me faut plus de jours")),
        ]).padding(.top, SharpitSpacing.xs)
        Text(said.note).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
        group(String(localized: "Ce qui t’aide"), sure.filter { $0.delta >= 0 })
        group(String(localized: "Ce qui te freine"), sure.filter { $0.delta < 0 })
        if let lead { group(String(localized: "La piste à suivre"), [lead]) }
        scale(habits.contrasts)
        if !habits.flat.isEmpty {
            SteelPart(title: String(localized: "Ça ne change rien chez toi")) {
                quiet(String(localized: "Avec ou sans, tes matins se ressemblent."))
                SteelWordFlow(gap: 18) {
                    ForEach(habits.flat) { habit in
                        Text(verbatim: "\(SteelEffectWords.sign(habit.factorId)) \(habit.label)").font(SteelType.font(16)).padding(.vertical, 5)
                    }
                }
                .padding(.top, SharpitSpacing.sm)
            }
        }
        if !habits.uncompared.isEmpty {
            SteelPart(title: String(localized: "Je ne peux pas encore comparer")) {
                quiet(String(localized: "Il me faut des jours avec et des jours sans."))
                VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                    ForEach(habits.uncompared) { named($0.factorId, $0.label, SteelEffectWords.missing($0)) }
                }
                .padding(.top, SharpitSpacing.sm)
            }
        }
        if sure.isEmpty, habits.compared > 0 {
            SteelPart(title: String(localized: "Pour en avoir le cœur net")) {
                Text("Change une seule chose pendant sept jours, et continue à noter.").font(SteelType.font(16)).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
            }
        }
        Text("Ces habitudes vont avec tes matins. Ça ne prouve pas qu’elles en sont la cause.").font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
    }

    // MARK: - In full

    @ViewBuilder
    private func group(_ title: String, _ contrasts: [V1JournalContrast]) -> some View {
        if !contrasts.isEmpty {
            SteelPart(title: title) { ForEach(contrasts) { SteelContrast(contrast: $0).padding(.top, SharpitSpacing.md) } }
        }
    }

    // MARK: - Every gap

    @ViewBuilder
    private func scale(_ contrasts: [V1JournalContrast]) -> some View {
        let outcomes = [V1JournalAnalysesDomain.Outcome.recoveryScore, .sleepMinutes, .bodyBattery].filter { one in contrasts.contains { $0.outcome == one } }
        let apart = contrasts.first(where: \.isSure) ?? contrasts.first(where: \.isLead)
        if let first = outcomes.first {
            let shown = outcome ?? apart?.outcome ?? first, rows = contrasts.filter { $0.outcome == shown }.sorted { $0.delta > $1.delta }
            let most = Double(rows.map { abs($0.delta) }.max() ?? 1)
            SteelPart(title: String(localized: "Toutes tes habitudes")) {
                if outcomes.count > 1 {
                    Picker("Ce que ça change", selection: Binding(get: { shown }, set: { next in withAnimation(.smooth) { outcome = next } })) { ForEach(outcomes, id: \.self) { Text(SteelEffectWords.name($0)).tag($0) } }
                        .pickerStyle(.segmented).padding(.top, SharpitSpacing.sm)
                }
                quiet(rows.contains(where: \.isSure) ? String(localized: "Ce qui brille est sûr, le reste est à confirmer.") : String(localized: "En pâle, parce que rien n’est encore sûr.")).padding(.top, SharpitSpacing.xxs)
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Group {
                        Text("te freine")
                        Text("t’aide")
                    }
                    .frame(width: 62)
                    Color.clear.frame(width: 62, height: 1)
                }
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).dynamicTypeSize(...DynamicTypeSize.xxLarge).padding(.top, SharpitSpacing.xs).accessibilityHidden(true)
                ForEach(rows) { line($0, most: most) }
            }
        }
    }

    private func line(_ row: V1JournalContrast, most: Double) -> some View {
        Button { told = row.id } label: {
            SteelBeside(spacing: 6) {
                named(row.factorId, row.label, String(localized: "\(row.withDays.count) fois sur \(row.withDays.count + row.withoutDays.count)")).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    SteelSwing(value: Double(row.delta), most: most, isSure: row.isSure, up: .moss).frame(width: 124, height: 50)
                    Text(SteelEffectWords.short(row)).font(SteelType.font(14, weight: row.isSure ? .semibold : .medium)).foregroundStyle(row.isSure ? SharpitColor.foreground : SharpitColor.slate).lineLimit(1).frame(minWidth: 56, alignment: .trailing)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
        .accessibilityValue(row.isSure ? String(localized: "Sûr") : String(localized: "À confirmer"))
        .steelPopover(isPresented: Binding(get: { told == row.id }, set: { if !$0, told == row.id { told = nil } }), width: 340) { SteelContrast(contrast: row).padding(20) }
    }

    private func named(_ factorId: String, _ label: String, _ note: String) -> some View {
        HStack(spacing: 6) {
            Text(SteelEffectWords.sign(factorId)).font(SteelType.font(19)).frame(width: 28, alignment: .leading).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(SteelType.font(14, weight: .medium)).lineLimit(2)
                Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One habit in full: its gap, what it means, and every morning with it over every morning without.
struct SteelContrast: View {
    let contrast: V1JournalContrast
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "\(SteelEffectWords.sign(contrast.factorId)) \(contrast.label)").font(SteelType.font(16, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            SteelWordFlow(gap: 8) {
                Text(SteelEffectWords.long(contrast)).font(SteelType.font(26, weight: .semibold, relativeTo: .title2)).tracking(-0.6)
                Text(contrast.isSure ? String(localized: "Sûr").lowercasedFirst : String(localized: "À confirmer").lowercasedFirst).font(SteelType.font(14, weight: .medium))
                    .foregroundStyle(!contrast.isSure ? SharpitColor.slate : colorScheme == .dark ? ink.color : SharpitColor.foreground)
            }
            .padding(.top, 2)
            Text(SteelEffectWords.meaning(contrast)).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xxs)
            lane(String(localized: "Avec"), contrast.withDays, contrast.with).padding(.top, SharpitSpacing.md)
            SteelSwarms(with: contrast.withDays, without: contrast.withoutDays, medians: (Double(contrast.with), Double(contrast.without)), ink: ink).frame(height: 152)
                .overlay { lane(String(localized: "Sans"), contrast.withoutDays, contrast.without) }
            SteelEnds(from: SteelEffectWords.ends(contrast.outcome).low, to: SteelEffectWords.ends(contrast.outcome).high).padding(.top, SharpitSpacing.xs)
        }
        .accessibilityElement(children: .combine)
    }

    private var ink: SteelInk { contrast.delta >= 0 ? .moss : .flame }

    private func lane(_ name: String, _ days: [Double], _ middle: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(SteelType.font(14, weight: .semibold))
            Spacer(minLength: 8)
            Text("\(days.count) matins, \(Text(SteelEffectWords.says(middle, contrast.outcome)).fontWeight(.semibold).foregroundStyle(SharpitColor.foreground))").font(SteelType.font(14)).foregroundStyle(SharpitColor.slate)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Every morning a dot, piled where they meet, and a bar at the one in the middle: with the habit above, without below.
private struct SteelSwarms: View {
    let with: [Double]
    let without: [Double]
    let medians: (with: Double, without: Double)
    let ink: SteelInk

    var body: some View {
        SteelLitCanvas { context, size in
            let all = with + without
            guard let low = all.min(), let high = all.max(), high > low else { return }
            func x(_ value: Double) -> CGFloat { 6 + (size.width - 12) * CGFloat((value - low) / (high - low)) }
            let from = x(medians.without), to = x(medians.with)
            context.fill(Path(CGRect(x: min(from, to), y: 6, width: abs(to - from), height: size.height - 4)), with: .color(ink.color.opacity(0.13)))
            swarm(with, around: size.height * 0.2, in: context, color: ink.color.opacity(0.8), x: x)
            swarm(without, around: size.height * 0.84, in: context, color: SharpitColor.slate.opacity(0.55), x: x)
            context.fillLit(CGRect(x: to - 2, y: size.height * 0.2 - 22, width: 4, height: 44), radius: 2, ink: ink)
            context.fill(Path(roundedRect: CGRect(x: from - 2, y: size.height * 0.84 - 22, width: 4, height: 44), cornerRadius: 2), with: .color(SharpitColor.foreground))
        }
        .steelTraced(duration: 0.7)
        .accessibilityHidden(true)
    }

    private func swarm(_ values: [Double], around middle: CGFloat, in context: GraphicsContext, color: Color, x: (Double) -> CGFloat) {
        for (column, count) in SteelEffectWords.piles(values.map { Double(x($0)) }, step: 7).sorted(by: { $0.key < $1.key }) {
            // A pile as tall as its lane closes up rather than run into the other.
            let gap = min(6.2, 44 / CGFloat(max(1, count - 1)))
            for place in 0..<count {
                let y = middle + (CGFloat(place) - CGFloat(count - 1) / 2) * gap
                context.fill(Path(ellipseIn: CGRect(x: CGFloat(column) * 7 - 2.7, y: y - 2.7, width: 5.4, height: 5.4)), with: .color(color))
            }
        }
    }
}

nonisolated enum SteelEffectWords {
    static func sign(_ factorId: String) -> String { JournalCatalogue.trackable(id: factorId)?.emoji ?? "📝" }

    static func name(_ outcome: V1JournalAnalysesDomain.Outcome) -> String {
        switch outcome {
        case .recoveryScore: String(localized: "Récupération")
        case .sleepMinutes: String(localized: "Sommeil")
        case .bodyBattery: "Body Battery"
        }
    }

    static func says(_ value: Int, _ outcome: V1JournalAnalysesDomain.Outcome) -> String { outcome == .sleepMinutes ? SteelBodyWords.minutes(Double(value)) : "\(value)" }

    /// « + 27 min », « − 14 ».
    static func short(_ contrast: V1JournalContrast) -> String {
        contrast.outcome == .sleepMinutes ? SteelSleepWords.gained(Double(contrast.delta)) : (contrast.delta >= 0 ? "+ " : "− ") + "\(abs(contrast.delta))"
    }

    static func long(_ contrast: V1JournalContrast) -> String {
        contrast.outcome == .sleepMinutes ? short(contrast) : String(localized: "\(short(contrast)) points")
    }

    static func ends(_ outcome: V1JournalAnalysesDomain.Outcome) -> (low: String, high: String) {
        switch outcome {
        case .recoveryScore: (String(localized: "récupération basse"), String(localized: "haute"))
        case .sleepMinutes: (String(localized: "nuit courte"), String(localized: "longue"))
        case .bodyBattery: (String(localized: "batterie basse"), String(localized: "haute"))
        }
    }

    /// What goes with the habit, then what keeps it from being sure.
    static func meaning(_ contrast: V1JournalContrast) -> String {
        let isMore = contrast.delta >= 0
        let fact = switch contrast.outcome {
        case .recoveryScore: isMore ? String(localized: "Ta récupération est plus haute ces matins-là.") : String(localized: "Ta récupération est plus basse ces matins-là.")
        case .sleepMinutes: isMore ? String(localized: "Tes nuits sont plus longues avec.") : String(localized: "Tes nuits sont plus courtes avec.")
        case .bodyBattery: isMore ? String(localized: "Ta batterie est plus haute ces matins-là.") : String(localized: "Ta batterie est plus basse ces matins-là.")
        }
        let few = min(contrast.withDays.count, contrast.withoutDays.count)
        return [
            fact,
            contrast.companions > 0 ? String(localized: "Tu les notes ensemble : je ne peux pas dire lequel compte.") : nil,
            contrast.isSure || few > 12 ? nil : contrast.withDays.count < contrast.withoutDays.count ? String(localized: "Je n’ai que \(few) matins avec.") : String(localized: "Je n’ai que \(few) matins sans."),
        ].compactMap(\.self).joined(separator: " ")
    }

    /// « oui presque toujours, 2 jours sans ».
    static func missing(_ habit: V1JournalHabits.Uncompared) -> String {
        if habit.nNo == 0 { return String(localized: "oui à chaque fois") }
        if habit.nYes == 1 { return String(localized: "une seule fois") }
        if habit.nYes <= habit.nNo { return String(localized: "\(habit.nYes) fois seulement") }
        return habit.nNo == 1 ? String(localized: "oui presque toujours, 1 jour sans") : String(localized: "oui presque toujours, \(habit.nNo) jours sans")
    }

    /// The page's sentence, and what it rests on.
    static func head(_ habits: V1JournalHabits) -> (lead: String, word: String, note: String) {
        let sure = habits.contrasts.filter(\.isSure)
        if let first = sure.max(by: { weight($0) < weight($1) }) {
            let habit = first.label.lowercasedFirst
            let lead = switch first.outcome {
            case .recoveryScore: String(localized: "Tu récupères mieux")
            case .sleepMinutes: String(localized: "Tu dors plus")
            case .bodyBattery: String(localized: "Tu as plus d’énergie")
            }
            return (lead, first.delta >= 0 ? String(localized: "avec \(habit).") : String(localized: "sans \(habit)."), sure.count == 1 ? String(localized: "Un effet est sûr, le reste est à confirmer.") : String(localized: "\(sure.count) effets sont sûrs, le reste est à confirmer."))
        }
        let compared = habits.compared == 0 ? String(localized: "Il me faut des jours avec et des jours sans.") : habits.compared == 1 ? String(localized: "J’ai comparé une habitude, tes matins avec et tes matins sans.") : String(localized: "J’ai comparé \(habits.compared) habitudes, tes matins avec et tes matins sans.")
        return habits.contrasts.contains(where: \.isLead) ? (String(localized: "Rien de sûr,"), String(localized: "mais une piste."), compared) : (String(localized: "Rien ne ressort"), String(localized: "pour l’instant."), compared)
    }

    /// Forty minutes of sleep weigh as much as ten points, as the server holds them.
    private static func weight(_ contrast: V1JournalContrast) -> Double { Double(abs(contrast.delta)) / (contrast.outcome == .sleepMinutes ? 40 : 10) }

    /// How many fall in each column, `step` wide.
    static func piles(_ places: [Double], step: Double) -> [Int: Int] { places.reduce(into: [:]) { $0[Int(($1 / step).rounded()), default: 0] += 1 } }
}

/// What the journal follows: searched, or by kind, one switch each.
struct SteelSignalsPage: View {
    let store: JournalStore

    @State private var query = ""
    @State private var category: JournalCategory?
    @State private var isNaming = false
    @State private var name = ""
    @State private var isAskingPro = false
    @State private var removing: JournalCustomItem?
    @Environment(ProStore.self) private var pro: ProStore?

    private var isFull: Bool { !store.prefs.canEnableAnother(isPro: store.isPro) }

    var body: some View {
        let count = store.prefs.enabledCount
        SteelLeaf(small: String(localized: "Journal")) {
            SteelAsk(lead: String(localized: "Tu suis"), word: count == 1 ? String(localized: "1 signal.") : String(localized: "\(count) signaux."), choices: [
                SteelChoice(title: String(localized: "Tous les signaux"), isChosen: category == nil) { withAnimation(.smooth) { category = nil } },
            ] + JournalCategory.allCases.map { option in
                SteelChoice(title: option.label, isChosen: option == category) { withAnimation(.smooth) { category = option } }
            })
            .padding(.top, SharpitSpacing.xs)
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                TextField("Cherche un signal", text: $query, prompt: Text("Cherche un signal").foregroundStyle(SteelColor.prompt)).font(SteelType.label).autocorrectionDisabled()
            }
            .padding(.horizontal, 18).frame(minHeight: 54)
            .steelGlass()
            .padding(.top, SharpitSpacing.sm)
            if isFull {
                SteelWordFlow {
                    SteelSentence(String(localized: "Dix signaux à la fois, plus avec"), size: 16)
                    GlassWord("SharpIt Pro.", size: 16) { isAskingPro = true }
                }
                .padding(.top, SharpitSpacing.md)
            }
            if let failure = store.saveFailure { Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm) }
            mine
            ForEach(JournalCategory.allCases.filter { category == nil || $0 == category }.sorted { $0.sortOrder < $1.sortOrder }) { kind in
                let lines = JournalCatalogue.inCategory(kind).filter(matches)
                if !lines.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SteelHead(title: kind.label).padding(.bottom, 2)
                        ForEach(lines) { SteelSignalSwitch(journal: store, trackable: $0) }
                    }
                    .padding(.top, SharpitSpacing.lg)
                }
            }
            SteelSoftButton(String(localized: "Créer le mien"), symbol: "plus") { if store.isPro { isNaming = true } else { isAskingPro = true } }.padding(.top, SharpitSpacing.lg)
        }
        .alert("Ton signal", isPresented: $isNaming) {
            TextField("Son nom", text: $name)
            Button("Garder") {
                Task { await store.addCustomItem(label: name) }
                name = ""
            }
            Button("Annuler", role: .cancel) { name = "" }
        }
        .confirmationDialog("Supprimer ce signal ?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { item in
            Button("Supprimer", role: .destructive) { Task { await store.removeCustomItem(item.id) } }
        } message: { _ in
            Text("Tu ne le verras plus dans ton journal.")
        }
        .sheet(isPresented: $isAskingPro) { if let pro { SteelProPage(store: pro) } }
    }

    private func matches(_ trackable: JournalTrackable) -> Bool {
        query.isEmpty || trackable.label.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    @ViewBuilder
    private var mine: some View {
        let items = store.prefs.customItems
        if !items.isEmpty, category == nil, query.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Les tiens")).padding(.bottom, 2)
                ForEach(items) { item in
                    SteelSwitchLine(id: item.id, name: item.label, isOn: item.enabled) { wanted in Task { await store.setCustomItemEnabled(item.id, wanted) } }
                        .contextMenu { SharpitDeleteMenuButton { removing = item } }
                        .accessibilityAction(named: "Supprimer") { removing = item }
                }
            }
            .padding(.top, SharpitSpacing.lg)
        }
    }
}

/// The morning said whole: four words, one more if need be.
struct SteelMorningPage: View {
    @State var store: MorningWellnessStore
    let open: SteelOpener
    /// The day told: today, or one gone by.
    var day = TrainingDayId.today()
    /// The mood's own word, for the day's journal.
    var onSaid: (String?) -> Void = { _ in }

    @State private var isWriting = false
    @State private var isKept = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SteelLeaf(small: TrainingDayId.displayName(day)) {
            SteelSentence(isToday ? String(localized: "Comment tu vas ce matin ?") : String(localized: "Comment tu allais ce matin-là ?"), size: 26).padding(.top, SharpitSpacing.xs)
            VStack(spacing: 26) {
                line(String(localized: "Ton moral"), .mood)
                line(String(localized: "Ton énergie"), .energy)
                line(String(localized: "Tes courbatures"), .soreness)
                line(String(localized: "Ton stress"), .stress)
            }
            .padding(.top, SharpitSpacing.lg)
            GlassWord(store.notes.isEmpty ? String(localized: "Autre chose à dire ?") : store.notes, size: 16) { isWriting = true }
                .steelPopover(isPresented: $isWriting) { SteelTextPanel(prompt: String(localized: "Ce que ton coach doit savoir"), text: $store.notes, isLong: true) }
                .padding(.top, SharpitSpacing.lg)
            if case .failed(let message) = store.phase { Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
            if isToday {
                HStack(spacing: 10) {
                    SteelSoftButton(String(localized: "Je suis malade")) { leave(.status) }
                    SteelSoftButton(String(localized: "J’ai mal")) { leave(.zones) }
                }
                .padding(.top, SharpitSpacing.lg)
            }
        } action: {
            Button("C’est noté") {
                guard store.submit() != nil else { return }
                onSaid(store.picks[.mood].flatMap { WellnessScore.allCases.firstIndex(of: $0) }.map { [SteelFace].scale(of: .mood)[$0].name })
                isKept = true
                Task {
                    try? await Task.sleep(for: SharpitWinTiming.seal)
                    dismiss()
                }
            }
            .buttonStyle(.steelTempered).disabled(!store.canSubmit || isKept)
        }
        .sharpitDoneSeal(isKept)
        .task { await store.load() }
    }

    private var isToday: Bool { day == TrainingDayId.today() }

    private func leave(_ opening: SteelOpening) {
        dismiss()
        open(opening)
    }

    private func line(_ name: String, _ dimension: WellnessDimension) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(SteelType.note).foregroundStyle(SharpitColor.slate)
            SteelFaceRule(name: name, faces: .scale(of: dimension), value: Binding(
                get: { store.picks[dimension].flatMap { WellnessScore.allCases.firstIndex(of: $0) } },
                set: { place in if let place { store.pick(WellnessScore.allCases[place], for: dimension) } }
            ))
        }
    }
}
