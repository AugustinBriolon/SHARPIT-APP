import SwiftUI

/// What the coach keeps of the athlete: their own words, what to spare, what to know, when it writes, and
/// the days away.
struct SteelMemoryPage: View {
    let store: SteelCoachStore
    /// The sore places told to the body: they are kept there, and shown here.
    var pains: [V1SensitiveZone] = []
    let openZones: () -> Void

    private enum Leaf: Hashable, Identifiable {
        case words, new, reminder
        case entry(CoachMemoryEntry)

        var id: Self { self }
    }

    @State private var leaf: Leaf?
    @State private var leaving: V1CoachCheckIn?
    @Namespace private var doors

    private var memory: CoachMemoryStore { store.memory }

    var body: some View {
        SteelLeaf(small: String(localized: "Ce que je retiens"), back: String(localized: "Coach")) {
            if !memory.hasLoaded {
                if let failure = memory.errorMessage {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Je n’arrive pas à le lire,"), size: 26)
                        GlassWord(String(localized: "réessayer ?")) { Task { await memory.load() } }
                    }
                    .padding(.top, 14)
                    Text(failure).font(SteelType.note).opacity(0.8).padding(.top, 6)
                } else {
                    SteelSentence(String(localized: "Je rassemble mes notes"), size: 26).padding(.top, 14)
                }
            } else {
                words.padding(.top, 14)
                spared
                section(String(localized: "À savoir"), of: [.note, .preference])
                reminders
                section(String(localized: "Déplacements"), of: [.travel])
                HStack(spacing: 10) {
                    SteelSoftButton(String(localized: "Retiens ceci"), symbol: "plus") { leaf = .new }.matchedTransitionSource(id: Leaf.new, in: doors)
                    if store.checkIns.checkIns.count < CoachCheckInReadout.maximum {
                        SteelSoftButton(String(localized: "Écris-moi")) { leaf = .reminder }.matchedTransitionSource(id: Leaf.reminder, in: doors)
                    }
                }
                .padding(.top, 30)
            }
        }
        .fullScreenCover(item: $leaf) { leaf in
            Group {
                switch leaf {
                case .words: SteelOwnWordsPage(memory: memory)
                case .new: SteelRememberPage(memory: memory, back: String(localized: "Mémoire"), openZones: { away() })
                case .entry(let entry): SteelRememberPage(memory: memory, back: String(localized: "Mémoire"), entry: entry, openZones: { away() })
                case .reminder: SteelReminderPage(store: store.checkIns)
                }
            }
            .navigationTransition(.zoom(sourceID: leaf, in: doors))
        }
        .confirmationDialog("Ne plus t’écrire là-dessus ?", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), titleVisibility: .visible, presenting: leaving) { checkIn in
            Button("Supprimer", role: .destructive) { Task { await store.checkIns.delete(checkIn) } }
            Button("Annuler", role: .cancel) {}
        } message: { Text($0.instruction) }
        .task { await memory.load() }
        .task { await store.checkIns.load() }
    }

    private func away() {
        leaf = nil
        openZones()
    }

    // MARK: - Sections

    @ViewBuilder
    private var words: some View {
        let said = memory.profileContextText.trimmingCharacters(in: .whitespacesAndNewlines)
        if said.isEmpty {
            SteelWordFlow {
                SteelSentence(String(localized: "Pour mieux t’aider,"), size: 26)
                GlassWord(String(localized: "parle-moi de toi.")) { leaf = .words }
            }
            .matchedTransitionSource(id: Leaf.words, in: doors)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                SteelSentence(said, size: said.count < 100 ? 26 : 19).lineSpacing(3)
                GlassWord(String(localized: "Changer mes mots"), size: 17) { leaf = .words }
            }
            .matchedTransitionSource(id: Leaf.words, in: doors)
        }
    }

    @ViewBuilder
    private var spared: some View {
        let kept = memory.entries.filter { $0.type == .injury || $0.type == .constraint }
        if !pains.isEmpty || !kept.isEmpty {
            SteelHead(title: String(localized: "À ménager")).padding(.top, 32)
            ForEach(pains) { zone in
                Button(action: openZones) { SteelItem(zone.title, zone.severity.map { String(localized: "\($0) sur 10") } ?? "", note: zone.strategyLabel) }.buttonStyle(.plain)
            }
            ForEach(kept) { row($0) }
        }
    }

    @ViewBuilder
    private func section(_ title: String, of kinds: Set<CoachMemoryType>) -> some View {
        let kept = memory.entries.filter { kinds.contains($0.type) }.sorted { $0.startDate < $1.startDate }
        if !kept.isEmpty {
            SteelHead(title: title).padding(.top, 28)
            ForEach(kept) { row($0) }
        }
    }

    private func row(_ entry: CoachMemoryEntry) -> some View {
        Button { leaf = .entry(entry) } label: { SteelMemoryRow(entry: entry) }.buttonStyle(.plain).matchedTransitionSource(id: Leaf.entry(entry), in: doors)
    }

    @ViewBuilder
    private var reminders: some View {
        if !store.checkIns.checkIns.isEmpty {
            HStack(alignment: .center) {
                SteelHead(title: String(localized: "Je t’écris"))
                SteelMore(choices: [SteelChoice(title: String(localized: "Supprimer un message"), children: store.checkIns.checkIns.map { checkIn in
                    SteelChoice(title: checkIn.instruction, isDestructive: true) { leaving = checkIn }
                })])
            }
            .padding(.top, 20)
            ForEach(store.checkIns.checkIns) { checkIn in
                Toggle(isOn: Binding(get: { checkIn.active }, set: { isOn in Task { await store.checkIns.setActive(checkIn, isOn) } })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(SteelCoachReading.plain(CoachCheckInReadout.when(checkIn))).font(SteelType.row).tracking(-0.4)
                        Text(checkIn.instruction).font(SteelType.font(14, relativeTo: .subheadline)).opacity(0.78)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.steel)
                .frame(minHeight: 58)
            }
        }
    }
}

