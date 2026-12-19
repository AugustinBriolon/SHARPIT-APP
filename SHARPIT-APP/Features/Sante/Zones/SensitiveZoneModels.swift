import Foundation

/// The words and choices of the zones pages. The web decides what a zone does to the plan; these
/// only name the options the athlete picks from (SHARPIT ADR-068).
nonisolated enum SensitiveZoneOptions {
    struct Choice: Identifiable, Hashable, Sendable {
        let value: String
        let label: String
        var id: String { value }
    }

    static let categories = [
        Choice(value: "PAIN", label: String(localized: "Douleur")),
        Choice(value: "INJURY", label: String(localized: "Blessure")),
        Choice(value: "MOBILITY", label: String(localized: "Mobilité")),
        Choice(value: "POSTURE", label: String(localized: "Posture")),
        Choice(value: "OTHER", label: String(localized: "Autre")),
    ]

    /// Detail under each category row on the declare sheet.
    static func categoryDetail(_ value: String) -> String {
        switch value {
        case "PAIN": String(localized: "Ça fait mal, sans blessure identifiée.")
        case "INJURY": String(localized: "Diagnostiquée ou évidente : entorse, déchirure, tendinite…")
        case "MOBILITY": String(localized: "Amplitude limitée, à travailler plutôt qu'à éviter.")
        case "POSTURE": String(localized: "Un déséquilibre à corriger dans le geste.")
        default: String(localized: "Autre chose à faire suivre par le coach.")
        }
    }

    static func categorySymbol(_ value: String) -> String {
        switch value {
        case "PAIN": "bolt"
        case "INJURY": "bandage"
        case "MOBILITY": "figure.flexibility"
        case "POSTURE": "figure.stand"
        default: "ellipsis.circle"
        }
    }

    /// Same threshold as the onboarding pain track: above it, the coach lightens load on the zone.
    static let painThreshold = 5

    static let sides = [
        Choice(value: "NA", label: String(localized: "Sans objet")),
        Choice(value: "LEFT", label: String(localized: "Gauche")),
        Choice(value: "RIGHT", label: String(localized: "Droite")),
        Choice(value: "BILATERAL", label: String(localized: "Les deux")),
    ]

    /// What the athlete can still do — the web reads it with the severity to grade the plan.
    static let impacts = [
        Choice(value: "NONE", label: String(localized: "Aucune gêne")),
        Choice(value: "MILD", label: String(localized: "Gêne légère")),
        Choice(value: "MODERATE", label: String(localized: "Gêne modérée")),
        Choice(value: "LIMITING", label: String(localized: "Limite l'entraînement")),
        Choice(value: "STOPPED", label: String(localized: "Empêche de s'entraîner")),
    ]

    /// Posture and mobility are worked on, not avoided: their impact question reads differently.
    static func isCorrective(_ category: String) -> Bool {
        category == "POSTURE" || category == "MOBILITY"
    }

    static func label(_ value: String, in choices: [Choice]) -> String {
        choices.first { $0.value == value }?.label ?? value
    }
}

/// The server's text limits on a physical note and its check-ins (SHARPIT ADR-089), counted
/// in UTF-16 units as JavaScript counts them: the fields stop there instead of the save being
/// refused.
nonisolated enum PhysicalNoteLimits {
    static let title = 120
    static let bodyPart = 80
    static let description = 2_000
    static let comment = 1_000

    static func clamp(_ text: String, to limit: Int) -> String {
        guard text.utf16.count > limit else { return text }
        var clamped = String(text.prefix(limit))
        while clamped.utf16.count > limit { clamped.removeLast() }
        return clamped
    }
}

