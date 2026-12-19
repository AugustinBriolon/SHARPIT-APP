import Foundation
import Testing
@testable import Sharpit

private nonisolated let zonesJSON = """
{
  "apiVersion": 1,
  "bodyParts": ["Genou", "Ischio", "Épaule"],
  "zones": [
    {
      "id": "n1", "title": "Nerf sciatique", "category": "PAIN", "categoryLabel": "Douleur",
      "bodyPart": "Ischio", "bodyPartRecognized": true, "side": "LEFT", "sideLabel": "Gauche",
      "status": "ACTIVE", "statusLabel": "Active", "severity": 0, "functionalImpact": null,
      "functionalImpactLabel": null, "description": null, "affectsTraining": true,
      "startDate": "2026-01-01T00:00:00.000Z", "resolvedAt": null,
      "strategy": "progressive", "strategyLabel": "Reprise progressive",
      "strategyDetail": "Elle peut être sollicitée.", "resolutionSuggested": true,
      "recurrenceCount": 1, "followUpQuestion": null, "upcomingSessionsLoading": 0,
      "timeline": [
        { "id": "c3", "date": "2026-10-03T00:00:00.000Z", "kind": "reading", "label": "Douleur 0/10",
          "severity": 0, "functionalImpact": "NONE", "comment": null },
        { "id": "c2", "date": "2026-09-20T00:00:00.000Z", "kind": "status", "label": "Rechute",
          "severity": null, "functionalImpact": null, "comment": null },
        { "id": "c1", "date": "2026-09-01T00:00:00.000Z", "kind": "reading", "label": "Douleur 3/10",
          "severity": 3, "functionalImpact": null, "comment": "Après la sortie longue" }
      ]
    },
    {
      "id": "n2", "title": "Épaules enroulées", "category": "POSTURE", "categoryLabel": "Posture",
      "bodyPart": "Épaule", "side": "BILATERAL", "sideLabel": "Bilatéral", "status": "ACTIVE",
      "statusLabel": "Active", "severity": 5, "affectsTraining": true,
      "startDate": "2026-09-01T00:00:00.000Z", "strategy": "correct", "strategyLabel": "À corriger",
      "strategyDetail": "Le renfo la travaille.", "timeline": []
    },
    {
      "id": "n3", "title": "Tendinite", "category": "INJURY", "categoryLabel": "Blessure",
      "bodyPart": "Achille", "side": "NA", "sideLabel": null, "status": "RESOLVED",
      "statusLabel": "Résolue", "severity": 0, "affectsTraining": true,
      "startDate": "2026-03-01T00:00:00.000Z", "resolvedAt": "2026-04-01T00:00:00.000Z",
      "strategy": "something_new", "strategyLabel": "?", "strategyDetail": "?", "timeline": []
    },
    { "id": "broken" }
  ]
}
"""

private nonisolated func decodedZones() throws -> V1SensitiveZones {
    try JSONDecoder().decode(V1SensitiveZones.self, from: Data(zonesJSON.utf8))
}

@Suite struct SensitiveZonesDecodingTests {
    @Test func readsZonesAndDropsWhatItCannot() throws {
        let zones = try decodedZones()
        #expect(zones.zones.map(\.id) == ["n1", "n2", "n3"])
        #expect(zones.open.map(\.id) == ["n1", "n2"])
        #expect(zones.resolved.map(\.id) == ["n3"])
        // What the coach's memory lists: the open pain, neither the posture nor the healed injury.
        #expect(zones.openPains.map(\.id) == ["n1"])
        #expect(zones.bodyParts == ["Genou", "Ischio", "Épaule"])
    }

    @Test func readsTheFollowUpState() throws {
        let sciatica = try #require(try decodedZones().zones.first)
        #expect(sciatica.strategy == .progressive)
        #expect(sciatica.resolutionSuggested)
        #expect(sciatica.recurrenceCount == 1)
        #expect(sciatica.place == "Ischio · Gauche")
        #expect(sciatica.timeline.map(\.kind) == [.reading, .status, .reading])
        // Oldest first, readings only, for the curve.
        #expect(sciatica.readings.map(\.severity) == [3, 0])
    }

