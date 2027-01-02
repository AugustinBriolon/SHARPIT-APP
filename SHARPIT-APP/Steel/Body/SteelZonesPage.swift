import SwiftUI

/// What is said of a sore place.
enum SteelZoneWords {
    /// Under its name on the body.
    static func state(_ zone: V1SensitiveZone) -> String {
        if zone.isTrait { return zone.category == "MOBILITY" ? String(localized: "mobilité") : String(localized: "posture") }
        guard let severity = zone.severity, severity > 0 else { return String(localized: "calme") }
        return String(localized: "\(severity) sur 10")
    }

    /// « calme depuis le 20 décembre », « 3 sur 10 le 2 janvier ».
    static func lately(_ zone: V1SensitiveZone, _ past: SteelZonePast) -> String {
        guard let last = past.last else { return state(zone) }
        if last.severity > 0 { return String(localized: "\(last.severity) sur 10 le \(SteelSeasonWords.day(last.date))") }
        return past.lastFelt.map { String(localized: "calme depuis le \(SteelSeasonWords.day($0.date))") } ?? String(localized: "calme")
    }

    /// The two lines of a place's own page.
    static func said(_ zone: V1SensitiveZone, _ past: SteelZonePast) -> (title: String, note: String?) {
        if zone.isResolved { return (zone.resolvedAt.map { String(localized: "Guérie le \(SteelSeasonWords.day($0)).") } ?? String(localized: "Guérie."), nil) }
        let ceiling = past.ceiling.map { $0.most == 0 ? String(localized: "À zéro depuis le \(SteelSeasonWords.day($0.since)).") : String(localized: "Jamais au-dessus de \($0.most) sur 10 depuis le \(SteelSeasonWords.day($0.since)).") }
        guard let severity = zone.severity else { return (zone.statusLabel, nil) }
        return severity == 0 ? (String(localized: "Ça ne fait pas mal."), ceiling) : (String(localized: "\(severity) sur 10"), past.last.map { String(localized: "au dernier point, le \(SteelSeasonWords.day($0.date))") })
    }

    /// The first sentence of a programme's verdict: what it is worth knowing before anything else.
    static func first(_ verdict: String) -> String {
        verdict.range(of: ". ").map { String(verdict[..<$0.lowerBound]) + "." } ?? verdict
    }
}

/// What Santé says of the open places: each pain, felt or quiet, and how many postures.
struct SteelFollowed {
    let pains: [V1SensitiveZone]
    let traits: String?

    init(_ open: [V1SensitiveZone]) {
        pains = open.filter { !$0.isTrait }
        let traits = open.filter(\.isTrait)
        self.traits = switch traits.count {
        case 0: nil
        case 1: traits[0].title
        default: traits.allSatisfy { $0.category == "POSTURE" } ? String(localized: "\(traits.count) postures") : String(localized: "\(traits.count) postures et raideurs")
        }
    }
}