/// A zone being declared or edited.
nonisolated struct SensitiveZoneDraft: Equatable, Sendable {
    /// Nil until the athlete picks a category on the declare sheet.
    var category: String?
    var title = "" { didSet { title = PhysicalNoteLimits.clamp(title, to: PhysicalNoteLimits.title) } }
    /// One of the offered body parts, or nil when the athlete writes their own.
    var bodyPart: String?
    var customBodyPart = "" {
        didSet { customBodyPart = PhysicalNoteLimits.clamp(customBodyPart, to: PhysicalNoteLimits.bodyPart) }
    }
    var side = "NA"
    /// Nil until the pain track is touched — same rule as the onboarding sheet.
    var severity: Int?
    var functionalImpact: String?
    var description = "" {
        didSet { description = PhysicalNoteLimits.clamp(description, to: PhysicalNoteLimits.description) }
    }
    var affectsTraining = true

    init() {}

    init(zone: V1SensitiveZone, offered: [String]) {
        category = zone.category
        title = zone.title
        if let part = zone.bodyPart, offered.contains(part) {
            bodyPart = part
        } else {
            customBodyPart = zone.bodyPart ?? ""
        }
        side = zone.side
        severity = zone.severity
        functionalImpact = zone.functionalImpact
        description = zone.description ?? ""
        affectsTraining = zone.affectsTraining
    }

    var region: String? {
        if let bodyPart { return bodyPart }
        let custom = customBodyPart.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? nil : custom
    }

    /// Off-map regions still need an explicit side; the silhouette already set it for mapped ones.
    var asksForSide: Bool { region != nil && !SensitiveZoneBody.isOnMap(region) }

    /// The name the athlete gave, or « Douleur · Genou » when they gave none.
    var resolvedTitle: String {
        let typed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty { return typed }
        let kind = SensitiveZoneOptions.label(
            category ?? "PAIN",
            in: SensitiveZoneOptions.categories
        )
        return [kind, region].compactMap { $0 }.joined(separator: " · ")
    }

    /// A new report: most zones are a pain, so it is chosen and one tap changes it.
    static func newReport() -> SensitiveZoneDraft {
        var draft = SensitiveZoneDraft()
        draft.category = "PAIN"
        return draft
    }

    /// What still keeps the report from being sent, in the order the sheet asks it.
    var gaps: [ZoneReportGap] {
        [
            region == nil ? .place : nil,
            category == nil ? .kind : nil,
            severity == nil ? .level : nil,
        ].compactMap(\.self)
    }

    var isComplete: Bool { gaps.isEmpty }

    /// « Genou gauche · 4/10 », what the send button says it will record.
    var reportLine: String? {
        guard let place = SensitiveZoneBody.caption(part: region, side: side) ?? region else { return nil }
        guard let severity else { return place }
        return "\(place) · \(severity)/10"
    }

    private var trimmedDescription: String? {
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    var createInput: CreatePhysicalNoteInput {
        CreatePhysicalNoteInput(
            category: category ?? "PAIN",
            title: resolvedTitle,
            bodyPart: region ?? "",
            side: side,
            severity: severity ?? 0,
            affectsTraining: affectsTraining,
            functionalImpact: functionalImpact,
            description: trimmedDescription
        )
    }

    /// Only what changed against the zone as served.
    func patch(from zone: V1SensitiveZone) -> PhysicalNotePatch {
        var patch = PhysicalNotePatch()
        if category != zone.category { patch.category = category }
        if resolvedTitle != zone.title { patch.title = resolvedTitle }
        if region != zone.bodyPart { patch.bodyPart = region }
        if side != zone.side { patch.side = side }
        if severity != zone.severity { patch.severity = severity }
        if functionalImpact != zone.functionalImpact { patch.functionalImpact = functionalImpact }
        if trimmedDescription != zone.description { patch.description = trimmedDescription ?? "" }
        if affectsTraining != zone.affectsTraining { patch.affectsTraining = affectsTraining }
        return patch
    }
}

/// One answer a report still lacks.
nonisolated enum ZoneReportGap: Equatable, Sendable {
    case place, kind, level

    var prompt: String {
        switch self {
        case .place: String(localized: "Touche la zone sur le corps.")
        case .kind: String(localized: "Dis ce que c'est.")
        case .level: String(localized: "Note-la de 0 à 10.")
        }
    }
}

/// When a pain was felt (SHARPIT ADR-214): the plan reads a morning after a session, and pain
/// during a session or at rest, differently from a bare figure.
nonisolated enum PainMoment: String, CaseIterable, Identifiable, Sendable {
    case waking = "WAKING"
    case during = "DURING"
    case after = "AFTER"
    case rest = "REST"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .waking: String(localized: "Au réveil")
        case .during: String(localized: "Pendant l'effort")
        case .after: String(localized: "Après la séance")
        case .rest: String(localized: "Au repos")
        }
    }

    var symbol: String {
        switch self {
        case .waking: "sunrise"
        case .during: "flame"
        case .after: "moon"
        case .rest: "sofa"
        }
    }

    /// A pain felt during or after a session is tied to it, unless the athlete says otherwise.
    var followsASession: Bool { self == .during || self == .after }

    static func from(_ raw: String?) -> PainMoment? { raw.flatMap(PainMoment.init(rawValue:)) }
}

