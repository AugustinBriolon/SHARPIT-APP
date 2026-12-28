import Foundation
import Testing
@testable import Sharpit

private func done(_ id: String, minutes: Int, load: Double) -> PlanEntry {
    let json = #"{"id":"\#(id)","type":"RUN","date":"2026-11-10T08:00:00Z","duration":\#(minutes * 60),"load":\#(load)}"#
    let activity = try! JSONDecoder().decode(V1ActivityListItem.self, from: Data(json.utf8))
    return .executed(PlanExecutedEntry(activity: activity, plannedTitle: nil, complianceScore: nil))
}

private func session(_ id: String, minutes: Int?, load: Double?) -> V1PlannedSessionItem {
    V1PlannedSessionItem(id: id, date: Date(), type: "RUN", durationMin: minutes, load: load)
}

@Test func aWeekCountsWhatWasDoneOverWhatItHolds() {
    let totals = PlanWeekTotals([
        done("a", minutes: 60, load: 50),
        done("b", minutes: 40, load: 30),
        .planned(session("p", minutes: 90, load: 80)),
        .missed(session("m", minutes: 50, load: 40)),
    ])

    #expect(totals.doneSessions == 2)
    #expect(totals.totalSessions == 4)
    #expect(totals.missedSessions == 1)
    #expect(totals.doneMinutes == 100)
    #expect(totals.totalMinutes == 240)
    #expect(totals.doneLoad == 80)
    #expect(totals.totalLoad == 200)
    #expect(totals.sessionsFraction == 0.5)
    #expect(totals.loadFraction == 0.4)
}

@Test func aBrickIsOneSessionOfItsWholeLength() {
    let brick = PlanBrick(
        id: "b",
        legs: [session("l1", minutes: 100, load: 60), session("l2", minutes: 60, load: 40)],
        isMissed: false
    )
    let totals = PlanWeekTotals([.brick(brick)])

    #expect(totals.totalSessions == 1)
    #expect(totals.doneSessions == 0)
    #expect(totals.totalMinutes == 160)
    #expect(totals.totalLoad == 100)
}

@Test func anEmptyWeekDrawsNoArc() {
    let totals = PlanWeekTotals([])
    #expect(totals.sessionsFraction == nil)
    #expect(totals.volumeFraction == nil)
    #expect(totals.loadFraction == nil)
}

@Test func aWeekWithoutPrescribedLoadHasNoLoadRing() {
    let totals = PlanWeekTotals([.planned(session("p", minutes: 45, load: nil))])
    #expect(totals.loadFraction == nil)
    #expect(totals.volumeFraction == 0)
}

@Test func aVolumeReadsInHoursAndMinutes() {
    #expect(PlanWeekTotals.duration(minutes: 400) == "6 h 40")
    #expect(PlanWeekTotals.duration(minutes: 45) == "45 min")
    #expect(PlanWeekTotals.duration(minutes: 120) == "2 h")
    #expect(PlanWeekTotals.duration(minutes: 65) == "1 h 05")
}
