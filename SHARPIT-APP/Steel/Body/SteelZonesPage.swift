import SwiftUI

/// The sore places on the body, the one that asks first, and those behind.
struct SteelZonesPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    @State private var inner: SteelBodyLeaf?

    var body: some View {
        let sore = store.sore
        SteelLeaf(small: String(localized: "Zones sensibles")) {
            sentence(sore).padding(.top, SharpitSpacing.xs)
            SteelBodyFigure(marks: sore.flatMap { SteelBodySpot.marks(part: $0.bodyPart, side: $0.side, level: SteelBodyMark.level(ofPain: $0.severity)) })
                .frame(height: 380).padding(.top, SharpitSpacing.xs)
            ForEach(sore) { row($0, value: $0.severity.map { "\($0)" } ?? "", note: $0.strategyLabel) }.padding(.top, SharpitSpacing.xxs)
            SteelSoftButton(String(localized: "J’ai mal quelque part"), symbol: "plus") { inner = .hurt }
                .padding(.top, SharpitSpacing.md)
            healed.padding(.top, SharpitSpacing.xl)
            Text("Indicateur Sharpit pour adapter tes séances, pas un avis médical.").font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
        }
        .steelPush(item: $inner.only { $0 != .hurt }) { leaf in
            SteelBodyLeafPage(store: store, leaf: leaf, open: open)
        }
        .steelSheet(item: $inner.only { $0 == .hurt }) { leaf in
            SteelBodyLeafPage(store: store, leaf: leaf, open: open)
        }
        .task { await store.zones.load() }
    }

    @ViewBuilder
    private func sentence(_ sore: [V1SensitiveZone]) -> some View {
        if let asking = sore.first(where: { $0.resolutionSuggested || $0.followUpQuestion != nil }) ?? sore.first {
            SteelWordFlow {
                SteelSentence(asking.title + ",", size: 26)
                if let severity = asking.severity {
                    SteelPainWord(severity: severity, size: 26) { level in Task { await store.zones.checkin(asking, ZoneCheckinDraft(severity: level)) } }
                } else {
                    GlassWord(String(localized: "ça va comment ?")) { inner = .zone(asking.id) }
                }
            }
        } else if case .failed(let message) = store.zones.phase {
            SteelWordFlow {
                SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                GlassWord(String(localized: "réessayer ?")) { Task { await store.zones.load() } }
            }
            Text(message).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
        } else {
            SteelSentence(store.zones.zones == nil ? String(localized: "Je lis tes zones") : String(localized: "Rien ne te fait mal."), size: 26)
        }
    }

    @ViewBuilder
    private var healed: some View {
        let healed = store.zones.zones?.resolved ?? []
        if !healed.isEmpty {
            SteelHead(title: String(localized: "Guéries")).padding(.bottom, 4)
            ForEach(healed) { row($0, value: $0.resolvedAt.map(SteelBodyWords.shortDay) ?? "", note: nil) }
        }
    }

    private func row(_ zone: V1SensitiveZone, value: String, note: String?) -> some View {
        Button { inner = .zone(zone.id) } label: { SteelItem(zone.title, value, note: note, opens: true) }
            .buttonStyle(.plain)
    }
}

/// « 4 sur 10. », set on the rule; what was chosen is said once the rule closes.
struct SteelPainWord: View {
    let severity: Int
    var size: CGFloat = 26
    var end = "."
    let chosen: (Int) -> Void
    @State private var isOpen = false
    @State private var level = 0

    var body: some View {
        GlassWord(String(localized: "\(isOpen ? level : severity) sur 10") + end, size: size) {
            level = severity
            isOpen = true
        }
        .steelRule(String(localized: "Ta douleur, de 0 à 10"), value: $level, in: 0...10, isPresented: $isOpen)
        .onChange(of: isOpen) { _, isOpen in if !isOpen, level != severity { chosen(level) } }
    }
}

/// One sore place: how it goes, what the plan does with it, and what was said of it.
struct SteelZonePage: View {
    let store: SteelBodyStore
    let id: String
    let open: SteelOpener