/// What the athlete could do, as a follow-up asks it: three answers anyone can give at once,
/// stored in the web's scale.
nonisolated enum ZoneCheckinImpact: String, CaseIterable, Identifiable, Sendable {
    case unchanged = "NONE"
    case adapted = "MODERATE"
    case stopped = "STOPPED"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .unchanged: String(localized: "Rien changé")
        case .adapted: String(localized: "Adapté ma séance")
        case .stopped: String(localized: "Dû arrêter")
        }
    }

    var symbol: String {
        switch self {
        case .unchanged: "figure.run"
        case .adapted: "slider.horizontal.3"
        case .stopped: "hand.raised"
        }
    }
}

/// One follow-up being written.
nonisolated struct ZoneCheckinDraft: Equatable, Sendable {
    var severity: Int?
    var functionalImpact: String?
    var comment = "" { didSet { comment = PhysicalNoteLimits.clamp(comment, to: PhysicalNoteLimits.comment) } }
    var moment: PainMoment?
    var session: V1ZoneSession?

    init(severity: Int? = nil, moment: PainMoment? = nil, session: V1ZoneSession? = nil) {
        self.severity = severity
        self.moment = moment
        self.session = session
    }

    var isComplete: Bool { severity != nil }

    /// Picks a moment; one after a session ties the latest one unless a session is already chosen,
    /// one that is not lets the tie go.
    mutating func pick(_ moment: PainMoment?, recent: [V1ZoneSession]) {
        self.moment = moment
        if moment?.followsASession == true {
            if session == nil { session = recent.first }
        } else {
            session = nil
        }
    }

    var input: PhysicalCheckinInput? {
        guard let severity else { return nil }
        let text = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        return PhysicalCheckinInput(
            severity: severity,
            functionalImpact: functionalImpact,
            comment: text.isEmpty ? nil : text,
            moment: moment?.rawValue,
            activityId: session?.kind == .activity ? session?.id : nil,
            plannedSessionId: session?.kind == .planned ? session?.id : nil
        )
    }
}

/// The words of a zone page that a said moment changed (ADR-214).
nonisolated enum ZoneAlarmReadout {
    static func sentence(_ alarm: String?) -> String? {
        switch alarm {
        case "during-effort": String(localized: "Plus de 5 pendant l'effort : protégée jusqu'au prochain point.")
        case "at-rest": String(localized: "Elle fait mal au repos : protégée tant que ça dure.")
        case "overnight-rise": String(localized: "Elle a monté pendant la nuit après la séance : protégée.")
        default: nil
        }
    }

    /// « Mardi · après la séance · Seuil 40 min ».
    @MainActor static func when(_ entry: V1ZoneTimelineEntry, now: Date = Date(), locale: Locale = SharpitLocale.current) -> String {
        let day = Calendar.current.isDate(entry.date, inSameDayAs: now)
            ? String(localized: "Aujourd'hui")
            : entry.date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(locale)).capitalizedFirst
        let moment = PainMoment.from(entry.moment).map { $0.label.lowercased() }
        return [day, moment, entry.sessionTitle].compactMap { $0 }.joined(separator: " · ")
    }

    /// « dernier point : 3, il y a 2 jours ».
    @MainActor static func lastPoint(_ zone: V1SensitiveZone, now: Date = Date(), locale: Locale = SharpitLocale.current) -> String? {
        guard let last = zone.readings.last, let severity = last.severity else { return nil }
        let ago = last.date.formatted(.relative(presentation: .named).locale(locale))
        return String(localized: "dernier point : \(severity), \(ago)")
    }
}