    @Test func toleratesMissingFieldsAndUnknownStrategies() throws {
        let zones = try decodedZones().zones
        #expect(zones[1].bodyPartRecognized)
        #expect(zones[1].resolutionSuggested == false)
        #expect(zones[2].strategy == .none)
        #expect(zones[2].resolvedAt != nil)
        #expect(zones[2].place == "Achille")
    }
}

@Suite struct SensitiveZoneDraftTests {
    @Test func namesTheZoneWhenTheAthleteDoesNot() {
        var draft = SensitiveZoneDraft()
        #expect(!draft.isComplete)
        draft.bodyPart = "Genou"
        draft.category = "PAIN"
        draft.severity = 3
        #expect(draft.isComplete)
        #expect(draft.resolvedTitle == "Douleur · Genou")
        draft.title = "  Tendinite rotulienne "
        #expect(draft.createInput.title == "Tendinite rotulienne")
    }

    @Test func theSideIsAskedOnlyOffTheBody() {
        var draft = SensitiveZoneDraft()
        draft.bodyPart = "Genou"
        draft.side = "LEFT"
        #expect(!draft.asksForSide)

        draft.bodyPart = nil
        draft.customBodyPart = "Plexus"
        draft.side = "NA"
        #expect(draft.asksForSide)
    }

    /// One page (ADR 0077): a new report has « Douleur » chosen, so a pain on the map is sent
    /// after a spot and a level — and the sheet says what is still missing, in order.
    @Test func aNewReportNeedsOnlyThePlaceAndTheLevel() {
        var draft = SensitiveZoneDraft.newReport()
        #expect(draft.gaps == [.place, .level])
        draft.bodyPart = "Genou"
        draft.side = "LEFT"
        #expect(draft.gaps == [.level])
        #expect(draft.reportLine == "Genou gauche")
        draft.severity = 4
        #expect(draft.isComplete)
        #expect(draft.reportLine == "Genou gauche · 4/10")
        #expect(draft.createInput.category == "PAIN")
    }

    @Test func aBlankDraftAsksWhatItIsToo() {
        var draft = SensitiveZoneDraft()
        draft.bodyPart = "Épaule"
        draft.severity = 0
        #expect(draft.gaps == [.kind])
    }

    @Test func keepsAFreeTextRegion() {
        var draft = SensitiveZoneDraft()
        draft.customBodyPart = " Plexus "
        #expect(draft.createInput.bodyPart == "Plexus")
    }

    /// The server refuses longer text (SHARPIT ADR-089), so the fields stop at its limits.
    @Test func stopsTextAtTheServersLimits() {
        var draft = SensitiveZoneDraft()
        draft.title = String(repeating: "a", count: 500)
        draft.customBodyPart = String(repeating: "b", count: 500)
        draft.description = String(repeating: "c", count: 5_000)
        #expect(draft.title.count == 120)
        #expect(draft.customBodyPart.count == 80)
        #expect(draft.description.count == 2_000)

        var checkin = ZoneCheckinDraft()
        checkin.comment = String(repeating: "d", count: 1_500)
        #expect(checkin.comment.count == 1_000)
    }

    /// JavaScript counts an emoji as two units: a clamp never leaves a server-side overflow.
    @Test func countsLimitsInUTF16Units() {
        let clamped = PhysicalNoteLimits.clamp(String(repeating: "🦵", count: 100), to: 120)
        #expect(clamped.utf16.count == 120)
        #expect(clamped.count == 60)
    }

    @Test func patchesOnlyWhatChanged() throws {
        let zone = try #require(try decodedZones().zones.first)
        var draft = SensitiveZoneDraft(zone: zone, offered: ["Ischio"])
        #expect(draft.bodyPart == "Ischio")
        #expect(draft.patch(from: zone) == PhysicalNotePatch())
        draft.severity = 2
        draft.functionalImpact = "MILD"
        #expect(draft.patch(from: zone) == PhysicalNotePatch(severity: 2, functionalImpact: "MILD"))
    }

