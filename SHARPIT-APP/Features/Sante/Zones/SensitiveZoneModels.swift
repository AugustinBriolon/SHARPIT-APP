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

    static let sides = [
        Choice(value: "NA", label: String(localized: "Sans objet")),
        Choice(value: "LEFT", label: String(localized: "Gauche")),
        Choice(value: "RIGHT", label: String(localized: "Droite")),
        Choice(value: "BILATERAL", label: String(localized: "Les deux")),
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
    /// « 2 ouvertes · 1 résolue », with only what there is.
    static func count(open: Int, resolved: Int) -> String {
        let parts = [
            open > 0 ? plural(open, String(localized: "ouverte"), String(localized: "ouvertes")) : nil,
            resolved > 0 ? plural(resolved, String(localized: "résolue"), String(localized: "résolues")) : nil,
        ].compactMap(\.self)
        return parts.isEmpty ? String(localized: "Aucune zone déclarée") : parts.joined(separator: " · ")
    }

    static func upcoming(_ count: Int) -> String? {
        switch count {
        case 0: nil
        case 1: String(localized: "1 séance à venir la sollicite")
        default: String(localized: "\(count) séances à venir la sollicitent")
        }
    }

    private static func plural(_ count: Int, _ one: String, _ many: String) -> String {
        count == 1 ? "1 \(one)" : "\(count) \(many)"
    }
}