/// The status changes a zone offers, in the order they read.
nonisolated enum ZoneStatusAction: String, CaseIterable, Identifiable, Sendable {
    case monitor = "MONITORING"
    case resume = "ACTIVE"
    case resolve = "RESOLVED"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .monitor: String(localized: "Passer sous surveillance")
        case .resume: String(localized: "Remettre en cours")
        case .resolve: String(localized: "Marquer résolue")
        }
    }

    var symbol: String {
        switch self {
        case .monitor: "eye"
        case .resume: "arrow.uturn.backward"
        case .resolve: "checkmark.circle"
        }
    }

    /// From a resolved zone, the only way is back: a relapse.
    static func available(for status: String) -> [ZoneStatusAction] {
        switch status {
        case "ACTIVE": [.monitor, .resolve]
        case "MONITORING": [.resume, .resolve]
        default: []
        }
    }
}

/// The lines Santé shows about the zones, before opening them.
nonisolated enum SensitiveZoneReadout {
    /// « 1 à protéger · 2 à corriger », or nil when nothing is open.
    static func summary(_ zones: [V1SensitiveZone]) -> String? {
        let open = zones.filter { !$0.isResolved }
        guard !open.isEmpty else { return nil }
        let groups: [(V1SensitiveZone.Strategy, String)] = [
            (.protect, String(localized: "à protéger")),
            (.progressive, String(localized: "en reprise")),
            (.correct, String(localized: "à corriger")),
        ]
        let parts = groups.compactMap { strategy, words -> String? in
            let count = open.filter { $0.strategy == strategy }.count
            return count > 0 ? "\(count) \(words)" : nil
        }
        return parts.isEmpty ? plural(open.count, String(localized: "zone suivie"), String(localized: "zones suivies")) : parts.joined(separator: " · ")
    }

    /// The question that leads Santé's card, when one is owed.
    static func prompt(_ zones: [V1SensitiveZone]) -> String? {
        let suggested = zones.filter(\.resolutionSuggested)
        if let first = suggested.first {
            return suggested.count == 1
                ? String(localized: "« \(first.title) » ne fait plus mal : c'est résolu ?")
                : String(localized: "\(suggested.count) zones ne font plus mal : à clore ?")
        }
        return zones.first { $0.followUpQuestion != nil }?.followUpQuestion
    }

    /// « 2 ouvertes · 1 résolue », with only what there is.
    static func count(open: Int, resolved: Int) -> String {
        let parts = [
            open > 0 ? plural(open, String(localized: "ouverte"), String(localized: "ouvertes")) : nil,
            resolved > 0 ? plural(resolved, String(localized: "résolue"), String(localized: "résolues")) : nil,
        ].compactMap(\.self)
        return parts.isEmpty ? String(localized: "Aucune zone déclarée") : parts.joined(separator: " · ")
    }

    /// The last eight readings, oldest first, for the row's bars.
    static func levels(_ readings: [V1ZoneTimelineEntry]) -> [Int] {
        Array(readings.sorted { $0.date < $1.date }.compactMap(\.severity).suffix(8))
    }

    /// « gêne 2 / 10 · en baisse », the trend from the last two readings; the place without a reading.
    static func standing(_ zone: V1SensitiveZone) -> String {
        guard let severity = zone.severity else { return "\(zone.categoryLabel) · \(zone.place)" }
        let level = String(localized: "gêne \(severity) / 10")
        let levels = levels(zone.readings)
        guard levels.count >= 2 else { return "\(level) · \(zone.place)" }
        let last = levels[levels.count - 1], before = levels[levels.count - 2]
        let trend = last < before ? String(localized: "en baisse") : last > before ? String(localized: "en hausse") : String(localized: "stable")
        return "\(level) · \(trend)"
    }

    /// « résolue en juin ».
    @MainActor static func resolved(_ date: Date?, locale: Locale = SharpitLocale.current) -> String {
        guard let date else { return String(localized: "résolue") }
        return String(localized: "résolue en \(date.formatted(.dateTime.month(.wide).locale(locale)))")
    }

    static func severity(_ value: Int?) -> String {
        value.map { "\($0)/10" } ?? "—"
    }

    static func upcoming(_ count: Int) -> String? {
        switch count {
        case 0: nil
        case 1: String(localized: "1 séance à venir la sollicite")
        default: String(localized: "\(count) séances à venir la sollicitent")
        }
    }

    static func relapses(_ count: Int) -> String? {
        switch count {
        case 0: nil
        case 1: String(localized: "1 rechute")
        default: "\(count) rechutes"
        }
    }

    private static func plural(_ count: Int, _ one: String, _ many: String) -> String {
        count == 1 ? "1 \(one)" : "\(count) \(many)"
    }
}