    @State private var isEditing = false
    @State private var isChecking = false
    @State private var isDeleting = false
    /// The programme opened over the zone, by its id.
    @State private var shown: String?
    @Environment(\.dismiss) private var dismiss

    private var zone: V1SensitiveZone? { store.zones.zone(id) }

    var body: some View {
        SteelLeaf(small: small) {
            if let zone {
                sentence(zone).steelHead(choices(zone)).padding(.top, SharpitSpacing.xs)
                if !zone.bodyPartRecognized {
                    Text("Zone non reconnue : le plan ne peut pas vérifier qu'il l'épargne. Choisis-la sur le corps pour qu'il le fasse.")
                        .font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm)
                }
                curve(zone)
                if !zone.isResolved { healing(zone) }
                programme(zone)
                plan(zone).padding(.top, SharpitSpacing.xl)
                notes(zone)
            } else {
                SteelSentence(String(localized: "Cette zone n’est plus suivie."), size: 26).padding(.top, SharpitSpacing.xs)
            }
        } action: {
            if zone?.isResolved == false {
                Button("Faire le point") { isChecking = true }.buttonStyle(.steelCold)
            } else {
                Spacer(minLength: 0)
            }
        }
        .steelPush(item: $shown) { SteelProgrammePage(store: store, zoneId: id, programmeId: $0, open: open) }
        .steelSheet(isPresented: $isChecking) {
            if let zone { SteelCheckPage(zones: store.zones, zone: zone) }
        }
        .steelSheet(isPresented: $isEditing) { if let zone { SteelHurtPage(store: store, zone: zone) } }
        .confirmationDialog("Supprimer cette zone ?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                guard let zone else { return }
                Task { await store.zones.delete(zone) }
                dismiss()
            }
        } message: {
            Text("Ses points et ce que ton plan en a tiré partent avec elle.")
        }
        .task { if store.zones.zones == nil { await store.zones.load() } }
    }

    private var small: String {
        guard let zone else { return String(localized: "Zone sensible") }
        return String(localized: "\(zone.title), depuis le \(SteelSeasonWords.day(zone.startDate))")
    }

    private func sentence(_ zone: V1SensitiveZone) -> some View {
        SteelWordFlow {
            if let resolved = zone.resolvedAt, zone.isResolved {
                SteelSentence(String(localized: "Guérie le \(SteelSeasonWords.day(resolved))."), size: 26)
            } else if let severity = zone.severity {
                SteelSentence(zone.readings.last.map { Calendar.current.isDateInToday($0.date) } == true ? String(localized: "Aujourd’hui,") : String(localized: "Au dernier point,"), size: 26)
                SteelPainWord(severity: severity) { level in Task { await store.zones.checkin(zone, ZoneCheckinDraft(severity: level)) } }
            } else {
                SteelSentence(zone.statusLabel + ".", size: 26)
            }
        }
    }

    private func choices(_ zone: V1SensitiveZone) -> [SteelChoice] {
        [SteelChoice(title: String(localized: "Modifier"), symbol: "pencil") { isEditing = true }]
            + ZoneStatusAction.available(for: zone.status).map { action in SteelChoice(title: action.label) { Task { await store.zones.setStatus(zone, to: action.rawValue) } } }
            + (zone.isResolved ? [SteelChoice(title: String(localized: "Ça revient"), symbol: "arrow.uturn.backward") { Task { await store.zones.setStatus(zone, to: ZoneStatusAction.resume.rawValue) } }] : [])
            + [SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { isDeleting = true }]
    }

    @ViewBuilder
    private func curve(_ zone: V1SensitiveZone) -> some View {
        let readings = zone.readings
        if readings.count > 1, let first = readings.first, let last = readings.last {
            SteelCurve(values: readings.compactMap(\.severity).map(Double.init), ink: .copper, aim: Double(SensitiveZoneOptions.painThreshold)).frame(height: 140).padding(.top, SharpitSpacing.lg)
            SteelEnds(from: SteelBodyWords.shortDay(first.date), to: SteelBodyWords.shortDay(last.date)).padding(.top, SharpitSpacing.xxs)
        }
    }

    /// Asked once the readings say it, never decided for the athlete.
    @ViewBuilder
    private func healing(_ zone: V1SensitiveZone) -> some View {
        if zone.resolutionSuggested {
            SteelAsk(lead: String(localized: "Ça ne fait plus mal,"), word: String(localized: "c’est guéri ?"), choices: [
                SteelChoice(title: String(localized: "Oui, c’est guéri"), symbol: "checkmark") { Task { await store.zones.setStatus(zone, to: ZoneStatusAction.resolve.rawValue) } },
                SteelChoice(title: String(localized: "Garde un œil dessus"), symbol: "eye") { Task { await store.zones.setStatus(zone, to: ZoneStatusAction.monitor.rawValue) } },
            ])
            .padding(.top, SharpitSpacing.xl)
        }
    }

    /// The programme followed, or what it may be: the athlete recognises it, the app never names it for them.
    @ViewBuilder
    private func programme(_ zone: V1SensitiveZone) -> some View {
        if let followed = zone.programme {
            SteelHead(title: String(localized: "Ton programme")).padding(.top, SharpitSpacing.xl).padding(.bottom, 4)
            row(followed, note: followed.mustSee.map(SteelProgrammeWords.mustSee) ?? followed.phase.map { "\($0.title), \(SteelProgrammeWords.rhythm($0))" })
        } else if !zone.proposals.isEmpty {
            SteelHead(title: String(localized: "Ça ressemble à quoi ?")).padding(.top, SharpitSpacing.xl).padding(.bottom, 4)
            ForEach(zone.proposals) { row($0, note: nil) }
        }
    }

    private func row(_ programme: V1Programme, note: String?) -> some View {
        Button { shown = programme.id } label: {
            SteelItem(name: programme.name, note: note) { SteelPoint() }
        }
        .buttonStyle(.plain)
    }

    private func plan(_ zone: V1SensitiveZone) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SteelHead(title: String(localized: "Ce que ton plan en fait"))
            Text(zone.strategyLabel).font(SteelType.font(16, weight: .medium)).tracking(-0.4)
            Text([zone.strategyDetail, ZoneAlarmReadout.sentence(zone.alarm)].compactMap(\.self).joined(separator: " ")).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
            if let ahead = SensitiveZoneReadout.upcoming(zone.upcomingSessionsLoading) { Text(ahead).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
        }
    }

    @ViewBuilder
    private func notes(_ zone: V1SensitiveZone) -> some View {
        if !zone.timeline.isEmpty {
            SteelHead(title: String(localized: "Tes points")).padding(.top, SharpitSpacing.xl).padding(.bottom, 4)
            ForEach(zone.timeline.prefix(12)) { entry in
                SteelItem(ZoneAlarmReadout.when(entry).replacingOccurrences(of: " · ", with: ", "), entry.kind == .reading ? entry.severity.map { "\($0)" } ?? "" : entry.label, note: entry.comment)
            }
        }
    }
}

