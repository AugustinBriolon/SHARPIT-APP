import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Sharpit

/// The structured week (SHARPIT ADR-152): it travels whole, survives the onboarding, reads plainly.
private func athleteWeek() -> V1TrainingAvailability {
    var week = V1TrainingAvailability(availableWeekdays: [1, 2, 4, 6, 0])
    week.earliestStart = "07:30"
    week.latestEnd = "20:00"
    week.setDayPlan(V1DayPlan(slots: [V1TimeWindow(start: "12:00", end: "14:00")], length: .long), for: 1)
    week.setDayPlan(V1DayPlan(sports: ["RUN"]), for: 6)
    week.minHoursBetweenSessions = 4
    week.sprints = .hills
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
    #expect(sent["sprints"] == .string("hills"))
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
    #expect(AvailabilityReadout.gapLabel(0) == "Libre")
    #expect(AvailabilityReadout.gapLabel(4) == "4 h")
}

/// 2026-11-29: a filter with nothing in it says so — and that nothing tired is good news.
@Test func anEmptyFreshnessFilterSaysAllIsWell() {
    #expect(MuscleFreshnessReadout.empty(.exhausted, hasMuscles: true).title == "Aucun muscle épuisé")
    #expect(MuscleFreshnessReadout.empty(.exhausted, hasMuscles: true).detail?.hasPrefix("Tout va bien") == true)
    #expect(MuscleFreshnessReadout.empty(.all, hasMuscles: false).title == "Rien à lire pour l'instant")
    #expect(AvailabilityReadout.gapDetail(nil).contains("brick"))
    #expect(AvailabilityReadout.gapDetail(4).hasPrefix("Au moins 4 h"))
}

/// 2026-12-26: a slot taken away crashed the app on the athlete's iPhone. The row that left read a slot that was gone.
@MainActor
@Test func aSlotTakenAwayLeavesThePageStanding() async throws {
    let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let store = SteelMeStore(services: SteelMeDemo.services(), tokenProvider: { "demo" }, modelContext: nil)
    await store.profile.load()
    func hold(_ slots: [V1TimeWindow]) {
        var week = store.athlete.trainingAvailability ?? V1TrainingAvailability()
        week.open(1, true)
        week.setDayPlan(V1DayPlan(slots: slots.isEmpty ? nil : slots), for: 1)
        withAnimation(.snappy) { store.slide { $0.setTrainingAvailability(week) } }
    }
    let noon = V1TimeWindow(start: "12:00", end: "14:00"), evening = V1TimeWindow(start: "18:00", end: "20:00")
    hold([noon, evening])
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(rootView: SteelFreeDay(store: store, day: 1))
    window.isHidden = false
    defer { window.isHidden = true }
    for left in [[noon, evening], [noon], [], [noon, evening], []] {
        hold(left)
        try await Task.sleep(for: .milliseconds(500))
        #expect(store.athlete.trainingAvailability?.dayPlan(1)?.windows.count ?? 0 == left.count)
    }
}
