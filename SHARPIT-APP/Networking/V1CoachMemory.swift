import Foundation

nonisolated enum CoachMemoryType: String, Codable, CaseIterable, Identifiable, Sendable {
    case travel = "TRAVEL"
    case constraint = "CONSTRAINT"
    case injury = "INJURY"
    case preference = "PREFERENCE"
    case note = "NOTE"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .travel: String(localized: "Déplacement / voyage")
        case .constraint: String(localized: "Contrainte")
        case .injury: String(localized: "Blessure / gêne")
        case .preference: String(localized: "Préférence")
        case .note: String(localized: "Note")
        }
    }

    /// In a choice of kinds, where « Déplacement / voyage » would not fit.
    var shortLabel: String {
        switch self {
        case .travel: String(localized: "Déplacement")
        case .constraint: String(localized: "Contrainte")
        case .injury: String(localized: "Blessure")
        case .preference: String(localized: "Préférence")
        case .note: String(localized: "Note")
        }
    }

    var symbol: String {
        switch self {
        case .travel: "airplane"
        case .constraint: "calendar.badge.exclamationmark"
        case .injury: "bandage"
        case .preference: "slider.horizontal.3"
        case .note: "note.text"
        }
    }

    /// PREFERENCE / NOTE stay until archived (open-ended end date on the server).
    var isOpenEnded: Bool {
        switch self {
        case .preference, .note: true
        default: false
        }
    }
}

nonisolated enum TravelTrainingConstraint: String, Codable, CaseIterable, Identifiable, Sendable {
    case full = "FULL"
    case reduced = "REDUCED"
    case mobilityOnly = "MOBILITY_ONLY"
    case none = "NONE"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .full: String(localized: "Entraînement normal")
        case .reduced: String(localized: "Charge allégée")
        case .mobilityOnly: String(localized: "Mobilité seule")
        case .none: String(localized: "Pause complète")
        }
    }

    var badgeText: String {
        switch self {
        case .full: String(localized: "Normal")
        case .reduced: String(localized: "Allégé")
        case .mobilityOnly: String(localized: "Mobilité")
        case .none: String(localized: "Pause")
        }
    }
}

nonisolated struct CoachMemoryEntry: Identifiable, Codable, Sendable, Hashable {
    let id: String
    var type: CoachMemoryType
    var label: String?
    var locationLabel: String?
    var startDate: Date
    var endDate: Date
    var note: String?
    var trainingConstraint: TravelTrainingConstraint
    var allowedDisciplines: [String]?
    var isActive: Bool

    enum CodingKeys: String, CodingKey {
        case id, type, label, locationLabel
        case startDate, endDate, note, trainingConstraint, allowedDisciplines, isActive
    }

    init(
        id: String = UUID().uuidString,
        type: CoachMemoryType,
        label: String? = nil,
        locationLabel: String? = nil,
        startDate: Date,
        endDate: Date,
        note: String? = nil,
        trainingConstraint: TravelTrainingConstraint = .full,
        allowedDisciplines: [String]? = nil,
        isActive: Bool = false
    ) {
        self.id = id
        self.type = type
        self.label = label
        self.locationLabel = locationLabel
        self.startDate = startDate
        self.endDate = endDate
        self.note = note
        self.trainingConstraint = trainingConstraint
        self.allowedDisciplines = allowedDisciplines
        self.isActive = isActive
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        type = try container.decode(CoachMemoryType.self, forKey: .type)
        label = try container.decodeIfPresent(String.self, forKey: .label)
        locationLabel = try container.decodeIfPresent(String.self, forKey: .locationLabel)
        let startRaw = try container.decode(String.self, forKey: .startDate)
        let endRaw = try container.decode(String.self, forKey: .endDate)
        startDate = try Self.serverDay(startRaw, key: .startDate, in: container)
        endDate = try Self.serverDay(endRaw, key: .endDate, in: container)
        note = try container.decodeIfPresent(String.self, forKey: .note)
        trainingConstraint = (try? container.decode(TravelTrainingConstraint.self, forKey: .trainingConstraint)) ?? .full
        allowedDisciplines = try container.decodeIfPresent([String].self, forKey: .allowedDisciplines)
        isActive = (try? container.decodeIfPresent(Bool.self, forKey: .isActive)) ?? false
    }

    /// The server sends a day as "yyyy-MM-dd" (an instant once): read as UTC midnight, the shape
    /// every reader of these entries expects. A day it cannot read fails the entry rather than
    /// silently becoming today, which once showed a trip on the 7th as starting the 5th.
    private static func serverDay(
        _ raw: String,
        key: CodingKeys,
        in container: KeyedDecodingContainer<CodingKeys>
    ) throws -> Date {
        if let instant = APIDate.instant(raw) { return instant }
        if let date = APIDate.day(raw, calendar: APIDate.utcCalendar) { return date }
        throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Invalid day \(raw)")
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(label, forKey: .label)
        try container.encodeIfPresent(locationLabel, forKey: .locationLabel)
        try container.encode(startDate.toAPI, forKey: .startDate)
        try container.encode(endDate.toAPI, forKey: .endDate)
        try container.encodeIfPresent(note, forKey: .note)
        try container.encode(trainingConstraint, forKey: .trainingConstraint)
        try container.encodeIfPresent(allowedDisciplines, forKey: .allowedDisciplines)
        try container.encode(isActive, forKey: .isActive)
    }

    var displayTitle: String {
        if let label, !label.isEmpty { return label }
        if let locationLabel, !locationLabel.isEmpty { return locationLabel }
        return type.label
    }

    var formattedDateRange: String {
        let fmt = DateFormatter()
        fmt.locale = AppLanguage.locale
        // The server keeps a day as a UTC midnight: read in local time, it is yesterday west of Greenwich.
        fmt.timeZone = TimeZone(identifier: "UTC")
        fmt.dateFormat = "d MMM"
        let startStr = fmt.string(from: startDate)
        if MemoryEntryDraft.isOpenEnd(endDate) {
            // An injury with no return date yet: since when, not « until 2099 ».
            return type.isOpenEnded ? String(localized: "Durable") : String(localized: "Depuis le \(startStr)")
        }
        let endStr = fmt.string(from: endDate)
        if startStr == endStr {
            return startStr
        }
        return "\(startStr) → \(endStr)"
    }
}