/// A point on a sore place: how much, when, and what it stopped.
struct SteelCheckPage: View {
    let zones: SensitiveZonesStore
    let zone: V1SensitiveZone
    /// The sessions it may have followed.
    let sessions: [V1ZoneSession]
    let keep: (ZoneCheckinDraft) async -> Bool

    @State private var draft: ZoneCheckinDraft
    @State private var isSaving = false
    @State private var isKept = false
    @State private var isWriting = false
    @Environment(\.dismiss) private var dismiss

    init(zones: SensitiveZonesStore, zone: V1SensitiveZone) {
        self.init(zones: zones, zone: zone, sessions: zones.recentSessions, start: ZoneCheckinDraft(severity: zone.severity ?? 0)) { await zones.checkin(zone, $0) }
    }

    /// Asked after a session: the moment and the session are already said.
    init(zones: SensitiveZonesStore, zone: V1SensitiveZone, after session: V1ZoneSession?, keep: @escaping (ZoneCheckinDraft) async -> Bool) {
        self.init(
            zones: zones, zone: zone, sessions: session.map { [$0] } ?? [],
            start: ZoneCheckinDraft(severity: zone.severity ?? 0, moment: .after, session: session), keep: keep
        )
    }

    private init(zones: SensitiveZonesStore, zone: V1SensitiveZone, sessions: [V1ZoneSession], start: ZoneCheckinDraft, keep: @escaping (ZoneCheckinDraft) async -> Bool) {
        (self.zones, self.zone, self.sessions, self.keep) = (zones, zone, sessions, keep)
        _draft = State(initialValue: start)
    }