/// The sore places pinned on the body: the pains kept an eye on, the postures, which are none, and those healed (mock-up
/// chosen by the athlete, 2027-01-02, `docs/adr/0130`).
struct SteelZonesPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// Where it hurts, touched on the body, or still to say.
    private struct Hurt: Identifiable {
        let spot: SteelBodySpot?
        var id: String { "\(spot?.part ?? "")\(spot?.side ?? "")" }
    }

    @State private var inner: SteelBodyLeaf?
    @State private var hurt: Hurt?
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man

    var body: some View {
        let open = store.sore, pains = open.filter { !$0.isTrait }, traits = open.filter(\.isTrait), healed = store.zones.zones?.resolved ?? []
        let felt = pains.first { ($0.severity ?? 0) > 0 }
        SteelLeaf(small: String(localized: "Zones sensibles"), width: .wide, sky: felt.map { SteelZoneLight($0).sky } ?? .hike) {
            SteelSides(lift: SharpitSpacing.xl) {
                SteelPinnedBody(zones: open, offered: store.zones.zones?.bodyParts ?? [], shape: SteelHumanShape(store.sex, chosen: shape)) { inner = .zone($0.id) } touched: { spot in
                    // A place already followed opens; another one is declared.
                    if let spot, let known = open.first(where: { $0.bodyPart == spot.part && ($0.side == spot.side || ["BILATERAL", "NA"].contains($0.side)) }) { inner = .zone(known.id) } else { hurt = Hurt(spot: spot) }
                }
                .frame(height: 440)
                sentence(felt)
            } trailing: {
                if !pains.isEmpty { watched(pains) }
                if !traits.isEmpty { postures(traits) }
                if !healed.isEmpty {
                    SteelPart(title: String(localized: "Guéries")) {
                        ForEach(healed) { zone in row(zone, note: zone.resolvedAt.map { String(localized: "guérie le \(SteelSeasonWords.day($0))") }) }
                    }
                }
                Text("Indicateur Sharpit pour adapter tes séances, pas un avis médical.").font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
            }
        }
        .steelPush(item: $inner) { SteelBodyLeafPage(store: store, leaf: $0, open: self.open) }
        .steelSheet(item: $hurt) { SteelHurtPage(store: store, zone: nil, spot: $0.spot) }
        .task { await store.zones.load() }
    }

    private func sentence(_ felt: V1SensitiveZone?) -> some View {
        VStack(spacing: SharpitSpacing.xxs) {
            if store.zones.zones == nil, case .failed(let message) = store.zones.phase {
                Text("Je n’arrive pas à les lire").font(SteelType.font(26, weight: .semibold, relativeTo: .title)).tracking(-0.5)
                Text(message).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate)
                GlassWord(String(localized: "réessayer ?"), size: 16) { Task { await store.zones.load() } }
            } else if store.zones.zones == nil {
                Text("Je lis tes zones").font(SteelType.font(26, weight: .semibold, relativeTo: .title)).tracking(-0.5)
            } else {
                Text(felt.map { "\($0.title), \(SteelZoneWords.state($0))" } ?? String(localized: "Rien ne te fait mal.")).font(SteelType.font(26, weight: .semibold, relativeTo: .title)).tracking(-0.5)
                Text(felt?.followUpQuestion ?? String(localized: "Si ça change, touche l’endroit sur ton corps.")).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate)
            }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.sm)
    }

    private func watched(_ pains: [V1SensitiveZone]) -> some View {
        SteelPart(title: String(localized: "Sous surveillance")) {
            ForEach(pains) { zone in
                let past = SteelZonePast(zone)
                Button { inner = .zone(zone.id) } label: {
                    VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(zone.title).font(SteelType.font(16, weight: .medium))
                                Text(zone.resolutionSuggested ? String(localized: "c’est guéri ?") : SteelZoneWords.lately(zone, past)).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                            }
                            Spacer(minLength: SharpitSpacing.xs)
                            SteelPoint()
                        }
                        SteelZoneString(past: past)
                    }
                    .multilineTextAlignment(.leading).padding(.vertical, SharpitSpacing.sm).contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
            }
        }
    }

    private func postures(_ traits: [V1SensitiveZone]) -> some View {
        let isPosture = traits.allSatisfy { $0.category == "POSTURE" }
        return SteelPart(title: isPosture ? String(localized: "Ta posture") : String(localized: "Posture et mobilité"), trailing: isPosture ? String(localized: "rien à réparer") : nil) {
            ForEach(traits) { zone in
                Button { inner = .zone(zone.id) } label: {
                    HStack(spacing: 14) {
                        SteelZoneCoin(zone: zone, shape: SteelHumanShape(store.sex, chosen: shape))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(zone.title).font(SteelType.font(16, weight: .medium))
                            if let note = help(zone) { Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
                        }
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        SteelPoint()
                    }
                    .padding(.vertical, SharpitSpacing.xs).contentShape(.rect)
                    .overlay(alignment: .bottom) { CliniqueDivider() }
                }
                .buttonStyle(.sharpitPressable)
            }
        }
    }

    /// The programme followed, or that there is one.
    private func help(_ zone: V1SensitiveZone) -> String? {
        zone.programme.map { programme in programme.phase.map { String(localized: "programme en cours, \($0.title.lowercasedFirst)") } ?? programme.name } ?? (zone.proposals.isEmpty ? nil : String(localized: "un programme, si tu veux"))
    }

    private func row(_ zone: V1SensitiveZone, note: String?) -> some View {
        Button { inner = .zone(zone.id) } label: { SteelItem(zone.title, note: note, opens: true) }.buttonStyle(.sharpitPressable)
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

/// One place: close up on the body, what it was through time, what the plan does with it, and what may help.
struct SteelZonePage: View {
    let store: SteelBodyStore
    let id: String
    let open: SteelOpener

    @State private var isEditing = false
    @State private var isChecking = false
    @State private var isDeleting = false
    /// The programme opened over the zone, by its id.
    @State private var shown: String?
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
    @Environment(\.dismiss) private var dismiss

    private var zone: V1SensitiveZone? { store.zones.zone(id) }
    /// A posture's own name is written large on its page.
    private var name: String? { zone.map { !$0.isTrait || $0.isResolved ? $0.title : $0.category == "POSTURE" ? String(localized: "Ta posture") : String(localized: "Ta mobilité") } }

    var body: some View {
        SteelLeaf(small: name ?? String(localized: "Zone sensible"), sky: zone.map { SteelZoneLight($0).sky }) {
            if let zone {
                let past = SteelZonePast(zone)
                SteelZoneClose(part: zone.bodyPart, side: zone.side, light: SteelZoneLight(zone), shape: SteelHumanShape(store.sex, chosen: shape)).steelHead(choices(zone))
                head(zone, past)
                if !zone.bodyPartRecognized {
                    Text("Zone non reconnue : le plan ne peut pas vérifier qu'il l'épargne. Choisis-la sur le corps pour qu'il le fasse.")
                        .font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm)
                }
                if !zone.isTrait { SteelZoneString(past: past, height: 104).padding(.top, SharpitSpacing.md) }
                if !zone.isResolved { healing(zone) }
                if zone.isTrait { programme(zone); plan(zone) } else if zone.isResolved { programme(zone) } else { plan(zone); programme(zone) }
                notes(zone)
            } else {
                SteelSentence(String(localized: "Cette zone n’est plus suivie."), size: 26).padding(.top, SharpitSpacing.xs)
            }
        } action: {
            if let zone, !zone.isResolved, !zone.isTrait {
                Button("Faire le point") { isChecking = true }.buttonStyle(.steelTempered)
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

    /// A pain says how it goes; a posture what it is worth knowing, never a figure.
    private func head(_ zone: V1SensitiveZone, _ past: SteelZonePast) -> some View {
        let said = SteelZoneWords.said(zone, past), verdict = (zone.programme ?? (zone.proposals.count == 1 ? zone.proposals.first : nil)).map { SteelZoneWords.first($0.verdict) }
        let isTrait = zone.isTrait && !zone.isResolved
        return VStack(spacing: SharpitSpacing.xxs) {
            Text(isTrait ? zone.title : said.title).font(SteelType.font(26, weight: .semibold, relativeTo: .title)).tracking(-0.5)
            if let note = isTrait ? verdict : said.note { Text(note).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate) }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, SharpitSpacing.xxs)
        .accessibilityElement(children: .combine)
    }

    private func choices(_ zone: V1SensitiveZone) -> [SteelChoice] {
        (zone.isTrait && !zone.isResolved ? [SteelChoice(title: String(localized: "Faire le point"), symbol: "checkmark.circle") { isChecking = true }] : [])
            + [SteelChoice(title: String(localized: "Modifier"), symbol: "pencil") { isEditing = true }]
            + ZoneStatusAction.available(for: zone.status).map { action in SteelChoice(title: action.label, symbol: action.symbol) { Task { await store.zones.setStatus(zone, to: action.rawValue) } } }
            + (zone.isResolved ? [SteelChoice(title: String(localized: "Ça revient"), symbol: "arrow.uturn.backward") { Task { await store.zones.setStatus(zone, to: ZoneStatusAction.resume.rawValue) } }] : [])
            + [SteelChoice(title: String(localized: "Supprimer"), isDestructive: true) { isDeleting = true }]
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
            SteelPart(title: String(localized: "Ton programme")) { steps(followed, current: followed.phase?.key) }
        } else if zone.proposals.count == 1, let only = zone.proposals.first {
            if zone.isTrait { SteelPart(title: String(localized: "Si tu veux t’en occuper")) { steps(only, current: nil) } } else {
                SteelPart(title: String(localized: "L’aider")) {
                    Button { shown = only.id } label: { SteelItem(only.name, note: only.phases.map(\.title.lowercasedFirst).joined(separator: ", "), opens: true) }.buttonStyle(.sharpitPressable)
                }
            }
        } else if !zone.proposals.isEmpty {
            SteelPart(title: String(localized: "Ça ressemble à quoi ?")) {
                ForEach(zone.proposals) { one in
                    Button { shown = one.id } label: { SteelItem(one.name, opens: true) }.buttonStyle(.sharpitPressable)
                }
            }
        }
    }

    /// The phases as steps: the one under way is filled, the others wait.
    private func steps(_ programme: V1Programme, current: String?) -> some View {
        let ink = SteelInk.posture.color
        return VStack(spacing: SharpitSpacing.md) {
            if let why = programme.mustSee { Text(SteelProgrammeWords.mustSee(why)).font(SteelType.font(16)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            HStack(alignment: .top, spacing: SharpitSpacing.xs) {
                ForEach(Array(programme.phases.enumerated()), id: \.element.id) { index, phase in
                    let isCurrent = phase.key == current
                    VStack(spacing: 2) {
                        Text("\(index + 1)").font(SteelType.font(16, weight: .semibold)).foregroundStyle(isCurrent ? .white : SharpitColor.slate).frame(width: 44, height: 44)
                            .background { if isCurrent { Circle().fill(ink) } else { Circle().strokeBorder(ink.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [4, 3.5])) } }
                            .padding(.bottom, 5)
                        Text(phase.title).font(SteelType.font(14, weight: .semibold))
                        Text(SteelProgrammeWords.rhythm(phase)).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                    }
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                }
            }
            SteelSoftButton(String(localized: "Voir le programme")) { shown = programme.id }
        }
        .frame(maxWidth: .infinity).padding(.top, SharpitSpacing.md)
    }

    private func plan(_ zone: V1SensitiveZone) -> some View {
        SteelPart(title: String(localized: "Ton plan")) {
            VStack(alignment: .leading, spacing: 6) {
                Text([zone.strategyDetail.isEmpty ? zone.strategyLabel : zone.strategyDetail, ZoneAlarmReadout.sentence(zone.alarm)].compactMap(\.self).joined(separator: " ")).font(SteelType.font(16)).lineSpacing(2)
                if let ahead = SensitiveZoneReadout.upcoming(zone.upcomingSessionsLoading) { Text(ahead).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
            }
            .fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xs)
        }
    }

    @ViewBuilder
    private func notes(_ zone: V1SensitiveZone) -> some View {
        if !zone.timeline.isEmpty {
            SteelPart(title: String(localized: "Tes points")) {
                ForEach(zone.timeline.prefix(12)) { entry in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Circle().fill(entry.severity.map { zone.isTrait ? SteelZoneLight.trait.color : $0 > 0 ? SteelZoneLight.felt($0).color : SteelZoneLight.calm.color } ?? SharpitColor.slate).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(SteelSeasonWords.day(entry.date)).font(SteelType.font(16, weight: .medium))
                            if let said = [PainMoment.from(entry.moment)?.label.lowercasedFirst, entry.sessionTitle].compactMap(\.self).nonEmpty?.joined(separator: ", ") { Text(said).font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
                            if let comment = entry.comment { Text(comment).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                        }
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        Text(entry.kind == .reading ? entry.severity.map { "\($0)" } ?? "" : entry.label).font(SteelType.font(16, weight: .semibold)).monospacedDigit()
                    }
                    .padding(.vertical, 11)
                    .overlay(alignment: .bottom) { CliniqueDivider() }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private extension Array {
    var nonEmpty: Self? { isEmpty ? nil : self }
}

/// An answer touched: the one given is filled.
struct SteelReply: View {
    let name: String
    let isGiven: Bool
    let give: () -> Void

    var body: some View {
        Button(action: give) {
            Text(name).font(SteelType.font(16, weight: isGiven ? .semibold : .medium)).lineLimit(1).padding(.horizontal, 15).frame(minHeight: 44).contentShape(.capsule)
                .foregroundStyle(isGiven ? SharpitColor.card : SharpitColor.foreground)
                .background { if isGiven { Capsule().fill(SharpitColor.foreground) } }
        }
        .buttonStyle(.plain).steelGlass().accessibilityAddTraits(isGiven ? .isSelected : [])
    }
}

/// A point on a sore place: how much, when, and what it stopped. The place takes the colour of the pain.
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
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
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

    private var light: SteelZoneLight { (draft.severity ?? 0) > 0 ? .felt(draft.severity ?? 0) : .calm }

    var body: some View {
        SteelLeaf(small: zone.title, sky: light.sky) {
            SteelZoneClose(part: zone.bodyPart, side: zone.side, light: light, shape: shape, height: 280)
            SteelStepTrack(name: String(localized: "Ça fait mal"), words: (0...10).map { String(localized: "\($0) sur 10") }, value: $draft.severity, hues: [0, 2, 4, 7, 10].map { $0 == 0 ? SteelZoneLight.calm.color : SteelZoneLight.felt($0).color })
                .padding(.top, SharpitSpacing.sm)
            asked(String(localized: "Quand")) {
                ForEach(PainMoment.allCases) { moment in
                    SteelReply(name: moment.label, isGiven: moment == draft.moment) { withAnimation(.snappy) { draft.pick(moment == draft.moment ? nil : moment, recent: sessions) } }
                }
                if draft.moment?.followsASession == true, let session = draft.session {
                    GlassMenu(session.title, size: 16, choices: sessions.map { recent in
                        SteelChoice(title: recent.title, effect: SteelSeasonWords.day(recent.date), isChosen: recent.id == session.id) { draft.session = recent }
                    })
                }
            }
            asked(String(localized: "Ta séance")) {
                ForEach(Self.impacts, id: \.value) { impact in
                    let isGiven = impact.value.rawValue == draft.functionalImpact
                    SteelReply(name: impact.said, isGiven: isGiven) { withAnimation(.snappy) { draft.functionalImpact = isGiven ? nil : impact.value.rawValue } }
                }
                SteelReply(name: "✏️  " + (draft.comment.isEmpty ? String(localized: "Un mot") : draft.comment), isGiven: false) { isWriting = true }
                    .steelPopover(isPresented: $isWriting) { SteelTextPanel(prompt: String(localized: "Ce que tu as senti"), text: $draft.comment, isLong: true) }
            }
            if let error = zones.saveError { Text(error).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md) }
        } action: {
            Button("Noter") { save() }.buttonStyle(.steelTempered).disabled(isSaving)
        }
        .sharpitDoneSeal(isKept)
    }

    private func asked(_ title: String, @ViewBuilder _ answers: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            Text(title).font(SteelType.font(16, weight: .medium))
            SteelWordFlow(gap: 8) { answers() }
        }
        .padding(.top, SharpitSpacing.md)
    }

    private static let impacts: [(value: ZoneCheckinImpact, said: String)] = [
        (.unchanged, String(localized: "Pareil")), (.adapted, String(localized: "Adaptée")), (.stopped, String(localized: "Arrêtée")),
    ]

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

    init(store: SteelBodyStore, zone: V1SensitiveZone?, spot: SteelBodySpot? = nil) {
        (self.store, self.zone) = (store, zone)
        var draft = zone.map { SensitiveZoneDraft(zone: $0, offered: store.zones.zones?.bodyParts ?? []) } ?? .newReport()
        // Touched on the page before: it is already said.
        if let spot { (draft.bodyPart, draft.side, draft.severity) = (spot.part, spot.side, 4) }
        _draft = State(initialValue: draft)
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
                GlassWord(draft.description.isEmpty ? String(localized: "Ajouter un mot") : draft.description, size: 16) { isWriting = true }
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
                GlassWord(String(localized: "Plutôt « \(suggestion) » ?"), size: 16) { draft.title = suggestion }
                    .transition(.opacity)
            }
            // A place the body here does not show is kept under the athlete's own name.
            if draft.region == nil, !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                GlassWord(String(localized: "Garder « \(draft.title) »"), size: 16) {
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
            @MainActor func pick(_ side: String) { withAnimation(.snappy) { (draft.bodyPart, draft.side) = (part, side) }; if draft.severity == nil { draft.severity = 4 } }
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