/// One thing kept: what it is, then when, or what it leaves possible.
struct SteelMemoryRow: View {
    let entry: CoachMemoryEntry

    var body: some View { SteelItem(Self.name(entry), note: Self.note(entry), mark: Self.mark(entry)).padding(.vertical, entry.type.isOpenEnded ? 4 : 0) }

    static func name(_ entry: CoachMemoryEntry) -> String {
        entry.type.isOpenEnded ? CoachMemoryReadout.text(entry) : entry.displayTitle
    }

    static func note(_ entry: CoachMemoryEntry) -> String? {
        if entry.type.isOpenEnded { return nil }
        let training = TripTraining(constraint: entry.trainingConstraint, allowedDisciplines: entry.allowedDisciplines)
        let left: String? = switch training.mode {
        case .pause: String(localized: "sans entraînement")
        case .lighter: String(localized: "entraînement allégé")
        case .normal: training.allowedDisciplines.map { $0.compactMap(AllowedDiscipline.init(rawValue:)).map { $0.label.lowercasedFirst }.joined(separator: ", ") }
        }
        return [days(entry), entry.type == .injury ? nil : left].compactMap(\.self).joined(separator: ", ")
    }

    /// « 31 janvier – 14 février »; the server keeps a day as a midnight in London.
    static func days(_ entry: CoachMemoryEntry) -> String {
        let draft = MemoryEntryDraft(entry: entry)
        if !draft.hasKnownEnd { return String(localized: "depuis le \(SteelBodyWords.shortDay(draft.startDay))") }
        if Calendar.current.isDate(draft.startDay, inSameDayAs: draft.endDay) { return SteelBodyWords.shortDay(draft.startDay) }
        return SteelWeekReading.span(draft.startDay, draft.endDay)
    }

    private static func mark(_ entry: CoachMemoryEntry) -> SteelEngraving? {
        switch entry.type {
        case .travel: SteelEngraving(mark: .symbol("airplane"), ink: .copper, isLit: entry.isActive, size: 26)
        default: nil
        }
    }
}

/// The athlete in their own words: the text the coach reads before every answer.
struct SteelOwnWordsPage: View {
    let memory: CoachMemoryStore
    @State private var said: String
    @FocusState private var isWriting: Bool
    @Environment(\.dismiss) private var dismiss

    init(memory: CoachMemoryStore) {
        self.memory = memory
        _said = State(initialValue: memory.profileContextText)
    }

