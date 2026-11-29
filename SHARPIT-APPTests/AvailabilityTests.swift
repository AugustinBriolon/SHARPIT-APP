import Foundation
import Testing
@testable import Sharpit

/// The structured week (SHARPIT ADR-152): it travels whole, survives the onboarding, reads plainly.
private func athleteWeek() -> V1TrainingAvailability {
    var week = V1TrainingAvailability(availableWeekdays: [1, 2, 4, 6, 0])
    week.earliestStart = "07:30"
    week.latestEnd = "20:00"
    week.setDayPlan(V1DayPlan(slots: [V1TimeWindow(start: "12:00", end: "14:00")], length: .long), for: 1)
    week.setDayPlan(V1DayPlan(sports: ["RUN"]), for: 6)
    week.minHoursBetweenSessions = 4
    week.gymAccess = true
    week.minGymStrengthPerWeek = 1
    return week
}

@Test func theStructuredWeekTravelsWholeInThePatch() throws {
    var patch = AthleteProfilePatch()
    patch.setTrainingAvailability(athleteWeek())
    guard case .object(let sent)? = patch.fields["trainingAvailability"] else {
        Issue.record("no availability sent")
        return
    }
    #expect(sent["earliestStart"] == .string("07:30"))
    #expect(sent["latestEnd"] == .string("20:00"))
    #expect(sent["minHoursBetweenSessions"] == .number(4))
    #expect(sent["gymAccess"] == .bool(true))
    #expect(sent["minGymStrengthPerWeek"] == .number(1))
    guard case .object(let days)? = sent["days"], case .object(let monday)? = days["1"] else {
        Issue.record("no days sent")
        return
    }
    #expect(monday["length"] == .string("long"))
    #expect(monday["slots"] == .array([.object(["start": .string("12:00"), "end": .string("14:00")])]))

    let data = try JSONEncoder().encode(JSONValue.object(sent))
    #expect(try JSONDecoder().decode(V1TrainingAvailability.self, from: data) == athleteWeek())
}

@Test func anEmptiedDayLeavesTheWeek() {
    var week = athleteWeek()
    week.setDayPlan(V1DayPlan(), for: 6)
    #expect(week.dayPlan(6) == nil)
    week.setDayPlan(nil, for: 1)
    #expect(week.days == nil)
}

@Test func aDayReadsInWords() {
    let monday = V1DayPlan(slots: [V1TimeWindow(start: "12:00", end: "14:00")], length: .long, sports: ["BIKE"])
    #expect(AvailabilityReadout.daySummary(monday, isFree: true) == "Séances longues · 12:00–14:00 · Vélo")
    #expect(AvailabilityReadout.daySummary(nil, isFree: true) == "Libre")
    #expect(AvailabilityReadout.daySummary(nil, isFree: false) == "Pas de préférence")
    #expect(AvailabilityReadout.clock(AvailabilityReadout.date("07:30")) == "07:30")
}