nonisolated struct CoachMemorySnapshot: Codable, Sendable, Equatable {
    var entries: [CoachMemoryEntry]
    var activeId: String?
    var profileContext: String
    /// The trips already over, the latest first (SHARPIT ADR-245): looked back on, never planned around.
    var pastTrips: [CoachMemoryEntry]

    enum CodingKeys: String, CodingKey {
        case entries, activeId, profileContext, pastTrips
    }

    init(entries: [CoachMemoryEntry] = [], activeId: String? = nil, profileContext: String = "", pastTrips: [CoachMemoryEntry] = []) {
        self.entries = entries
        self.activeId = activeId
        self.profileContext = profileContext
        self.pastTrips = pastTrips
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        entries = (try? container.decode([CoachMemoryEntry].self, forKey: .entries)) ?? []
        activeId = try container.decodeIfPresent(String.self, forKey: .activeId)
        profileContext = (try? container.decodeIfPresent(String.self, forKey: .profileContext)) ?? ""
        pastTrips = (try? container.decode([CoachMemoryEntry].self, forKey: .pastTrips)) ?? []
    }
}

nonisolated struct CreateCoachMemoryInput: Codable, Sendable {
    var type: CoachMemoryType
    var label: String?
    var locationLabel: String?
    var startDate: Date
    var endDate: Date
    var note: String?
    var trainingConstraint: TravelTrainingConstraint?
    var allowedDisciplines: [String]?

    enum CodingKeys: String, CodingKey {
        case type, label, locationLabel, startDate, endDate, note, trainingConstraint, allowedDisciplines
    }

    /// Whether a stored entry is this one: same kind, same name, same first day.
    func describes(_ entry: CoachMemoryEntry) -> Bool {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return entry.type == type
            && entry.label == label
            && entry.locationLabel == locationLabel
            && utc.isDate(entry.startDate, inSameDayAs: startDate)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(label, forKey: .label)
        try container.encodeIfPresent(locationLabel, forKey: .locationLabel)
        try container.encode(startDate.toAPI, forKey: .startDate)
        try container.encode(endDate.toAPI, forKey: .endDate)
        try container.encodeIfPresent(note, forKey: .note)
        try container.encodeIfPresent(trainingConstraint, forKey: .trainingConstraint)
        try container.encodeIfPresent(allowedDisciplines, forKey: .allowedDisciplines)
    }
}
