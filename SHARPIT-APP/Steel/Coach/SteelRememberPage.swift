import SwiftUI

/// One thing for the coach to keep, told in a sentence: a few words, an obligation, or days away. A pain is
/// told to the body, which follows it.
struct SteelRememberPage: View {
    let memory: CoachMemoryStore
    /// The one corrected; nil for a new one.
    let entry: CoachMemoryEntry?
    /// Nil where a pain cannot be told from here.
    let openZones: (() -> Void)?

    private enum Word { case place, from, to }

    @State private var draft: MemoryEntryDraft
    @State private var asking: Word?
    @State private var places = LocationSearchCompleter()
    @State private var isSending = false
    @State private var isLeaving = false
    @State private var failure: String?
    @State private var reader = NoteKindReader()
    @AppStorage(OnDeviceSuggestionsPreference.storageKey) private var reading = OnDeviceSuggestionsPreference.undecided.rawValue
    @FocusState private var isWriting: Bool
    @FocusState private var isNaming: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let suggester = OnDeviceNoteKindSuggester()
    private static let size: CGFloat = 28

    init(memory: CoachMemoryStore, entry: CoachMemoryEntry? = nil, kind: CoachMemoryType = .note, draft: MemoryEntryDraft? = nil, openZones: (() -> Void)? = nil) {
        (self.memory, self.entry, self.openZones) = (memory, entry, openZones)
        _draft = State(initialValue: entry.map { MemoryEntryDraft(entry: $0) } ?? draft ?? MemoryEntryDraft(type: kind))
    }

    var body: some View {
        SteelLeaf(small: entry != nil ? draft.type.shortLabel : draft.type == .travel ? String(localized: "Un déplacement") : String(localized: "Retiens ceci")) {
            Group { if entry == nil { sentence } else { sentence.steelHead(more) } }.padding(.top, SharpitSpacing.md)
            if draft.hasTraining, draft.training.mode == .normal { sports.padding(.top, SharpitSpacing.lg) }
            if let consequence { Text(consequence).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.lg) }
            told.padding(.top, SharpitSpacing.lg)
            suggestion.padding(.top, SharpitSpacing.lg)
            if entry != nil, draft.type == .injury, !draft.hasKnownEnd {
                SteelSoftButton(String(localized: "C’est guéri"), symbol: "checkmark") {
                    (draft.hasKnownEnd, draft.endDay) = (true, .now)
                    keep()
                }
                .padding(.top, SharpitSpacing.lg)
            }
            if let failure { Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
        } action: {
            Button("Garder", action: keep).buttonStyle(.steelTempered).disabled(isSending || !draft.isComplete)
        }
        .confirmationDialog("Oublier « \(draft.type.isOpenEnded ? String(draft.note.prefix(40)) : entry?.displayTitle ?? "") » ?", isPresented: $isLeaving, titleVisibility: .visible) {
            Button("Oublier", role: .destructive) {
                guard let entry else { return }
                dismiss()
                Task { await memory.deleteEntry(id: entry.id) }
            }
            Button("Annuler", role: .cancel) {}
        }
        .onAppear { if entry == nil, draft.type == .note { isWriting = true } }
        .onChange(of: draft.startDay) { _, start in if draft.endDay < start { draft.endDay = start } }
        .task(id: "\(draft.note)|\(reading)|\(draft.type.rawValue)") { await read() }
    }

    private var more: [SteelChoice] { [SteelChoice(title: String(localized: "Oublier ceci"), isDestructive: true) { isLeaving = true }] }

    // MARK: - The sentence

    @ViewBuilder
    private var sentence: some View {
        SteelWordFlow {
            switch draft.type {
            case .note, .preference:
                words(String(localized: "Retiens"))
                kind(String(localized: "une info."))
            case .constraint:
                words(String(localized: "Tiens compte"))
                kind(String(localized: "d’une contrainte,"))
                dates
                training
            case .travel:
                destination
                dates
                training
            case .injury:
                words(String(localized: "J’ai mal depuis"))
                day(.from, $draft.startDay, name: SteelBodyWords.shortDay(draft.startDay) + ",")
                GlassMenu(draft.injuryEffect.label.lowercasedFirst + ".", size: Self.size, choices: InjuryEffect.allCases.map { effect in
                    SteelChoice(title: effect.label, effect: effect.outcome, isChosen: draft.injuryEffect == effect) { draft.injuryEffect = effect }
                })
            }
        }
    }

    private func words(_ text: String) -> some View { SteelSentence(text, size: Self.size).frame(minHeight: 44) }

