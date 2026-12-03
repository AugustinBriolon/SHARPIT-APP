import Foundation
import Testing
@testable import Sharpit

nonisolated private func checkIn(_ weekdays: [Int], once: Bool = false, moment: V1CoachCheckIn.Moment = .morning) -> V1CoachCheckIn {
    V1CoachCheckIn(id: "c1", instruction: "Mes jambes pour samedi ?", moment: moment, weekdays: weekdays, once: once, active: true, lastRunDay: nil)
}

private actor RecordingCheckIns: CoachCheckInServing {
    var refusesPro = false
    private(set) var paused: [(String, Bool)] = []
    init(refusesPro: Bool = false) { self.refusesPro = refusesPro }
    func checkIns(token: String) async throws -> [V1CoachCheckIn] { [checkIn([5])] }
    func create(_ draft: CoachCheckInDraft, token: String) async throws -> V1CoachCheckIn {
        if refusesPro { throw SharpitAPIError.proRequired }
        return V1CoachCheckIn(id: "c2", instruction: draft.instruction, moment: draft.moment, weekdays: draft.weekdays.sorted(), once: draft.once, active: true, lastRunDay: nil)
    }
    func setActive(id: String, active: Bool, token: String) async throws { paused.append((id, active)) }
    func delete(id: String, token: String) async throws {}
}

@Test func aCheckInSaysWhenItRuns() {
    #expect(CoachCheckInReadout.when(checkIn([5])) == "Le vendredi · le matin")
    #expect(CoachCheckInReadout.when(checkIn([], moment: .midday)) == "Tous les jours · à midi")
    #expect(CoachCheckInReadout.when(checkIn([1, 2, 3, 4, 5])) == "En semaine · le matin")
    #expect(CoachCheckInReadout.when(checkIn([5], once: true)) == "Une fois · le matin")
    #expect(CoachCheckInReadout.when(checkIn([1, 5])) == "Le lundi et vendredi · le matin")
}

/// The point being written reads as it will once kept: no day chosen is every day.
@Test func aPointBeingWrittenSaysWhenItWillRun() {
    var draft = CoachCheckInDraft()
    #expect(CoachCheckInReadout.when(draft) == "Tous les jours · le matin")
    draft.weekdays = [4, 1]
    draft.moment = .midday
    #expect(CoachCheckInReadout.when(draft) == "Le lundi et jeudi · à midi")
    draft.once = true
    #expect(CoachCheckInReadout.when(draft) == "Une fois · à midi")
    #expect(CoachCheckInReadout.days([1, 2, 3, 4, 5]) == "En semaine")
}

@Test func aCheckInDecodesAsTheWebSendsIt() throws {
    let json = #"{"id":"c1","instruction":"Mes jambes ?","moment":"MIDDAY","weekdays":[5],"once":false,"active":true,"lastRunDay":null}"#
    let decoded = try JSONDecoder().decode(V1CoachCheckIn.self, from: Data(json.utf8))
    #expect(decoded.moment == .midday)
    #expect(decoded.weekdays == [5])
}

@MainActor
@Test func checkInsLoadPauseAndAskForPro() async {
    let client = RecordingCheckIns()
    let store = CoachCheckInsStore(client: client, tokenProvider: { "t" })
    await store.load()
    #expect(store.checkIns.map(\.id) == ["c1"])
    await store.setActive(store.checkIns[0], false)
    #expect(store.checkIns[0].active == false)
    #expect(await client.paused.map(\.1) == [false])

    var draft = CoachCheckInDraft()
    draft.instruction = "Fais le point sur ma semaine"
    #expect(await store.create(draft) == nil)
    #expect(store.checkIns.count == 2)

    let refusing = CoachCheckInsStore(client: RecordingCheckIns(refusesPro: true), tokenProvider: { "t" })
    #expect(await refusing.create(draft) != nil)
    #expect(refusing.needsPro)
}