    @Test func aCheckInNeedsAReading() {
        var draft = ZoneCheckinDraft()
        #expect(draft.input == nil)
        draft.severity = 0
        draft.comment = "  "
        #expect(draft.input == PhysicalCheckinInput(severity: 0, functionalImpact: nil, comment: nil))
    }

    @Test func offersTheStatusChangesThatMakeSense() {
        #expect(ZoneStatusAction.available(for: "ACTIVE") == [.monitor, .resolve])
        #expect(ZoneStatusAction.available(for: "MONITORING") == [.resume, .resolve])
        #expect(ZoneStatusAction.available(for: "RESOLVED").isEmpty)
    }
}

@Suite struct SensitiveZoneReadoutTests {
    @Test func summarisesWhatTheOpenZonesDoToThePlan() throws {
        let zones = try decodedZones().zones
        #expect(SensitiveZoneReadout.summary(zones) == "1 en reprise · 1 à corriger")
        #expect(SensitiveZoneReadout.summary([zones[2]]) == nil)
    }

    @Test func asksToCloseASilentZoneFirst() throws {
        let zones = try decodedZones().zones
        #expect(SensitiveZoneReadout.prompt(zones) == "« Nerf sciatique » ne fait plus mal : c'est résolu ?")
        #expect(SensitiveZoneReadout.prompt([zones[1]]) == nil)
    }

    @MainActor @Test func theListSaysHowManyAreOpenAndWhereEachStands() throws {
        let zones = try decodedZones().zones
        #expect(SensitiveZoneReadout.count(open: 2, resolved: 1) == "2 ouvertes · 1 résolue")
        #expect(SensitiveZoneReadout.count(open: 1, resolved: 0) == "1 ouverte")
        #expect(SensitiveZoneReadout.count(open: 0, resolved: 0) == "Aucune zone déclarée")
        #expect(SensitiveZoneReadout.levels(zones[0].readings) == [3, 0])
        #expect(SensitiveZoneReadout.standing(zones[0]) == "gêne 0 / 10 · en baisse")
        // One reading or none: no trend to claim, the place instead.
        #expect(SensitiveZoneReadout.standing(zones[1]) == "gêne 5 / 10 · Épaule · Bilatéral")
        #expect(SensitiveZoneReadout.resolved(zones[2].resolvedAt, locale: Locale(identifier: "fr_FR")) == "résolue en avril")
        #expect(SensitiveZoneReadout.resolved(nil) == "résolue")
    }

    @Test func wordsCounts() {
        #expect(SensitiveZoneReadout.upcoming(0) == nil)
        #expect(SensitiveZoneReadout.upcoming(2) == "2 séances à venir la sollicitent")
        #expect(SensitiveZoneReadout.relapses(1) == "1 rechute")
        #expect(SensitiveZoneReadout.severity(nil) == "—")
    }
}

private actor ZoneClient: SensitiveZoneServing {
    private(set) var reads = 0
    private(set) var patches: [(String, PhysicalNotePatch)] = []
    private(set) var checkins: [PhysicalCheckinInput] = []
    private(set) var created: [CreatePhysicalNoteInput] = []
    private(set) var deleted: [String] = []
    private let refusal: SharpitAPIError?

    init(refusal: SharpitAPIError? = nil) { self.refusal = refusal }

    func sensitiveZonesData(token _: String) async throws -> Data {
        reads += 1
        return Data(zonesJSON.utf8)
    }

    func updateNote(id: String, patch: PhysicalNotePatch, token _: String) async throws {
        if let refusal { throw refusal }
        patches.append((id, patch))
    }

    func addCheckin(noteId _: String, input: PhysicalCheckinInput, token _: String) async throws {
        checkins.append(input)
    }

    func createNote(_ input: CreatePhysicalNoteInput, token _: String) async throws {
        created.append(input)
    }

    func deleteNote(id: String, token _: String) async throws {
        if let refusal { throw refusal }
        deleted.append(id)
    }
}

