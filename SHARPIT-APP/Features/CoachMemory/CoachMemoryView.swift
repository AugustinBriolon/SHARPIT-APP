import SwiftUI

/// Coach → Mémoire: what the coach keeps about the athlete, in sections that show only once
/// they hold something — their own words, pains, things to keep in mind, check-ins. One « + »
/// at the top right says it all: it offers the kinds of note, and a section appears with its
/// first line (the athlete's call, 2026-11-30). With nothing kept, the page says what memory is
/// for and offers the same choice. Dated trips and constraints shape the calendar, so they live
/// in Plan (`PlanTripsView`).
struct CoachMemoryView: View {
    @State private var store: CoachMemoryStore
    @State private var route: CoachMemoryFormRoute?
    @State private var checkIns: CoachCheckInsStore
    /// A pain is told once, to Santé's zones: the coach reads them, the plan protects them and
    /// their follow-up asks about them. Told here as a memory note, it reached none of that.
    @State private var zones: SensitiveZonesStore
    @State private var isDeclaringPain = false
    @State private var editingZone: V1SensitiveZone?
    @State private var hasLoaded = false
    /// « En tes mots » picked from the menu: its section shows, empty, until saved or left.
    @State private var isWritingContext = false
    @FocusState private var isContextFocused: Bool

    init(
        client: any CoachMemoryServing,
        checkInClient: any CoachCheckInServing = CoachCheckInClient(),
        zones: SensitiveZonesStore? = nil,
        tokenProvider: @escaping () async throws -> String
    ) {
        _zones = State(initialValue: zones ?? SensitiveZonesStore(tokenProvider: tokenProvider))
        _store = State(initialValue: CoachMemoryStore(client: client, tokenProvider: tokenProvider))
        _checkIns = State(initialValue: CoachCheckInsStore(client: checkInClient, tokenProvider: tokenProvider))
    }

    /// Pains kept as memory notes before they were told to Santé: still read by the coach.
    private var pains: [CoachMemoryEntry] { store.entries.filter { $0.type == .injury } }
    private var painZones: [V1SensitiveZone] { zones.zones?.openPains ?? [] }
    /// A preference and a note read the same to the coach: one section, « À retenir ».
    private var notes: [CoachMemoryEntry] { store.entries.filter { $0.type == .preference || $0.type == .note } }
    private var showsContext: Bool { !store.lastSavedContext.isEmpty || isWritingContext }
    /// The block is a field while it is being written, or holds words not saved yet.
    private var isEditingContext: Bool { isWritingContext || store.isContextDirty || store.lastSavedContext.isEmpty }
    private var isEmpty: Bool {
        !showsContext && pains.isEmpty && painZones.isEmpty && notes.isEmpty && checkIns.checkIns.isEmpty
    }