    var body: some View {
        SteelLeaf(small: String(localized: "Toi, en tes mots"), back: String(localized: "Mémoire")) {
            TextField("Toi, en tes mots", text: $said, prompt: Text("Je cours rarement le lundi, je nage en bassin de 25 m, je veux finir en 12 h").foregroundStyle(SteelColor.prompt), axis: .vertical)
                .font(SteelType.font(22)).lineSpacing(4).lineLimit(4...30).focused($isWriting).padding(.top, 14)
        } action: {
            Button("Garder") {
                memory.profileContextText = said
                Task { await memory.saveContext() }
                dismiss()
            }
            .buttonStyle(.steelTempered)
            .disabled(said == memory.profileContextText)
        }
        .onAppear { isWriting = true }
    }
}

/// The days away, on a page of their own from Semaine.
struct SteelTripsPage: View {
    let memory: CoachMemoryStore
    let back: String

    private enum Leaf: Hashable, Identifiable {
        case new
        case entry(CoachMemoryEntry)
        case found(CalendarTripCandidate)

        var id: Self { self }
    }

    @State private var leaf: Leaf?
    /// What the calendar suggests and was never told.
    @State private var found: [CalendarTripCandidate] = []
    @Namespace private var doors

    var body: some View {
        let schedule = PlanTravel.schedule(memory.entries)
        SteelLeaf(small: String(localized: "Déplacements"), back: back) {
            SteelWordFlow {
                if let now = schedule.current.first(where: { $0.type == .travel }) {
                    SteelSentence(String(localized: "Tu es à"), size: 26)
                    GlassWord(now.displayTitle + ".") { leaf = .entry(now) }
                } else if let next = schedule.upcoming.first(where: { $0.type == .travel }) {
                    SteelSentence(String(localized: "Prochain départ,"), size: 26)
                    GlassWord(SteelBodyWords.shortDay(MemoryEntryDraft(entry: next).startDay)) { leaf = .entry(next) }
                } else if !memory.hasLoaded, let failure = memory.errorMessage {
                    SteelSentence(failure + ",", size: 26)
                    GlassWord(String(localized: "réessayer ?")) { Task { await memory.load() } }
                } else {
                    SteelSentence(memory.hasLoaded ? String(localized: "Aucun départ prévu.") : String(localized: "Je regarde tes dates"), size: 26)
                }
            }
            .padding(.top, 14)
            ForEach(schedule.current + schedule.upcoming) { entry in
                Button { leaf = .entry(entry) } label: { SteelMemoryRow(entry: entry) }.buttonStyle(.plain).matchedTransitionSource(id: Leaf.entry(entry), in: doors)
            }
            .padding(.top, 14)
            if !found.isEmpty {
                SteelHead(title: String(localized: "Dans ton agenda")).padding(.top, 30)
                ForEach(found) { trip in
                    SteelItem(name: trip.title, note: SteelWeekReading.span(trip.firstDay, trip.lastDay)) {
                        HStack(spacing: 4) {
                            SteelSoftButton(String(localized: "Ajouter")) { leaf = .found(trip) }.matchedTransitionSource(id: Leaf.found(trip), in: doors)
                            Button {
                                CalendarTripDismissals.dismiss(trip.id)
                                withAnimation(.smooth) { found.removeAll { $0.id == trip.id } }
                            } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect) }
                                .buttonStyle(.plain).accessibilityLabel("Ignorer \(trip.title)")
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            SteelSoftButton(String(localized: "Un départ"), symbol: "plus") { leaf = .new }.matchedTransitionSource(id: Leaf.new, in: doors).padding(.top, 26)
        }
        .fullScreenCover(item: $leaf) { leaf in
            let here = String(localized: "Déplacements")
            Group {
                switch leaf {
                case .new: SteelRememberPage(memory: memory, back: here, kind: .travel)
                case .entry(let entry): SteelRememberPage(memory: memory, back: here, entry: entry)
                case .found(let trip): SteelRememberPage(memory: memory, back: here, draft: CalendarTripDetector.draft(trip))
                }
            }
            .navigationTransition(.zoom(sourceID: leaf, in: doors))
        }
        .task {
            await memory.load()
            look()
        }
        .onChange(of: memory.entries) { look() }
    }

    private func look() {
        found = CalendarTripDetector.candidates(AppleCalendarSync.shared.upcomingEventFacts(), declared: memory.entries, dismissed: CalendarTripDismissals.all())
    }
}
