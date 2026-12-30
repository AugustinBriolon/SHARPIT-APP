import SwiftUI

/// What the habits go with, in the server's own words: what helps, what holds back, what is still to be
/// confirmed. Going together is not causing, and the page says so.
struct SteelEffectsPage: View {
    let store: JournalAnalysesStore

    @State private var told: String?

    var body: some View {
        SteelLeaf(small: store.analyses.map { String(localized: "D’après \($0.daysWithSignal) jours notés") } ?? String(localized: "Ce que ça change")) {
            if let read = store.analyses {
                if let reading = read.reading {
                    SteelWhy(lead: "", word: reading.headline, reasons: [(reading.verdict, reading.actionHint)].filter { !$0.0.isEmpty }).padding(.top, SharpitSpacing.xs)
                    group(String(localized: "Ce qui t’aide"), read.lifts, ink: .moss)
                    group(String(localized: "Ce qui te freine"), read.drags, ink: .copper)
                    group(String(localized: "À confirmer"), read.leads, ink: nil)
                    if !read.hasAssociations { Text("Rien ne ressort encore. Continue à noter.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
                    Text("Ces habitudes vont ensemble avec tes nuits et ta récupération. Ça ne prouve pas que l’une cause l’autre.").font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
                } else {
                    SteelSentence(String(localized: "Encore \(read.remainingDays) jours à noter."), size: 26).padding(.top, SharpitSpacing.xs)
                    SteelTrack(parts: [.init(amount: Double(read.daysWithSignal), color: SteelColor.fill)], total: Double(max(1, read.minDays)), height: 34).padding(.top, SharpitSpacing.lg)
                    Text("Je compare alors tes jours avec et tes jours sans.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md)
                }
            } else if case .failed(let message) = store.phase {
                SteelWordFlow {
                    SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                    GlassWord(String(localized: "réessayer ?")) { Task { await store.load() } }
                }
                .padding(.top, SharpitSpacing.xs)
                Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
            } else {
                SteelSentence(String(localized: "Je compare tes jours"), size: 26).padding(.top, SharpitSpacing.xs)
            }
        }
        .task { await SharpitLastAnswer.load(store) { await store.load() } }
    }

    @ViewBuilder
    private func group(_ title: String, _ domains: [V1JournalAnalysesDomain], ink: SteelInk?) -> some View {
        ForEach(domains.filter { !$0.rows.isEmpty }) { domain in
            let most = domain.rows.map { SteelJournalWords.size($0.deltaLabel) }.max() ?? 1
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: title, trailing: domain.title.lowercasedFirst).padding(.bottom, 4)
                ForEach(domain.rows) { row in line(row, id: "\(title)-\(domain.id)-\(row.key)", share: SteelJournalWords.size(row.deltaLabel) / max(1, most), ink: ink) }
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }

    private func line(_ row: V1JournalAnalysesRow, id: String, share: Double, ink: SteelInk?) -> some View {
        Button { told = id } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(row.habit).font(SteelType.row).tracking(-0.4)
                    Spacer(minLength: 8)
                    Text(row.deltaLabel).font(SteelType.font(16, weight: .medium)).tracking(-0.4)
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(SharpitColor.foreground.opacity(0.14)).frame(height: 3)
                        Capsule().fill(ink?.color ?? SharpitColor.foreground.opacity(0.4)).frame(width: max(5, proxy.size.width * share), height: 5)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 6)
            }
            .frame(minHeight: 58).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .steelPopover(isPresented: Binding(get: { told == id }, set: { if !$0, told == id { told = nil } }), width: 300) {
            VStack(alignment: .leading, spacing: 10) {
                Text(row.habit).font(SteelType.font(16, weight: .medium))
                HStack(alignment: .top) {
                    SteelFact(value: row.withLabel, name: String(localized: "avec, \(row.nYes) jours"))
                    SteelFact(value: row.withoutLabel, name: String(localized: "sans, \(row.nNo) jours"))
                }
                Text(row.overlapSentence).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                if let lag = row.lagLabel { Text(lag).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
        }
    }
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
                    SteelSentence(String(localized: "Dix signaux à la fois, plus avec"), size: 17)
                    GlassWord("SharpIt Pro.", size: 17) { isAskingPro = true }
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
            GlassWord(store.notes.isEmpty ? String(localized: "Autre chose à dire ?") : store.notes, size: 17) { isWriting = true }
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
