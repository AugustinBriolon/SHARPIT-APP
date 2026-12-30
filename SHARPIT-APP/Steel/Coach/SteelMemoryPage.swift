import SwiftUI

/// What the coach keeps of the athlete. Telling it something comes first; then their own words, their body,
/// the days apart, their habits, and when it writes. What it lacks is asked for, one line each.
struct SteelMemoryPage: View {
    let store: SteelCoachStore
    /// The sore places told to the body: they are kept there, and shown here.
    var pains: [V1SensitiveZone] = []
    let openZones: () -> Void

    private enum Leaf: Hashable, Identifiable {
        case words, reminder
        case new(CoachMemoryType)
        case entry(CoachMemoryEntry)

        var id: Self { self }
    }

    @State private var leaf: Leaf?
    @State private var leaving: V1CoachCheckIn?
    @State private var forgetting: CoachMemoryEntry?

    private var memory: CoachMemoryStore { store.memory }
    private var said: String { memory.profileContextText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        SteelLeaf(small: String(localized: "Ce que je retiens")) {
            if !memory.hasLoaded {
                if let failure = memory.errorMessage {
                    SteelWordFlow {
                        SteelSentence(String(localized: "Je n’arrive pas à le lire,"), size: 26)
                        GlassWord(String(localized: "réessayer ?")) { Task { await memory.load() } }
                    }
                    .padding(.top, SharpitSpacing.md)
                    Text(failure).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
                } else {
                    SteelSentence(String(localized: "Je rassemble mes notes"), size: 26).padding(.top, SharpitSpacing.md)
                }
            } else {
                head.padding(.top, SharpitSpacing.md)
                tell.padding(.top, SharpitSpacing.md)
                words.padding(.top, SharpitSpacing.md)
                bodily
                group(String(localized: "Tes jours à part"), dated.filter { !Self.isOver($0) })
                group(String(localized: "Tes habitudes"), entries([.note, .preference]))
                reminders
                lacking
                over
            }
        }
        .steelSheet(item: $leaf) { leaf in
            Group {
                switch leaf {
                case .words: SteelOwnWordsPage(memory: memory)
                case .new(let kind): SteelRememberPage(memory: memory, kind: kind, openZones: { away() })
                case .entry(let entry): SteelRememberPage(memory: memory, entry: entry, openZones: { away() })
                case .reminder: SteelReminderPage(store: store.checkIns)
                }
            }
        }
        .confirmationDialog("Ne plus t’écrire là-dessus ?", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), titleVisibility: .visible, presenting: leaving) { checkIn in
            Button("Supprimer", role: .destructive) { Task { await store.checkIns.delete(checkIn) } }
            Button("Annuler", role: .cancel) {}
        } message: { Text($0.instruction) }
        .confirmationDialog("Oublier ceci ?", isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } }), titleVisibility: .visible, presenting: forgetting) { entry in
            Button("Oublier", role: .destructive) { Task { await memory.deleteEntry(id: entry.id) } }
            Button("Annuler", role: .cancel) {}
        } message: { Text(SteelMemoryRow.name($0)) }
        .task { await memory.load() }
        .task { await SharpitLastAnswer.load(store.checkIns) { await store.checkIns.load() } }
    }

    private func away() {
        leaf = nil
        openZones()
    }

    // MARK: - What is kept

    private func entries(_ kinds: Set<CoachMemoryType>) -> [CoachMemoryEntry] {
        memory.entries.filter { kinds.contains($0.type) }.sorted { $0.startDate < $1.startDate }
    }

    private var dated: [CoachMemoryEntry] { entries([.travel, .constraint]) }

    static func isOver(_ entry: CoachMemoryEntry, now: Date = .now) -> Bool {
        !entry.type.isOpenEnded && Calendar.current.startOfDay(for: MemoryEntryDraft(entry: entry).endDay) < Calendar.current.startOfDay(for: now)
    }

    // MARK: - Head

    private var head: some View {
        let count = memory.entries.filter { !Self.isOver($0) }.count + pains.count + (said.isEmpty ? 0 : 1)
        return VStack(alignment: .leading, spacing: 6) {
            SteelSentence(count == 0 ? String(localized: "Apprends-moi qui tu es.") : count == 1 ? String(localized: "Je sais 1 chose de toi.") : String(localized: "Je sais \(count) choses de toi."))
            Text("Je m’en sers pour te répondre et pour bâtir ton plan.").font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Where a new thing is told, as food is searched for: at the top, never at the end of a list.
    private var tell: some View {
        Button { leaf = .new(.note) } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold))
                Text("Retiens que…").font(SteelType.label).foregroundStyle(SteelColor.prompt)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18).frame(minHeight: 52).steelTile().contentShape(.capsule)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel("Retiens ceci")
    }

    /// Their own words, a few lines of them: the whole opens at the touch.
    private var words: some View {
        Button { leaf = .words } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "quote.opening").font(.system(size: 13, weight: .semibold)).foregroundStyle(SteelInk.indigo.color)
                    Text("Toi, en tes mots").font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline))
                    Spacer(minLength: 0)
                    Image(systemName: "pencil").font(.system(size: 13, weight: .semibold)).foregroundStyle(SharpitColor.slate)
                }
                Text(said.isEmpty ? String(localized: "Ton passé de sportif, tes horaires, ce que tu vises.") : said)
                    .font(SteelType.label).lineSpacing(3).lineLimit(5)
                    .foregroundStyle(said.isEmpty ? AnyShapeStyle(SharpitColor.slate) : AnyShapeStyle(.primary))
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .steelTile(in: .rect(cornerRadius: SharpitRadius.panel, style: .continuous))
            .contentShape(.rect(cornerRadius: SharpitRadius.panel))
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Changer mes mots")
    }

    // MARK: - Sections

    @ViewBuilder
    private var bodily: some View {
        let kept = entries([.injury]).filter { !Self.isOver($0) }
        if !pains.isEmpty || !kept.isEmpty {
            SteelHead(title: String(localized: "Ton corps")).padding(.top, SharpitSpacing.xl)
            ForEach(pains) { zone in
                Button(action: openZones) {
                    SteelItem(name: zone.title, note: zone.strategyLabel, mark: SteelEngraving(mark: .symbol("bandage.fill"), ink: .rose, isLit: true, size: 26)) {
                        if let severity = zone.severity {
                            HStack(spacing: 10) {
                                SteelPainDots(severity: severity).frame(width: 72)
                                SteelItemValue(text: "\(severity)/10").frame(minWidth: 40, alignment: .trailing)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            ForEach(kept) { row($0) }
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ kept: [CoachMemoryEntry]) -> some View {
        if !kept.isEmpty {
            SteelHead(title: title).padding(.top, SharpitSpacing.xl)
            ForEach(kept) { row($0) }
        }
    }

    private func row(_ entry: CoachMemoryEntry) -> some View {
        Button { leaf = .entry(entry) } label: { SteelMemoryRow(entry: entry) }
            .buttonStyle(.plain)
            .steelHold([
                SteelChoice(title: String(localized: "Corriger"), symbol: "pencil") { leaf = .entry(entry) },
                SteelChoice(title: String(localized: "Oublier"), symbol: "trash", isDestructive: true) { forgetting = entry },
            ])
    }

    @ViewBuilder
    private var reminders: some View {
        let kept = store.checkIns.checkIns
        if !kept.isEmpty {
            HStack(alignment: .center) {
                SteelHead(title: String(localized: "Quand je t’écris"))
                SteelMore(choices: (kept.count < CoachCheckInReadout.maximum ? [SteelChoice(title: String(localized: "Ajouter un message"), symbol: "plus") { leaf = .reminder }] : []) + [
                    SteelChoice(title: String(localized: "Supprimer un message"), symbol: "trash", children: kept.map { checkIn in
                        SteelChoice(title: checkIn.instruction, isDestructive: true) { leaving = checkIn }
                    }),
                ])
            }
            .padding(.top, SharpitSpacing.lg)
            ForEach(kept) { checkIn in
                SteelItem(name: SteelCoachReading.plain(CoachCheckInReadout.when(checkIn)), note: checkIn.instruction, mark: SteelEngraving(mark: .symbol("bell.fill"), ink: .sky, isLit: checkIn.active, size: 26)) {
                    Toggle(isOn: Binding(get: { checkIn.active }, set: { isOn in Task { await store.checkIns.setActive(checkIn, isOn) } })) { Text(checkIn.instruction) }
                        .toggleStyle(.steel).labelsHidden()
                }
                .steelHold([SteelChoice(title: String(localized: "Supprimer"), symbol: "trash", isDestructive: true) { leaving = checkIn }])
            }
        }
    }

    /// What was never told, asked for by an example.
    @ViewBuilder
    private var lacking: some View {
        let asks: [(symbol: String, ink: SteelInk, name: String, note: String, leaf: Leaf)] = [
            entries([.note, .preference]).isEmpty ? ("lightbulb.fill", .gold, String(localized: "Une habitude"), String(localized: "« Je nage mieux tôt le matin »"), .new(.note)) : nil,
            dated.contains { $0.type == .constraint && !Self.isOver($0) } ? nil : ("calendar.badge.exclamationmark", .azure, String(localized: "Des jours chargés"), String(localized: "Examens, garde des enfants, gros projet"), .new(.constraint)),
            dated.contains { $0.type == .travel && !Self.isOver($0) } ? nil : ("airplane", .copper, String(localized: "Un déplacement"), String(localized: "Je place tes séances autour"), .new(.travel)),
            store.checkIns.checkIns.isEmpty ? ("bell.fill", .sky, String(localized: "Un message de ma part"), String(localized: "« Demande-moi comment va mon dos le lundi »"), .reminder) : nil,
        ].compactMap(\.self)
        if !asks.isEmpty {
            SteelHead(title: String(localized: "Tu peux aussi me dire")).padding(.top, SharpitSpacing.xl)
            ForEach(asks, id: \.name) { ask in
                Button { leaf = ask.leaf } label: {
                    SteelItem(name: ask.name, note: ask.note, mark: SteelEngraving(mark: .symbol(ask.symbol), ink: ask.ink, size: 26)) {
                        Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(SharpitColor.slate)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Gone by, out of the way and still there to be forgotten.
    @ViewBuilder
    private var over: some View {
        let past = (memory.pastTrips + entries([.travel, .constraint, .injury]).filter { Self.isOver($0) }).sorted { $0.startDate < $1.startDate }
        if !past.isEmpty {
            SteelFoldedItem(name: String(localized: "Passé")) {
                VStack(spacing: 0) { ForEach(past.reversed()) { row($0) } }.foregroundStyle(.primary)
            }
            .padding(.top, SharpitSpacing.lg)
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

    /// Each kind by its own sign, or a page of them is a wall of words.
    private static func mark(_ entry: CoachMemoryEntry) -> SteelEngraving {
        let (symbol, ink): (String, SteelInk) = switch entry.type {
        case .travel: ("airplane", .copper)
        case .constraint: ("calendar.badge.exclamationmark", .azure)
        case .injury: ("bandage.fill", .rose)
        case .preference: ("heart.fill", .plum)
        case .note: ("lightbulb.fill", .gold)
        }
        return SteelEngraving(mark: .symbol(symbol), ink: ink, isLit: true, size: 26)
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
        SteelLeaf(small: String(localized: "Toi, en tes mots")) {
            TextField("Toi, en tes mots", text: $said, prompt: Text("Je cours rarement le lundi, je nage en bassin de 25 m, je veux finir en 12 h").foregroundStyle(SteelColor.prompt), axis: .vertical)
                .font(SteelType.font(26, weight: .semibold)).lineSpacing(4).lineLimit(4...30).focused($isWriting).padding(.top, SharpitSpacing.md)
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
/// « Tu es à Saint-Germain-en-Laye. » holds on one line: a long name is drawn smaller, then cut, never sent under.
struct SteelPlaceSentence: View {
    let lead: String
    let place: String
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            SteelWordFlow {
                SteelSentence(lead, size: 26)
                GlassWord(place, action: open)
            }
        } else {
            HStack(spacing: 6) {
                SteelSentence(lead, size: 26).fixedSize()
                GlassWord(place, action: open).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
            }
        }
    }
}

extension CoachMemoryEntry {
    /// The town alone: « Lyon, France » says no more. A trip without a place keeps its own name.
    var town: String {
        let name = (locationLabel ?? "").prefix { $0 != "," }.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? displayTitle : name
    }
}

struct SteelTripsPage: View {
    let memory: CoachMemoryStore

    private enum Leaf: Hashable, Identifiable {
        case new
        case entry(CoachMemoryEntry)
        case found(CalendarTripCandidate)

        var id: Self { self }
    }

    @State private var leaf: Leaf?
    /// What the calendar suggests and was never told.
    @State private var found: [CalendarTripCandidate] = []

    var body: some View {
        let schedule = PlanTravel.schedule(memory.entries)
        SteelLeaf(small: String(localized: "Déplacements")) {
            Group {
                // Two trips at once: the last one begun is where the athlete is.
                if let now = schedule.current.filter({ $0.type == .travel }).max(by: { $0.startDate < $1.startDate }) {
                    SteelPlaceSentence(lead: String(localized: "Tu es à"), place: now.town + ".") { leaf = .entry(now) }
                } else {
                    SteelWordFlow {
                        if let next = schedule.upcoming.first(where: { $0.type == .travel }) {
                            SteelSentence(String(localized: "Prochain départ,"), size: 26)
                            GlassWord(SteelBodyWords.shortDay(MemoryEntryDraft(entry: next).startDay)) { leaf = .entry(next) }
                        } else if !memory.hasLoaded, let failure = memory.errorMessage {
                            SteelSentence(failure + ",", size: 26)
                            GlassWord(String(localized: "réessayer ?")) { Task { await memory.load() } }
                        } else {
                            SteelSentence(memory.hasLoaded ? String(localized: "Aucun départ prévu.") : String(localized: "Je regarde tes dates"), size: 26)
                        }
                    }
                }
            }
            .padding(.top, SharpitSpacing.md)
            ForEach(schedule.current + schedule.upcoming) { entry in
                Button { leaf = .entry(entry) } label: { SteelMemoryRow(entry: entry) }.buttonStyle(.plain)
            }
            .padding(.top, SharpitSpacing.md)
            if !found.isEmpty {
                SteelHead(title: String(localized: "Dans ton agenda")).padding(.top, SharpitSpacing.xl)
                ForEach(found) { trip in
                    SteelItem(name: trip.title, note: SteelWeekReading.span(trip.firstDay, trip.lastDay)) {
                        HStack(spacing: 4) {
                            SteelSoftButton(String(localized: "Ajouter")) { leaf = .found(trip) }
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
            SteelSoftButton(String(localized: "Un départ"), symbol: "plus") { leaf = .new }.padding(.top, SharpitSpacing.lg)
            if !memory.pastTrips.isEmpty {
                SteelHead(title: String(localized: "Passé")).padding(.top, SharpitSpacing.xl)
                ForEach(memory.pastTrips) { entry in
                    Button { leaf = .entry(entry) } label: { SteelMemoryRow(entry: entry) }.buttonStyle(.plain)
                }
            }
        }
        .steelSheet(item: $leaf) { leaf in
            Group {
                switch leaf {
                case .new: SteelRememberPage(memory: memory, kind: .travel)
                case .entry(let entry): SteelRememberPage(memory: memory, entry: entry)
                case .found(let trip): SteelRememberPage(memory: memory, draft: CalendarTripDetector.draft(trip))
                }
            }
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
