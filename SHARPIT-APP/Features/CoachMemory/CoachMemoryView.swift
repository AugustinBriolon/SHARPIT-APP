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
    @State private var hasLoaded = false
    /// « En tes mots » picked from the menu: its section shows, empty, until saved or left.
    @State private var isWritingContext = false
    @FocusState private var isContextFocused: Bool

    init(
        client: any CoachMemoryServing,
        checkInClient: any CoachCheckInServing = CoachCheckInClient(),
        tokenProvider: @escaping () async throws -> String
    ) {
        _store = State(initialValue: CoachMemoryStore(client: client, tokenProvider: tokenProvider))
        _checkIns = State(initialValue: CoachCheckInsStore(client: checkInClient, tokenProvider: tokenProvider))
    }

    private var pains: [CoachMemoryEntry] { store.entries.filter { $0.type == .injury } }
    /// A preference and a note read the same to the coach: one section, « À retenir ».
    private var notes: [CoachMemoryEntry] { store.entries.filter { $0.type == .preference || $0.type == .note } }
    private var showsContext: Bool { !store.lastSavedContext.isEmpty || isWritingContext }
    private var isEmpty: Bool { !showsContext && pains.isEmpty && notes.isEmpty && checkIns.checkIns.isEmpty }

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
            .task {
                async let memory: Void = store.load()
                async let points: Void = checkIns.load()
                _ = await (memory, points)
                hasLoaded = true
            }
    }

    @ViewBuilder private var content: some View {
        if !hasLoaded {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .cliniqueSheet(wash: .coach, height: 240)
        } else if isEmpty {
            emptyState
        } else {
            List {
                if showsContext { ownWords }
                entries(String(localized: "Douleurs et blessures"), pains)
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
        Button { route = .add(.injury) } label: { Label("Signaler une douleur", systemImage: CoachMemoryType.injury.symbol) }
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

    /// The athlete's own words about themselves, which the coach reads before anything else.
    private var ownWords: some View {
        Section(eyebrow: String(localized: "En tes mots"), footer: String(localized: "Le coach lit ce texte avant chaque réponse.")) {
            TextEditor(text: $store.profileContextText)
                .focused($isContextFocused)
                .frame(minHeight: 120)
                .font(SharpitTypography.body)
                .scrollContentBackground(.hidden)
                .overlay(alignment: .topLeading) {
                    if store.profileContextText.isEmpty {
                        Text("Ton métier, tes horaires, ton historique sportif…")
                            .font(SharpitTypography.body)
                            .foregroundStyle(SharpitColor.slate)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
            if store.isContextDirty {
                HStack {
                    Button("Enregistrer") { Task { await store.saveContext() } }
                        .font(SharpitTypography.bodyEmphasis)
                    Spacer()
                    Text("\(store.profileContextText.count) / 4 000")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .monospacedDigit()
                }
            }
        }
        .sharpitListRows()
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
        .contentShape(.rect)
    }

    /// « Points de suivi » (SHARPIT ADR-164): what the athlete asked the coach to look at, on
    /// which days; each paused with its switch or erased with a swipe.
    private var checkInsSection: some View {
        Section(
            eyebrow: String(localized: "Points de suivi"),
            footer: String(localized: "Le coach t’écrit à l’heure choisie, avec tes données du jour.")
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

    private func checkInRow(_ checkIn: V1CoachCheckIn) -> some View {
        Toggle(isOn: Binding(
            get: { checkIn.active },
            set: { on in Task { await checkIns.setActive(checkIn, on) } }
        )) {
            VStack(alignment: .leading, spacing: 4) {
                Text(checkIn.instruction)
                    .font(SharpitTypography.body)
                    .foregroundStyle(checkIn.active ? SharpitColor.foreground : SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
                Text(CoachCheckInReadout.when(checkIn))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
        }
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
