import Foundation

/// What the trip finder needs of one calendar event, read from EventKit by `AppleCalendarSync`.
nonisolated struct CalendarEventFacts: Equatable, Sendable {
    let id: String
    let title: String
    let location: String?
    /// The place picked from a map (`EKStructuredLocation.title`), which some calendars send without
    /// filling the location's text.
    var placeName: String? = nil
    let start: Date
    let end: Date
    let isAllDay: Bool
    let isRecurring: Bool
    /// A session SharpIt itself wrote into the calendar.
    let isSharpit: Bool
}

/// A trip the calendar suggests: what to prefill the trip's form with.
nonisolated struct CalendarTripCandidate: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let location: String?
    let firstDay: Date
    let lastDay: Date
}

/// Finds the trips the athlete has not declared in their own calendar (the athlete's call,
/// 2026-12-04). An event becomes a proposal when it is one-off (not recurring), not a SharpIt
/// session, still ahead within the horizon, and reads as a trip: it runs over two days or more,
/// or its title or place says travel. One already covered by a declared trip or constraint, or
/// dismissed, is left out. The home town is not known, so a long event at home is proposed too:
/// « Ignorer » takes it out for good.
nonisolated enum CalendarTripDetector {
    static let horizonDays = 60

    /// Words that make a one-day event a trip, folded (no accents, lower case).
    static let travelWords = [
        "vol ", "vol:", "flight", "avion", "aeroport", "airport", "train", "tgv", "sncf", "eurostar",
        "hotel", "airbnb", "voyage", "deplacement", "seminaire", "conference", "salon", "vacances",
        "conge", "weekend a", "week-end a", "trip", "travel",
    ]

    static func candidates(
        _ events: [CalendarEventFacts],
        declared: [CoachMemoryEntry],
        dismissed: Set<String>,
        today: Date = .now,
        calendar: Calendar = .current
    ) -> [CalendarTripCandidate] {
        let todayKey = PlanTravel.dayKey(today, in: calendar)
        let horizon = calendar.date(byAdding: .day, value: horizonDays, to: today) ?? today
        let taken = declared
            .filter { $0.type == .travel || $0.type == .constraint }
            .map { (PlanTravel.dayKey($0.startDate, in: utc), PlanTravel.dayKey($0.endDate, in: utc)) }
        var seen = Set<String>()
        return events
            .filter { !$0.isRecurring && !$0.isSharpit && !dismissed.contains($0.id) && $0.start < horizon }
            .compactMap { event -> CalendarTripCandidate? in
                let first = calendar.startOfDay(for: event.start)
                // An all-day event ends at the next midnight: its last day is the one before.
                let lastInstant = event.isAllDay ? event.end.addingTimeInterval(-1) : event.end
                let last = max(first, calendar.startOfDay(for: lastInstant))
                let firstKey = PlanTravel.dayKey(first, in: calendar), lastKey = PlanTravel.dayKey(last, in: calendar)
                guard lastKey >= todayKey else { return nil }
                guard firstKey != lastKey || saysTravel(event) else { return nil }
                guard !taken.contains(where: { $0.0 <= lastKey && $0.1 >= firstKey }) else { return nil }
                let key = "\(firstKey)-\(lastKey)-\(fold(event.title))"
                guard seen.insert(key).inserted else { return nil }
                return CalendarTripCandidate(
                    id: event.id,
                    title: event.title.trimmingCharacters(in: .whitespacesAndNewlines),
                    location: destination(of: event),
                    firstDay: first,
                    lastDay: last
                )
            }
            .sorted { $0.firstDay < $1.firstDay }
    }

    /// Where the event goes, as the trip's « Destination » asks it — a town, not an address: the
    /// event's place (its text, else the place picked on a map), read down to the town when it is an
    /// address; else the town its title names (« Week-end à Lyon », « Vol → Lisbonne »).
    static func destination(of event: CalendarEventFacts) -> String? {
        for place in [event.location, event.placeName] {
            if let town = town(inPlace: place) { return town }
        }
        return town(inTitle: event.title)
    }

    /// « Gare de Lyon⏎Pl. Louis-Armand, 75012 Paris, France » → « Paris »; « Lyon, France » →
    /// « Lyon »; « Chamonix-Mont-Blanc » as it is. The town follows a postcode when there is one;
    /// otherwise the place's first part.
    static func town(inPlace place: String?) -> String? {
        let text = place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { return nil }
        let parts = text
            .components(separatedBy: CharacterSet(charactersIn: ",\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for part in parts {
            if let match = part.firstMatch(of: /^(?:[A-Z]{1,2}-?)?\d{4,5}\s+(.+)$/) {
                return String(match.1).trimmingCharacters(in: .whitespaces)
            }
        }
        return parts.first { !$0.contains(where: \.isNumber) } ?? parts.first
    }

    /// The town after « à », « pour », « vers », « → » or « - » in a title, when it opens on a capital.
    static func town(inTitle title: String) -> String? {
        let pattern = /(?:\s(?:à|a|pour|vers|en)\s|\s?(?:→|->|–|—)\s?)(\p{Lu}[\p{L}'’\-]+(?:[ \-](?:\p{Lu}[\p{L}'’\-]+|sur|sous|de|du|la|le|les|en))*)/
        guard let match = title.matches(of: pattern).last else { return nil }
        let town = String(match.1).trimmingCharacters(in: .whitespaces)
        return town.count >= 2 ? town : nil
    }

    static func saysTravel(_ event: CalendarEventFacts) -> Bool {
        let text = fold(event.title + " " + (event.location ?? "")) + " "
        return travelWords.contains { text.contains($0) }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR")).lowercased()
    }

    /// The trip's form, filled from the event: its name, its place, its days.
    static func draft(_ candidate: CalendarTripCandidate) -> MemoryEntryDraft {
        var draft = MemoryEntryDraft(type: .travel)
        draft.title = candidate.title
        draft.location = candidate.location ?? ""
        draft.startDay = candidate.firstDay
        draft.endDay = candidate.lastDay
        return draft
    }

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }
}

/// The calendar events the athlete said were not trips, on this iPhone.
nonisolated enum CalendarTripDismissals {
    static let key = "calendarTrips.dismissed"

    static func all(_ defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: key) ?? [])
    }

    static func dismiss(_ id: String, _ defaults: UserDefaults = .standard) {
        // Capped: event ids of trips long past need not be kept forever.
        defaults.set(Array((all(defaults).union([id])).suffix(200)), forKey: key)
    }
}
