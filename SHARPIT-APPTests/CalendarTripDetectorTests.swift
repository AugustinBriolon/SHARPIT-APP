import Foundation
import Testing
@testable import Sharpit

private var paris: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    return calendar
}

private func day(_ d: Int, _ hour: Int = 9) -> Date {
    paris.date(from: DateComponents(year: 2026, month: 12, day: d, hour: hour))!
}

private func event(
    _ id: String, _ title: String, from: Date, to: Date, allDay: Bool = false,
    recurring: Bool = false, sharpit: Bool = false, place: String? = nil
) -> CalendarEventFacts {
    CalendarEventFacts(id: id, title: title, location: place, start: from, end: to,
                       isAllDay: allDay, isRecurring: recurring, isSharpit: sharpit)
}

@Test func aTripIsFoundWhereTheCalendarRunsOverSeveralDaysOrSaysTravel() {
    let today = day(4)
    let events = [
        event("seminar", "Séminaire équipe", from: day(10), to: day(12, 18), place: "Lyon"),
        // An all-day event ends at the next midnight: one day, not two.
        event("birthday", "Anniversaire", from: paris.startOfDay(for: day(8)), to: paris.startOfDay(for: day(9)), allDay: true),
        event("flight", "Vol AF 1234", from: day(15, 7), to: day(15, 9)),
        event("weekly", "Réunion hebdo", from: day(6), to: day(8), recurring: true),
        event("session", "Course · Endurance", from: day(7), to: day(9), sharpit: true),
        event("meeting", "Point projet", from: day(9, 10), to: day(9, 11)),
    ]
    let found = CalendarTripDetector.candidates(events, declared: [], dismissed: [], today: today, calendar: paris)
    #expect(found.map(\.id) == ["seminar", "flight"])
    #expect(found.first?.location == "Lyon")
    #expect(paris.component(.day, from: found[0].lastDay) == 12)
}

@Test func aTripAlreadyDeclaredOrDismissedIsNotProposedAgain() {
    let today = day(4)
    let events = [
        event("seminar", "Séminaire", from: day(10), to: day(12, 18)),
        event("holiday", "Vacances", from: day(20), to: day(27)),
    ]
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let declared = CoachMemoryEntry(
        id: "t1", type: .travel, label: "Lyon", locationLabel: "Lyon",
        startDate: utc.date(from: DateComponents(year: 2026, month: 12, day: 11))!,
        endDate: utc.date(from: DateComponents(year: 2026, month: 12, day: 11))!,
        note: nil, trainingConstraint: .full, isActive: true
    )
    let found = CalendarTripDetector.candidates(events, declared: [declared], dismissed: ["holiday"], today: today, calendar: paris)
    #expect(found.isEmpty)
}

@Test func aProposalFillsTheTripForm() {
    let proposal = CalendarTripCandidate(id: "e", title: "Séminaire", location: "Lyon", firstDay: day(10), lastDay: day(12))
    let draft = CalendarTripDetector.draft(proposal)
    #expect(draft.type == .travel)
    #expect(draft.title == "Séminaire")
    #expect(draft.location == "Lyon")
    #expect(draft.startDay == day(10) && draft.endDay == day(12))
}

// MARK: - The event's place in the trip's form

@Test(arguments: [
    ("Lyon", "Lyon"),
    ("Lyon, France", "Lyon"),
    ("Chamonix-Mont-Blanc", "Chamonix-Mont-Blanc"),
    ("Gare de Lyon\nPl. Louis-Armand, 75012 Paris, France", "Paris"),
    ("Hôtel Mercure, 12 rue de la République, 69002 Lyon, France", "Lyon"),
    ("  ", nil),
] as [(String, String?)])
func theTripTakesTheTownOfTheEventsPlace(place: String, town: String?) {
    #expect(CalendarTripDetector.town(inPlace: place) == town)
}

@Test(arguments: [
    ("Week-end à Lyon", "Lyon"),
    ("Vol pour Lisbonne", "Lisbonne"),
    ("Train Paris → Bordeaux", "Bordeaux"),
    ("Séminaire à Aix-en-Provence", "Aix-en-Provence"),
    ("Vacances à Saint-Jean-de-Luz", "Saint-Jean-de-Luz"),
    ("Séminaire équipe", nil),
    ("Vol AF 1234", nil),
] as [(String, String?)])
func aTitleNamingATownGivesIt(title: String, town: String?) {
    #expect(CalendarTripDetector.town(inTitle: title) == town)
}

@Test func thePlaceComesFromTheTextThenTheMapThenTheTitle() {
    func facts(location: String?, placeName: String?, title: String) -> CalendarEventFacts {
        CalendarEventFacts(id: "e", title: title, location: location, placeName: placeName, start: day(10), end: day(12),
                           isAllDay: false, isRecurring: false, isSharpit: false)
    }
    #expect(CalendarTripDetector.destination(of: facts(location: "Lyon", placeName: "Bordeaux", title: "Vol pour Nice")) == "Lyon")
    #expect(CalendarTripDetector.destination(of: facts(location: "", placeName: "Bordeaux", title: "Vol pour Nice")) == "Bordeaux")
    #expect(CalendarTripDetector.destination(of: facts(location: nil, placeName: nil, title: "Vol pour Nice")) == "Nice")
    #expect(CalendarTripDetector.destination(of: facts(location: nil, placeName: nil, title: "Séminaire équipe")) == nil)
}

@Test func addingAProposalOpensTheFormOnTheTown() throws {
    let found = CalendarTripDetector.candidates(
        [CalendarEventFacts(id: "e", title: "Séminaire", location: "Gare de Lyon\nPl. Louis-Armand, 75012 Paris, France",
                            start: day(10), end: day(12, 18), isAllDay: false, isRecurring: false, isSharpit: false)],
        declared: [], dismissed: [], today: day(4), calendar: paris
    )
    let proposal = try #require(found.first)
    #expect(CalendarTripDetector.draft(proposal).location == "Paris")
}