    /// What is told is chosen once: an entry already kept does not change kind.
    @ViewBuilder
    private func kind(_ name: String) -> some View {
        if entry != nil { words(name) } else {
            GlassMenu(name, size: Self.size, choices: [
                SteelChoice(title: String(localized: "Une info"), effect: String(localized: "Une habitude, un goût, un détail"), isChosen: draft.type == .note) { turn(to: .note) },
                SteelChoice(title: String(localized: "Une contrainte"), effect: String(localized: "Des jours où tu peux moins"), isChosen: draft.type == .constraint) { turn(to: .constraint) },
                SteelChoice(title: String(localized: "Un déplacement"), isChosen: draft.type == .travel) { turn(to: .travel) },
            ] + (openZones.map { open in [SteelChoice(title: String(localized: "J’ai mal quelque part"), symbol: "bandage", action: open)] } ?? []))
        }
    }

    /// What was already written goes with it.
    private func turn(to kind: CoachMemoryType) {
        guard kind != draft.type else { return }
        withAnimation(.smooth(duration: 0.3)) { draft = MemoryEntryDraft(reclassifying: draft, as: kind) }
    }

    @ViewBuilder
    private var dates: some View {
        day(.from, $draft.startDay, name: String(localized: "du \(SteelBodyWords.shortDay(draft.startDay))"))
        day(.to, $draft.endDay, name: String(localized: "au \(SteelBodyWords.shortDay(draft.endDay)),"))
    }

    private func day(_ word: Word, _ date: Binding<Date>, name: String) -> some View {
        let floor = word == .to ? draft.startDay : Date.distantPast
        return GlassWord(name, size: Self.size) { asking = word }
            .steelPopover(isPresented: isAsking(word), width: 340) {
                DatePicker("Le jour", selection: date, in: floor..., displayedComponents: .date).datePickerStyle(.graphical).labelsHidden().padding(12)
                    .environment(\.locale, AppLanguage.locale)
            }
    }

    private func isAsking(_ word: Word) -> Binding<Bool> { Binding(get: { asking == word }, set: { if !$0, asking == word { asking = nil } }) }

    /// « Je pars pour Lyon » holds on one line: a long name is drawn smaller, then cut, never sent under.
    @ViewBuilder
    private var destination: some View {
        let lead = kind(String(localized: "Je pars pour"))
        if typeSize.isAccessibilitySize {
            lead
            place
        } else {
            HStack(spacing: 6) {
                lead.fixedSize()
                place
            }
        }
    }

    /// The town alone: « Lyon, France » says no more in a sentence.
    private var town: String {
        let name = draft.location.prefix { $0 != "," }.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? String(localized: "où ?") : name
    }