@MainActor
@Suite struct SensitiveZonesStoreTests {
    @Test func resolvingSendsTheStatusThenReadsTheZonesAgain() async throws {
        let client = ZoneClient()
        let store = SensitiveZonesStore(client: client, tokenProvider: { "t" })
        await store.load()
        let zone = try #require(store.zone("n1"))

        #expect(await store.setStatus(zone, to: "RESOLVED"))
        let patches = await client.patches
        #expect(patches.first?.0 == "n1")
        #expect(patches.first?.1 == PhysicalNotePatch(status: "RESOLVED"))
        #expect(await client.reads == 2)
    }

    @Test func aCheckInAndADeclarationGoOut() async throws {
        let client = ZoneClient()
        let store = SensitiveZonesStore(client: client, tokenProvider: { "t" })
        await store.load()
        let zone = try #require(store.zone("n2"))
        var checkin = ZoneCheckinDraft()
        checkin.severity = 4
        #expect(await store.checkin(zone, checkin))
        var draft = SensitiveZoneDraft()
        draft.bodyPart = "Genou"
        #expect(await store.declare(draft))
        #expect(await client.checkins.map(\.severity) == [4])
        #expect(await client.created.map(\.bodyPart) == ["Genou"])
    }

    @Test func anEditWithNothingChangedSendsNothing() async throws {
        let client = ZoneClient()
        let store = SensitiveZonesStore(client: client, tokenProvider: { "t" })
        await store.load()
        let zone = try #require(store.zone("n1"))
        #expect(await store.update(zone, with: SensitiveZoneDraft(zone: zone, offered: ["Ischio"])))
        #expect(await client.patches.isEmpty)
    }

    @Test func aRefusedStatusComesBackAndSaysSo() async throws {
        let store = SensitiveZonesStore(client: ZoneClient(refusal: .badRequest), tokenProvider: { "t" })
        await store.load()
        let zone = try #require(store.zone("n1"))
        #expect(await store.setStatus(zone, to: "RESOLVED") == false)
        #expect(store.zone("n1")?.status == zone.status)
        #expect(store.saveError == "Statut non enregistré.")
    }

    @Test func aLostSessionSaysSo() async throws {
        let store = SensitiveZonesStore(client: ZoneClient(refusal: .unauthorized), tokenProvider: { "t" })
        await store.load()
        let zone = try #require(store.zone("n1"))
        #expect(await store.setStatus(zone, to: "MONITORING") == false)
        #expect(store.phase == .unauthorized)
    }
}

/// SHARPIT ADR-214, iOS ADR 0078: when a pain was felt, the session it follows, and the zone pages.
@Suite struct ZoneMomentTests {
    private let run = V1ZoneSession(id: "a1", kind: .activity, title: "Seuil 40 min", type: "RUN", date: Date(timeIntervalSince1970: 1_800_000_000))
    private let planned = V1ZoneSession(id: "p1", kind: .planned, title: "Footing", type: "RUN", date: Date(timeIntervalSince1970: 1_800_090_000))

    @Test func aPainAfterASessionTiesTheLatestOneAndAMorningLetsItGo() {
        var draft = ZoneCheckinDraft(severity: 3)
        draft.pick(.after, recent: [run, planned])
        #expect(draft.session == run)
        draft.pick(.waking, recent: [run, planned])
        #expect(draft.session == nil)
    }

    @Test func aChosenSessionIsKeptWhenTheMomentChangesBetweenDuringAndAfter() {
        var draft = ZoneCheckinDraft(severity: 3)
        draft.session = planned
        draft.pick(.during, recent: [run, planned])
        #expect(draft.session == planned)
    }