    var body: some View {
        SteelLeaf(small: zone.title) {
            SteelBodyFigure(marks: SteelBodySpot.marks(part: zone.bodyPart, side: zone.side, level: SteelBodyMark.level(ofPain: draft.severity))).frame(height: 340)
            // A sentence a line: its glass word never waits for it on the next one.
            SteelWordFlow {
                SteelSentence(String(localized: "Ça fait"), size: 26)
                SteelPainWord(severity: draft.severity ?? 0, end: ",") { draft.severity = $0 }
                GlassMenu((draft.moment?.label.lowercasedFirst ?? String(localized: "quand ?")) + (draft.moment == nil ? "" : "."), choices: PainMoment.allCases.map { moment in
                    SteelChoice(title: moment.label, isChosen: moment == draft.moment) { withAnimation(.snappy) { draft.pick(moment, recent: sessions) } }
                })
            }
            .padding(.top, SharpitSpacing.sm)
            if draft.moment?.followsASession == true, let session = draft.session {
                SteelWordFlow {
                    SteelSentence(String(localized: "La séance :"), size: 26)
                    GlassMenu(session.title + ".", choices: sessions.map { recent in
                        SteelChoice(title: recent.title, effect: SteelSeasonWords.day(recent.date), isChosen: recent.id == session.id) { draft.session = recent }
                    })
                }
                .padding(.top, SharpitSpacing.xs)
            }
            SteelWordFlow {
                SteelSentence(String(localized: "J’ai"), size: 26)
                GlassMenu(impact, choices: Self.impacts.map { choice in
                    SteelChoice(title: choice.said.capitalizedFirst, isChosen: choice.value.rawValue == draft.functionalImpact) { withAnimation(.snappy) { draft.functionalImpact = choice.value.rawValue } }
                })
            }
            .padding(.top, SharpitSpacing.xs)
            GlassWord(draft.comment.isEmpty ? String(localized: "Ajouter un mot") : draft.comment, size: 17) { isWriting = true }
                .steelPopover(isPresented: $isWriting) { SteelTextPanel(prompt: String(localized: "Ce que tu as senti"), text: $draft.comment, isLong: true) }
                .padding(.top, SharpitSpacing.lg)
            if let error = zones.saveError { Text(error).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            Button("Noter") { save() }.buttonStyle(.steelTempered).disabled(isSaving)
        }
        .sharpitDoneSeal(isKept)
    }

    private static let impacts: [(value: ZoneCheckinImpact, said: String)] = [
        (.unchanged, String(localized: "continué pareil")), (.adapted, String(localized: "adapté ma séance")), (.stopped, String(localized: "dû arrêter")),
    ]

    private var impact: String { Self.impacts.first { $0.value.rawValue == draft.functionalImpact }.map { $0.said + "." } ?? String(localized: "fait quoi ?") }

    private func save() {
        isSaving = true
        Task {
            if await keep(draft) {
                isKept = true
                try? await Task.sleep(for: SharpitWinTiming.seal)
                dismiss()
            }
            isSaving = false
        }
    }
}

/// Where it hurts, touched on the body, then said in one sentence. The same page corrects a place already
/// followed.
struct SteelHurtPage: View {
    let store: SteelBodyStore
    let zone: V1SensitiveZone?