    private var place: some View {
        GlassWord(town, size: Self.size) {
            places.query = ""
            asking = .place
        }
        // On the word alone, before its popover.
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .steelPopover(isPresented: isAsking(.place), width: 320) {
            VStack(alignment: .leading, spacing: 0) {
                TextField("Une ville", text: $draft.location, prompt: Text("Une ville").foregroundStyle(SteelColor.prompt)).font(SteelType.row).submitLabel(.done).frame(minHeight: 48).focused($isNaming)
                    .onAppear { isNaming = true }
                    .onChange(of: draft.location) { _, typed in places.query = typed }
                    .onSubmit { asking = nil }
                ForEach(places.suggestions.prefix(4)) { found in
                    Button {
                        draft.location = found.title
                        asking = nil
                    } label: { SteelItem(found.title, note: found.subtitle.isEmpty ? nil : found.subtitle) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
        }
    }

    /// What stays possible; the sports themselves are touched under the sentence.
    private var training: some View {
        let mode = draft.training.mode
        return GlassMenu(mode == .normal ? String(localized: "je peux faire :") : Self.said(mode) + ".", size: Self.size, choices: TripTraining.Mode.allCases.map { mode in
            SteelChoice(title: Self.said(mode).capitalizedStart, isChosen: draft.training.mode == mode) { draft.training.mode = mode }
        })
    }

    /// The same balls as in « Tes sports et ton matériel », all on one line.
    private var sports: some View {
        SteelSportGrid(chosen: Set(draft.training.sports.map(Self.ball)), sports: AllowedDiscipline.allCases.map(Self.ball), columns: 5, diameter: 56) { touched in
            guard let sport = AllowedDiscipline.allCases.first(where: { Self.ball($0) == touched }) else { return }
            draft.training.sports.formSymmetricDifference([sport])
        }
    }

    /// The sport's name in the profile's catalog: « run » for « RUN ».
    private static func ball(_ sport: AllowedDiscipline) -> String { sport.rawValue.lowercased() }

    private static func said(_ mode: TripTraining.Mode) -> String {
        switch mode {
        case .normal: String(localized: "je peux faire")
        case .lighter: String(localized: "j’en fais moins")
        case .pause: String(localized: "je ne m’entraîne pas")
        }
    }

    // MARK: - What is written

    @ViewBuilder
    private var told: some View {
        if draft.type == .constraint || draft.type == .injury {
            field(draft.type == .injury ? String(localized: "Où as-tu mal ?") : String(localized: "Laquelle ? Un séminaire, une garde d’enfants"), $draft.title, lines: 1...3)
        }
        field(draft.type.isOpenEnded ? String(localized: "J’ai toujours les jambes lourdes le lendemain d’une sortie longue") : String(localized: "Une précision ?"), $draft.note, lines: draft.type.isOpenEnded ? 3...16 : 1...10)
            .focused($isWriting)
            .padding(.top, draft.type == .constraint || draft.type == .injury ? 14 : 0)
    }

    private func field(_ asked: String, _ text: Binding<String>, lines: ClosedRange<Int>) -> some View {
        TextField(asked, text: text, prompt: Text(asked).foregroundStyle(SteelColor.prompt), axis: .vertical).font(SteelType.font(20)).lineSpacing(3).lineLimit(lines)
    }

    private var consequence: String? {
        guard draft.hasTraining else { return nil }
        return draft.training.outcome
    }

    // MARK: - A note that is more than a note

    /// Read on the iPhone alone, and only once the athlete said yes: the shipped consent, word for word.
    @ViewBuilder
    private var suggestion: some View {
        if entry == nil, draft.type == .note {
            if let kind = NoteKindSuggestionPolicy.accepted(reader.kind, from: .note), kind != .injury || openZones != nil {
                SteelWordFlow {
                    SteelSentence(NoteKindSuggestionPolicy.headline(kind) + ",", size: 19).frame(minHeight: 44)
                    GlassWord(String(localized: "la noter ainsi ?"), size: 19) { if kind == .injury { openZones?() } else { turn(to: kind) } }
                }
            } else if NoteKindSuggestionPolicy.shouldAsk(text: draft.note, type: .note, isNew: true, preference: preference, isAvailable: Self.suggester.isAvailable) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Ranger tes notes avec Apple Intelligence ?").font(SteelType.font(16, weight: .medium))
                    Text(OnDeviceSuggestionsCopy.detail).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        SteelSoftButton(String(localized: "Activer")) { reading = OnDeviceSuggestionsPreference.on.rawValue }
                        SteelSoftButton(String(localized: "Non merci")) { reading = OnDeviceSuggestionsPreference.off.rawValue }
                    }
                }
            }
        }
    }

    private var preference: OnDeviceSuggestionsPreference { OnDeviceSuggestionsPreference(rawValue: reading) ?? .undecided }

    private func read() async {
        guard NoteKindSuggestionPolicy.shouldRead(text: draft.note, type: draft.type, isNew: entry == nil, preference: preference), Self.suggester.isAvailable else { return reader.clear() }
        try? await Task.sleep(for: NoteKindSuggestionPolicy.pause)
        if !Task.isCancelled { reader.read(draft.note, with: Self.suggester) }
    }

    // MARK: - Keeping

    private func keep() {
        guard draft.isComplete, !isSending else { return }
        (isSending, failure) = (true, nil)
        isWriting = false
        Task {
            let isKept = if let entry { await memory.updateEntry(id: entry.id, draft.input()) } else { await memory.createEntry(draft.input()) }
            isSending = false
            if isKept { dismiss() } else { failure = memory.errorMessage }
        }
    }
}

