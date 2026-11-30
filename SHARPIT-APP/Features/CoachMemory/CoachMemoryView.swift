import SwiftUI

/// Coach → Mémoire: one grouped list answering the athlete's three questions — what the coach
/// knows (their own words, pains, things to keep in mind), what it does on its own (check-ins),
/// and how to tell it something (each section's add row, at its foot). No filters, no floating
/// button: a section per kind says what a filter said, and its add row opens on that kind
/// (the athlete's remark, 2026-11-30). Dated trips and constraints shape the calendar, so they
/// live in Plan (`PlanTripsView`).
struct CoachMemoryView: View {
    @State private var store: CoachMemoryStore
    @State private var route: CoachMemoryFormRoute?
    @State private var checkIns: CoachCheckInsStore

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

    var body: some View {
        List {
            ownWords
            entries(String(localized: "Douleurs et blessures"), pains, add: String(localized: "Signaler une douleur"), kind: .injury)
            entries(String(localized: "À retenir"), notes, add: String(localized: "Ajouter une info"), kind: .note)
            checkInsSection
        }
        .sharpitGroupedList(wash: .coach)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Mémoire du coach")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $route) { route in
            switch route {
            case .newCheckIn: CoachCheckInForm(store: checkIns)
            case .add(let kind): CoachMemoryEntryForm(store: store, kinds: [kind], entry: nil)
            case .edit(let entry): CoachMemoryEntryForm(store: store, kinds: [entry.type], entry: entry)
            case .new: CoachMemoryEntryForm(store: store, kinds: [.note], entry: nil)
            }
        }
        .task { await store.load() }
        .task { await checkIns.load() }
        .refreshable {
            await store.load()
            await checkIns.load()
        }
    }

    /// The athlete's own words about themselves, which the coach reads before anything else.
    private var ownWords: some View {
        Section(eyebrow: String(localized: "En tes mots"), footer: String(localized: "Le coach lit ce texte avant chaque réponse.")) {
            TextEditor(text: $store.profileContextText)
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

    /// One kind of kept entry: each line opens to be corrected, swipes to be erased, and the
    /// section ends on the row that adds one more.
    private func entries(_ title: String, _ entries: [CoachMemoryEntry], add: String, kind: CoachMemoryType) -> some View {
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
            addRow(add) { route = .add(kind) }
        }
        .sharpitListRows()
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
            if checkIns.checkIns.count < CoachCheckInReadout.maximum {
                addRow(String(localized: "Programmer un point")) { route = .newCheckIn }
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

    /// The section's way to add one more, at its foot, as a system list does.
    private func addRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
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