    @State private var draft: SensitiveZoneDraft
    @State private var isSaving = false
    @State private var isWriting = false
    /// What was typed last, once read: what it may be spelt, and why it is not understood.
    @State private var suggestion: String?
    @State private var unread: String?
    @Environment(\.dismiss) private var dismiss

    init(store: SteelBodyStore, zone: V1SensitiveZone?) {
        (self.store, self.zone) = (store, zone)
        _draft = State(initialValue: zone.map { SensitiveZoneDraft(zone: $0, offered: store.zones.zones?.bodyParts ?? []) } ?? .newReport())
    }

    private var parts: [String] { store.zones.zones?.bodyParts ?? [] }

    var body: some View {
        SteelLeaf(small: String(localized: "Touche là où ça fait mal")) {
            said.padding(.top, SharpitSpacing.xs)
            SteelBodyFigure(marks: SteelBodySpot.marks(part: draft.region, side: draft.side, level: SteelBodyMark.level(ofPain: draft.severity ?? 4)), touched: { spot in
                withAnimation(.snappy) { (draft.bodyPart, draft.side) = (spot.part, spot.side) }
                if draft.severity == nil { draft.severity = 4 }
            }, offered: parts)
            .frame(height: 380)
            SteelWordFlow {
                SteelSentence(lead, size: 26)
                GlassMenu(draft.region.map { SteelBodyWords.place($0, side: draft.side) + "," } ?? String(localized: "où ?"), choices: places)
                if draft.region != nil { SteelPainWord(severity: draft.severity ?? 0) { draft.severity = $0 } }
            }
            .padding(.top, SharpitSpacing.sm)
            if draft.region != nil {
                SteelWordFlow {
                    SteelSentence(String(localized: "Ça"), size: 26)
                    GlassMenu(impact, choices: Self.impacts.map { choice in
                        SteelChoice(title: choice.said.capitalizedFirst, isChosen: choice.value == draft.functionalImpact) { withAnimation(.snappy) { draft.functionalImpact = choice.value } }
                    })
                }
                .padding(.top, SharpitSpacing.xs)
                SteelWordFlow {
                    SteelSentence(String(localized: "C’est"), size: 26)
                    GlassMenu(kind + ".", choices: SensitiveZoneOptions.categories.map { category in
                        SteelChoice(title: category.label, effect: SensitiveZoneOptions.categoryDetail(category.value), isChosen: category.value == draft.category) { withAnimation(.snappy) { draft.category = category.value } }
                    })
                }
                .padding(.top, SharpitSpacing.xs)
                SteelWordFlow {
                    SteelSentence(String(localized: "Mes séances"), size: 26)
                    GlassMenu(draft.affectsTraining ? String(localized: "en tiennent compte.") : String(localized: "n’en tiennent pas compte."), choices: [true, false].map { counts in
                        SteelChoice(title: counts ? String(localized: "En tenir compte") : String(localized: "Ne pas en tenir compte"), isChosen: counts == draft.affectsTraining) {
                            withAnimation(.snappy) { draft.affectsTraining = counts }
                        }
                    })
                }
                .padding(.top, SharpitSpacing.xs)
                GlassWord(draft.description.isEmpty ? String(localized: "Ajouter un mot") : draft.description, size: 17) { isWriting = true }
                    .steelPopover(isPresented: $isWriting) { SteelTextPanel(prompt: String(localized: "Ce que tu sens"), text: $draft.description, isLong: true) }
                    .padding(.top, SharpitSpacing.lg)
            }
            if let error = store.zones.saveError { Text(error).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            Button(zone == nil ? "Noter" : "Garder") { save() }.buttonStyle(.steelTempered).disabled(isSaving || !draft.isComplete)
        }
        .task { if store.zones.zones == nil { await store.zones.load() } }
    }

    /// The pain in the athlete's own words: it fills the rest, and names the zone.
    private var said: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Ou écris-le", text: $draft.title, prompt: Text("Ou écris-le : genou droit douloureux").foregroundStyle(SteelColor.prompt))
                .font(SteelType.row).submitLabel(.done).autocorrectionDisabled().frame(minHeight: 48)
                .overlay(alignment: .bottom) { CliniqueDivider() }
            if let suggestion {
                GlassWord(String(localized: "Plutôt « \(suggestion) » ?"), size: 17) { draft.title = suggestion }
                    .transition(.opacity)
            }
            // A place the body here does not show is kept under the athlete's own name.
            if draft.region == nil, !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                GlassWord(String(localized: "Garder « \(draft.title) »"), size: 17) {
                    withAnimation(.snappy) { (draft.customBodyPart, draft.side) = (draft.title, "NA") }
                    if draft.severity == nil { draft.severity = 4 }
                }
            }
            if let unread { Text(unread).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }
        }
        .task(id: draft.title) { await read(draft.title) }
    }

    private func read(_ typed: String) async {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        withAnimation(.snappy) { (suggestion, unread) = (nil, nil) }
        guard text != (zone?.title ?? ""), !text.isEmpty else { return }
        // Read once the fingers rest, not at every letter.
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { return }
        let spelt = await SteelSpelling.corrected(text)
        let reading = await store.zones.readPain(spelt ?? text)
        guard !Task.isCancelled else { return }
        withAnimation(.snappy) {
            suggestion = reading?.corrected ?? (reading?.status == "unknown" ? nil : spelt)
            guard let reading else { return }
            switch reading.status {
            case "unknown": unread = String(localized: "Je ne reconnais ni douleur ni partie du corps.")
            case "vague": unread = draft.region == nil ? String(localized: "Où ça ? Touche le corps.") : nil
            default: break
            }
            if let part = reading.bodyPart, parts.contains(part) {
                draft.bodyPart = part
                draft.side = SensitiveZoneBody.isPaired(part) ? reading.side ?? (draft.side == "NA" ? "BILATERAL" : draft.side) : "NA"
                if draft.severity == nil { draft.severity = 4 }
            }
            if let category = reading.category { draft.category = category }
        }
    }

    /// Posture and mobility do not hurt: they are worked on.
    private var lead: String {
        SensitiveZoneOptions.isCorrective(draft.category ?? "") ? String(localized: "Je suis gêné") : String(localized: "J’ai mal")
    }

    private var places: [SteelChoice] {
        parts.map { part in
            let sides = SensitiveZoneBody.isPaired(part) ? ["LEFT", "RIGHT", "BILATERAL"] : ["NA"]
            func pick(_ side: String) { withAnimation(.snappy) { (draft.bodyPart, draft.side) = (part, side) }; if draft.severity == nil { draft.severity = 4 } }
            guard sides.count > 1 else { return SteelChoice(title: part, isChosen: draft.bodyPart == part) { pick("NA") } }
            return SteelChoice(title: part, isChosen: draft.bodyPart == part, children: sides.map { side in
                SteelChoice(title: SensitiveZoneOptions.label(side, in: SensitiveZoneOptions.sides), isChosen: draft.bodyPart == part && draft.side == side) { pick(side) }
            })
        }
    }

    private static let impacts: [(value: String, said: String)] = [
        ("NONE", String(localized: "ne me gêne pas")), ("MILD", String(localized: "me gêne un peu")), ("MODERATE", String(localized: "me gêne")),
        ("LIMITING", String(localized: "limite mes séances")), ("STOPPED", String(localized: "m’empêche de m’entraîner")),
    ]

    private var impact: String { Self.impacts.first { $0.value == draft.functionalImpact }.map { $0.said + "." } ?? String(localized: "te gêne comment ?") }
    private var kind: String {
        switch draft.category {
        case "INJURY": String(localized: "une blessure")
        case "MOBILITY": String(localized: "une raideur")
        case "POSTURE": String(localized: "une posture")
        case "OTHER": String(localized: "autre chose")
        default: String(localized: "une douleur")
        }
    }

    private func save() {
        isSaving = true
        Task {
            let isKept = if let zone { await store.zones.update(zone, with: draft) } else { await store.zones.declare(draft) }
            if isKept { dismiss() }
            isSaving = false
        }
    }
}