/// The coach writes when it is asked to: about what, which days, the morning or midday.
struct SteelReminderPage: View {
    let store: CoachCheckInsStore
    @State private var draft = CoachCheckInDraft()
    @State private var isWritingOwn = false
    @State private var isPickingDays = false
    @State private var isSending = false
    @State private var refusal: String?
    @State private var isAskingPro = false
    @FocusState private var isWriting: Bool
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.dismiss) private var dismiss

    private var needsPro: Bool { store.needsPro || pro?.pro?.isPro == false }

    var body: some View {
        SteelLeaf(small: String(localized: "Un message de ton coach")) {
            if needsPro {
                SteelWordFlow {
                    SteelSentence(String(localized: "Que je t’écrive, c’est avec"), size: 28)
                    GlassWord("SharpIt Pro.", size: 28) { isAskingPro = true }
                }
                .padding(.top, SharpitSpacing.md)
            } else {
                sentence.padding(.top, SharpitSpacing.md)
                if isWritingOwn {
                    TextField("Ta question", text: $draft.instruction, prompt: Text("Comment va mon dos ?").foregroundStyle(SteelColor.prompt), axis: .vertical)
                        .font(SteelType.font(22, weight: .semibold)).lineLimit(1...6).focused($isWriting).padding(.top, SharpitSpacing.lg)
                        .onChange(of: draft.instruction) { _, text in if text.count > 280 { draft.instruction = String(text.prefix(280)) } }
                }
                if let refusal { Text(refusal).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.lg) }
                received.padding(.top, 44)
            }
        } action: {
            Button("Garder", action: keep).buttonStyle(.steelTempered).disabled(isSending || needsPro || !draft.canSave)
        }
        .sheet(isPresented: $isAskingPro) { if let pro { SteelProPage(store: pro) } }
    }

    private var sentence: some View {
        SteelWordFlow {
            SteelSentence(String(localized: "Écris-moi sur"), size: 28).frame(minHeight: 44)
            GlassMenu(subject, size: 28, choices: Self.subjects.map { subject in
                SteelChoice(title: subject.name.capitalizedStart, effect: subject.asked, isChosen: draft.instruction == subject.asked) {
                    (draft.instruction, isWritingOwn) = (subject.asked, false)
                }
            } + [SteelChoice(title: String(localized: "Autre chose"), isChosen: isWritingOwn) {
                (draft.instruction, isWritingOwn, isWriting) = ("", true, true)
            }])
            GlassWord(days, size: 28) { isPickingDays = true }.steelPopover(isPresented: $isPickingDays, width: 300) { week }
            GlassMenu(CoachCheckInReadout.moment(draft.moment) + ".", size: 28, choices: V1CoachCheckIn.Moment.allCases.map { moment in
                SteelChoice(title: CoachCheckInReadout.moment(moment).capitalizedStart, isChosen: draft.moment == moment) { draft.moment = moment }
            })
        }
    }

    /// The shipped starting ideas, each under a name short enough for the sentence.
    private static var subjects: [(name: String, asked: String)] {
        zip([String(localized: "ma récupération"), String(localized: "mon sommeil"), String(localized: "ma course")], CoachCheckInReadout.ideas.map(\.text)).map { ($0, $1) }
    }

    private var subject: String {
        Self.subjects.first { $0.asked == draft.instruction }?.name ?? (isWritingOwn ? String(localized: "autre chose") : String(localized: "quoi ?"))
    }

    private var days: String { draft.once ? String(localized: "une fois") : CoachCheckInReadout.days(draft.weekdays.sorted()).lowercasedFirst }

    private var week: some View {
        VStack(spacing: 0) {
            ForEach(1...7, id: \.self) { day in
                Toggle(isOn: Binding(get: { draft.weekdays.contains(day) }, set: { isOn in if isOn { draft.weekdays.insert(day) } else { draft.weekdays.remove(day) } })) {
                    Text(CoachCheckInReadout.dayName(day).capitalizedStart).font(SteelType.row).tracking(-0.4)
                }
                .toggleStyle(.steel).frame(minHeight: 46)
            }
            Toggle(isOn: $draft.once) { Text("Une seule fois").font(SteelType.row).tracking(-0.4) }.toggleStyle(.steel).frame(minHeight: 46).padding(.top, SharpitSpacing.sm)
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
    }

    /// What the iPhone will show: the server's own title, and what was asked.
    @ViewBuilder
    private var received: some View {
        if draft.canSave {
            SteelHead(title: String(localized: "Tu recevras"))
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: SteelKnot.symbol).resizable().scaledToFit().frame(width: 34, height: 34).padding(5).steelTile(in: .rect(cornerRadius: SharpitRadius.tile)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ton point de suivi").font(SteelType.font(16, weight: .medium))
                    Text(draft.instruction).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .steelTile(in: .rect(cornerRadius: SharpitRadius.large, style: .continuous))
            .padding(.top, SharpitSpacing.xs)
            .accessibilityElement(children: .combine)
        }
    }

    private func keep() {
        guard draft.canSave, !isSending else { return }
        (isSending, refusal) = (true, nil)
        isWriting = false
        Task {
            refusal = await store.create(draft)
            isSending = false
            if refusal == nil { dismiss() }
        }
    }
}