    var body: some View {
        content
            .navigationTitle("Mémoire du coach")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if !isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Menu { addChoices } label: { Image(systemName: "plus") }
                            .accessibilityLabel("Dire quelque chose au coach")
                    }
                }
            }
            .navigationDestination(item: $route) { route in
                switch route {
                case .newCheckIn: CoachCheckInForm(store: checkIns)
                case .add(let kind): CoachMemoryEntryForm(store: store, kinds: [kind], entry: nil)
                case .edit(let entry): CoachMemoryEntryForm(store: store, kinds: [entry.type], entry: entry)
                case .new: CoachMemoryEntryForm(store: store, kinds: [.note], entry: nil)
                }
            }
            .sheet(isPresented: $isDeclaringPain) {
                SensitiveZoneFormSheet(
                    draft: SensitiveZoneDraft(),
                    bodyParts: zones.zones?.bodyParts ?? [],
                    figure: zones.figure,
                    isNew: true
                ) { draft in
                    await zones.declare(draft)
                }
            }
            .sheet(item: $editingZone) { zone in
                SensitiveZoneFormSheet(
                    draft: SensitiveZoneDraft(zone: zone, offered: zones.zones?.bodyParts ?? []),
                    bodyParts: zones.zones?.bodyParts ?? [],
                    figure: zones.figure,
                    isNew: false
                ) { draft in
                    await zones.update(zone, with: draft)
                }
            }
            .task {
                async let memory: Void = store.load()
                async let points: Void = checkIns.load()
                async let declared: Void = zones.load()
                _ = await (memory, points, declared)
                hasLoaded = true
            }
    }

    @ViewBuilder private var content: some View {
        if !hasLoaded {
            // The page's own sections, their lines redacted: never a spinner in its place.
            List {
                ForEach([String(localized: "En tes mots"), String(localized: "À retenir")], id: \.self) { title in
                    Section(eyebrow: title) {
                        HStack(alignment: .top, spacing: 12) {
                            CoachMemoryTile(look: CoachMemoryReadout.look(.note))
                            Text("Une habitude, une contrainte, un détail utile au coach")
                                .font(SharpitTypography.body)
                        }
                        .redacted(reason: .placeholder)
                    }
                    .sharpitListRows()
                }
            }
            .sharpitGroupedList(wash: .coach)
            .scrollDisabled(true)
            .accessibilityHidden(true)
        } else if !store.hasLoaded {
            // Not read is not empty: saying « rien retenu » here invited the athlete to write
            // over words the server still holds.
            SharpitStateMessage.failed(store.errorMessage ?? String(localized: "Impossible de charger la mémoire du coach")) {
                Task { await store.load() }
            }
        } else if isEmpty {
            emptyState
        } else {
            List {
                if showsContext { ownWords }
                painsSection
                entries(String(localized: "À retenir"), notes)
                if !checkIns.checkIns.isEmpty { checkInsSection }
            }
            .sharpitGroupedList(wash: .coach)
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await store.load()
                await checkIns.load()
            }
        }
    }

    /// The kinds of note, each with its symbol; one already there or at its limit is left out.
    @ViewBuilder private var addChoices: some View {
        if !showsContext {
            Button { writeContext() } label: { Label("Te présenter", systemImage: "person.text.rectangle") }
        }
        Button { isDeclaringPain = true } label: { Label("Signaler une douleur", systemImage: CoachMemoryType.injury.symbol) }
        Button { route = .add(.note) } label: { Label("Ajouter une info", systemImage: CoachMemoryType.note.symbol) }
        if checkIns.checkIns.count < CoachCheckInReadout.maximum {
            Button { route = .newCheckIn } label: { Label("Programmer un point", systemImage: "clock") }
        }
    }

    private func writeContext() {
        isWritingContext = true
        // The section has to be on screen before its editor can take the keyboard.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            isContextFocused = true
        }
    }

    /// Nothing kept yet: what memory is for, and the same choices as the « + ».
    private var emptyState: some View {
        VStack(spacing: 26) {
            SharpitStateMessage(
                title: String(localized: "Le coach n’a encore rien retenu"),
                symbol: "brain.head.profile",
                detail: String(localized: "Une douleur, une habitude, ton emploi du temps : dis-le une fois, il s’en souviendra dans ses plans et ses réponses."),
                showsBackground: false
            )
            .fixedSize(horizontal: false, vertical: true)
            Menu { addChoices } label: { Text("Dire quelque chose au coach").frame(maxWidth: 280) }
                .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cliniqueSheet(wash: .coach, height: 240)
    }

    /// The athlete's own words about themselves, which the coach reads before anything else:
    /// read as a block, and opened to be written with « Modifier ».
    private var ownWords: some View {
        Section(eyebrow: String(localized: "En tes mots")) {
            VStack(alignment: .leading, spacing: 10) {
                if isEditingContext {
                    TextField(
                        String(localized: "Ton métier, tes horaires, ton historique sportif…"),
                        text: $store.profileContextText,
                        axis: .vertical
                    )
                    .focused($isContextFocused)
                    .lineLimit(3...12)
                    .font(SharpitTypography.body)
                    HStack {
                        Button("Enregistrer") {
                            Task { await store.saveContext() }
                            isWritingContext = false
                            isContextFocused = false
                        }
                        .font(SharpitTypography.bodyEmphasis)
                        .disabled(!store.isContextDirty)
                        Spacer()
                        Text("\(store.profileContextText.count) / 4 000")
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                            .monospacedDigit()
                    }
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        CoachMemoryTile(look: ("quote.opening", SharpitColor.pillarCoach))
                        Text(store.profileContextText)
                            .font(SharpitTypography.body)
                            .foregroundStyle(SharpitColor.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Text("Le coach lit ce texte avant chaque réponse.")
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                        Spacer(minLength: SharpitSpacing.xs)
                        Button("Modifier") { writeContext() }
                            .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote))
                            .foregroundStyle(SharpitColor.foreground)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cliniqueCard()
            .buttonStyle(.borderless)
        }
        .sharpitListRows()
        .listRowSeparator(.hidden)
    }

    /// The zones told to Santé, then the pains kept as notes before that: a zone opens on its
    /// own questions, a note on its form.
    @ViewBuilder private var painsSection: some View {
        if !painZones.isEmpty || !pains.isEmpty {
            Section(eyebrow: String(localized: "Douleurs et blessures")) {
                ForEach(painZones) { zone in
                    Button { editingZone = zone } label: {
                        HStack(alignment: .top, spacing: 12) {
                            CoachMemoryTile(look: CoachMemoryReadout.look(.injury))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(zone.title)
                                    .font(SharpitTypography.body)
                                    .foregroundStyle(SharpitColor.foreground)
                                    .multilineTextAlignment(.leading)
                                Text(zone.strategyLabel)
                                    .font(SharpitTypography.meta)
                                    .foregroundStyle(SharpitColor.slate)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            // The last reading, where one was given.
                            if let severity = zone.severity {
                                CliniqueStatusPill("\(severity)/10", status: .unknown)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Ouvre pour corriger")
                }
                ForEach(pains) { entry in
                    Button { route = .edit(entry) } label: { row(entry) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Ouvre pour corriger")
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            SharpitSwipeDeleteButton(title: String(localized: "Effacer")) {
                                Task { await store.deleteEntry(id: entry.id) }
                            }
                        }
                }
            }
            .sharpitListRows()
        }
    }

    /// One kind of kept entry, shown once it holds one: each line opens to be corrected and
    /// swipes to be erased.
    @ViewBuilder private func entries(_ title: String, _ entries: [CoachMemoryEntry]) -> some View {
        if !entries.isEmpty {
            Section(eyebrow: title) {
                ForEach(entries) { entry in
                    Button { route = .edit(entry) } label: { row(entry) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Ouvre pour corriger")
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            SharpitSwipeDeleteButton(title: String(localized: "Effacer")) {
                                Task { await store.deleteEntry(id: entry.id) }
                            }
                        }
                }
            }
            .sharpitListRows()
        }
    }

    private func row(_ entry: CoachMemoryEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CoachMemoryTile(look: CoachMemoryReadout.look(entry.type))
            entryText(entry)
        }
        .contentShape(.rect)
    }

    private func entryText(_ entry: CoachMemoryEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(CoachMemoryReadout.text(entry))
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: SharpitSpacing.xs) {
                Text(CoachMemoryReadout.kept(entry))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .monospacedDigit()
                if entry.trainingConstraint != .full {
                    CliniqueStatusPill(String(localized: "Pèse sur le plan"), status: .watch)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// « Points de suivi » (SHARPIT ADR-164): what the athlete asked the coach to look at, on
    /// which days; each paused with its switch or erased with a swipe.
    private var checkInsSection: some View {
        Section(
            eyebrow: String(localized: "Points de suivi"),
            footer: String(localized: "Le coach t’écrit à l’heure choisie, avec tes données du jour. Touche un point pour le mettre en pause.")
        ) {
            ForEach(checkIns.checkIns) { checkIn in
                checkInRow(checkIn)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        SharpitSwipeDeleteButton { Task { await checkIns.delete(checkIn) } }
                    }
            }
        }
        .sharpitListRows()
    }

    /// A tap pauses the point or takes it up again; its pill says which it is.
    private func checkInRow(_ checkIn: V1CoachCheckIn) -> some View {
        Button {
            Task { await checkIns.setActive(checkIn, !checkIn.active) }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                CoachMemoryTile(look: ("clock.fill", SharpitColor.pillarCoach))
                    .opacity(checkIn.active ? 1 : 0.5)
                VStack(alignment: .leading, spacing: 4) {
                    Text(checkIn.instruction)
                        .font(SharpitTypography.body)
                        .foregroundStyle(checkIn.active ? SharpitColor.foreground : SharpitColor.slate)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(CoachCheckInReadout.when(checkIn))
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                CliniqueStatusPill(
                    checkIn.active ? String(localized: "Actif") : String(localized: "En pause"),
                    status: checkIn.active ? .good : .unknown
                )
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(checkIn.active ? "Met ce point en pause" : "Reprend ce point")
    }
}

/// An entry's kind at a glance: its glyph on a tile washed in its colour — a pain in the alert
/// red, what the coach keeps in its violet.
/// Shared with a photographed meal's coach reading (`MealPhotoCoachReading`).
struct CoachMemoryTile: View {
    let look: (symbol: String, tint: Color)

    var body: some View {
        Image(systemName: look.symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(look.tint)
            .frame(width: 34, height: 34)
            .background(look.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// How the coach's memory words an entry.
nonisolated enum CoachMemoryReadout {
    /// The note when there is one — it is the athlete's sentence — else the entry's name. A
    /// leading machine tag (« [Playbook CONTINUE] », written by the coach's tool before
    /// 2026-11-30) is not the athlete's to read.
    static func text(_ entry: CoachMemoryEntry) -> String {
        guard let note = entry.note.map(withoutTag), !note.isEmpty else { return entry.displayTitle }
        guard let label = entry.label, !label.isEmpty, label != note else { return note }
        return "\(label) : \(note)"
    }

    /// The tile an entry wears: a pain in the alert family, a note or preference in the coach's violet.
    static func look(_ type: CoachMemoryType) -> (symbol: String, tint: Color) {
        switch type {
        case .injury: ("bandage.fill", CliniqueStatus.alert.foreground)
        default: ("lightbulb.fill", SharpitColor.pillarCoach)
        }
    }

    /// « Retenu le 18 mars »: the section already says the kind.
    @MainActor static func kept(_ entry: CoachMemoryEntry, locale: Locale = SharpitLocale.current) -> String {
        let day = entry.startDate.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        return String(localized: "Retenu le \(day)")
    }

    private static func withoutTag(_ note: String) -> String {
        guard note.hasPrefix("["), let close = note.firstIndex(of: "]") else { return note }
        return note[note.index(after: close)...].trimmingCharacters(in: .whitespaces)
    }
}