    @Test func theReadingSaysItsMomentAndItsSessionByKind() throws {
        var draft = ZoneCheckinDraft(severity: 4, moment: .after, session: run)
        var input = try #require(draft.input)
        #expect(input.moment == "AFTER")
        #expect(input.activityId == "a1")
        #expect(input.plannedSessionId == nil)
        draft.session = planned
        input = try #require(draft.input)
        #expect(input.activityId == nil)
        #expect(input.plannedSessionId == "p1")
    }

    @Test func aReadingWithNoMomentLeavesTheKeysOut() throws {
        let input = try #require(ZoneCheckinDraft(severity: 2).input)
        let json = String(decoding: try JSONEncoder().encode(input), as: UTF8.self)
        #expect(!json.contains("moment"))
        #expect(!json.contains("activityId"))
    }

    @Test func decodesTheMomentsTheAlarmAndTheRecentSessions() throws {
        let json = """
        { "zones": [ { "id": "z", "title": "Genou gauche", "category": "PAIN", "categoryLabel": "Douleur",
            "status": "ACTIVE", "statusLabel": "Active", "strategy": "protect", "strategyLabel": "À protéger",
            "strategyDetail": "", "alarm": "overnight-rise", "overnight": "rose",
            "timeline": [ { "id": "r", "date": "2026-12-19T06:40:00.000Z", "kind": "reading", "label": "5/10",
              "severity": 5, "moment": "WAKING", "sessionTitle": "Seuil 40 min" } ] } ],
          "bodyParts": [], "recentSessions": [ { "id": "a1", "kind": "activity", "title": "Seuil 40 min",
            "type": "RUN", "date": "2026-12-18T17:30:00.000Z" } ] }
        """
        let zones = try JSONDecoder().decode(V1SensitiveZones.self, from: Data(json.utf8))
        let zone = try #require(zones.zones.first)
        #expect(zone.alarm == "overnight-rise")
        #expect(zone.timeline.first?.moment == "WAKING")
        #expect(zone.timeline.first?.sessionTitle == "Seuil 40 min")
        #expect(zones.recentSessions.map(\.id) == ["a1"])
        #expect(ZoneAlarmReadout.sentence(zone.alarm) != nil)
    }

    @Test func theTrendReadsTheLastTwoWeeks() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func reading(_ daysAgo: Double, _ severity: Int) throws -> V1ZoneTimelineEntry {
            let date = ISO8601DateFormatter().string(from: now.addingTimeInterval(-daysAgo * 86_400))
            let json = #"{"id":"\#(daysAgo)","date":"\#(date)","kind":"reading","label":"","severity":\#(severity)}"#
            return try JSONDecoder().decode(V1ZoneTimelineEntry.self, from: Data(json.utf8))
        }
        let trend = try #require(ZoneTrendReadout.trend([try reading(30, 9), try reading(12, 5), try reading(1, 2)], now: now))
        #expect(trend.direction == .down)
        #expect(trend.from == 5)
        #expect(trend.to == 2)
        #expect(ZoneTrendReadout.trend([try reading(3, 2)], now: now) == nil)
    }

    @Test func aPlaceIsFoundWithoutItsAccents() {
        #expect(SensitiveZonePlaceSearch.normalize(" ÉPAULE ") == "epaule")
        #expect(SensitiveZonePlaceSearch.normalize("Mâchoire").contains("mach"))
    }
}

@MainActor
@Suite struct SensitiveZoneDeletionTests {
    @Test func aDeletedZoneLeavesThePageAndTheWebIsTold() async throws {
        let client = ZoneClient()
        let store = SensitiveZonesStore(client: client, tokenProvider: { "t" })
        await store.load()
        let zone = try #require(store.zone("n1"))
        #expect(await store.delete(zone))
        #expect(await client.deleted == ["n1"])
    }

    @Test func aRefusedDeletionPutsTheZoneBackAndSaysSo() async throws {
        let store = SensitiveZonesStore(client: ZoneClient(refusal: .badRequest), tokenProvider: { "t" })
        await store.load()
        let zone = try #require(store.zone("n1"))
        #expect(await store.delete(zone) == false)
        #expect(store.zone("n1") != nil)
        #expect(store.saveError != nil)
    }
}
