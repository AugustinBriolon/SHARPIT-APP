import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Sharpit

// Plan and Today show the same object from two screens, so both map into one preview
// rather than each growing its own drawer.

@Test func aPlanSessionCarriesItsPrescriptionIntoThePreview() {
    let session = V1PlannedSessionItem(
        id: "ps-1",
        date: Date(timeIntervalSince1970: 1_789_000_000),
        title: "Seuil 40 min",
        type: "RUN",
        durationMin: 40,
        intensity: "seuil",
        notes: "3 x 10 min",
        rationale: "Construire la base aérobie."
    )

    let preview = PlannedSessionPreview(session: session)

    #expect(preview.sessionId == "ps-1")
    #expect(preview.title == "Seuil 40 min")
    #expect(preview.notes == "3 x 10 min")
    #expect(preview.rationale == "Construire la base aérobie.")
    #expect(preview.date == session.date)
    #expect(preview.metrics.contains { $0.label == "Durée" && $0.value == "40 min" })
    #expect(preview.metrics.contains { $0.label == "Intensité" && $0.value == "Seuil" })
}

@Test func aTodayCardCarriesItsPrescriptionIdNotItsLineId() {
    // A brick line is identified by its group; only `plannedSessionId` addresses the
    // session, and the drawer's coach tag depends on getting that right.
    let card = SessionCardModel(
        id: "brick-group",
        kind: .planned,
        title: "Brick · Vélo → Course",
        subtitle: "90 min",
        metrics: [V1TodayMetric(label: "Durée", value: "90", unit: "min")],
        sport: "Triathlon",
        priority: true,
        plannedSessionId: "ps-leg-1",
        rationale: "Enchaînement clé de la semaine."
    )

    let preview = PlannedSessionPreview(card: card)

    #expect(preview.sessionId == "ps-leg-1")
    #expect(preview.title == "Brick · Vélo → Course")
    #expect(preview.rationale == "Enchaînement clé de la semaine.")
    #expect(preview.metrics == [PlannedSessionMetric(label: "Durée", value: "90 min")])
}

@Test func aTodayCardWithoutAPrescriptionIdStillOpens() {
    // The drawer degrades: it shows what the line says and drops the coach button rather
    // than attaching a tag that names the wrong session.
    let card = SessionCardModel(
        id: "line-1",
        kind: .planned,
        title: "Séance",
        subtitle: nil,
        metrics: [],
        sport: "Course",
        priority: false,
        plannedSessionId: nil
    )

    #expect(PlannedSessionPreview(card: card).sessionId == nil)
}

@Test func aMetricWithoutAUnitIsNotPaddedWithASpace() {
    let card = SessionCardModel(
        id: "line-1",
        kind: .planned,
        title: "Séance",
        subtitle: nil,
        metrics: [V1TodayMetric(label: "Intensité", value: "Endurance", unit: "")],
        sport: "Course",
        priority: false,
        plannedSessionId: nil
    )

    #expect(PlannedSessionPreview(card: card).metrics.first?.value == "Endurance")
}

@Test func theFoldCarriesThePrescriptionIdFromTheWire() throws {
    let response = try JSONDecoder().decode(V1TodayResponse.self, from: fixtureData("full.json"))
    let fold = TodayFoldMapper.map(response)

    #expect(fold.sessions.first?.plannedSessionId == "ps-s1")
}

@Test func aPayloadWithoutThePrescriptionIdStillDecodes() throws {
    // Snapshots cached before the field existed must not fail to decode.
    var json = try #require(
        try JSONSerialization.jsonObject(with: fixtureData("full.json")) as? [String: Any]
    )
    var sessions = try #require(json["sessions"] as? [[String: Any]])
    sessions = sessions.map { session in
        var copy = session
        copy.removeValue(forKey: "plannedSessionId")
        return copy
    }
    json["sessions"] = sessions

    let response = try JSONDecoder().decode(
        V1TodayResponse.self,
        from: try JSONSerialization.data(withJSONObject: json)
    )

    #expect(response.sessions.first?.plannedSessionId == nil)
}

// MARK: - Breakdown fetched for Today's line

private func plannedItems() throws -> [V1PlannedSessionItem] {
    let json = """
    [
      { "id": "a", "date": "2026-09-21T00:00:00.000Z", "title": "Vélo", "type": "BIKE",
        "breakdown": { "steps": [], "derived": true, "warnings": [] } },
      { "id": "b", "date": "2026-09-21T00:00:00.000Z", "title": "Renfo", "type": "STRENGTH",
        "breakdown": { "steps": [{ "key": "s1", "label": "Squat", "detail": "4 × 8", "target": null, "repeat": 1, "notes": null }],
                       "derived": false, "warnings": [] } }
    ]
    """
    return try JSONDecoder().decode([V1PlannedSessionItem].self, from: Data(json.utf8))
}

/// Today's line carries no prescription; the drawer finds it among the day's sessions.
@Test func theBreakdownOfTodaysLineIsFoundAmongTheDaysSessions() throws {
    let sessions = try plannedItems()
    #expect(PlannedSessionPreview.breakdown(of: "b", in: sessions)?.steps.map(\.label) == ["Squat"])
    #expect(PlannedSessionPreview.breakdown(of: "a", in: sessions) == nil)
    #expect(PlannedSessionPreview.breakdown(of: "missing", in: sessions) == nil)
}

@Test func theWarmUpAndStretchesTravelFromTheBreakdownIntoThePreview() throws {
    let json = #"""
    {"steps":[],"derived":true,"warnings":[],"routines":{
      "warmup":{"moves":[{"name":"Montées de genoux","dose":"2 × 20 m","cue":null}],"minutes":1,"source":"library"},
      "cooldown":{"moves":[{"name":"Pigeon au sol","dose":"45 s par côté","cue":"Sans douleur"}],"minutes":1,"source":"coach"}
    }}
    """#
    let breakdown = try JSONDecoder().decode(V1PlannedSessionBreakdown.self, from: Data(json.utf8))
    #expect(breakdown.routines?.warmup.moves.map(\.name) == ["Montées de genoux"])
    #expect(breakdown.routines?.cooldown.moves.first?.cue == "Sans douleur")

    let older = try JSONDecoder().decode(
        V1PlannedSessionBreakdown.self, from: Data(#"{"steps":[],"derived":false,"warnings":[]}"#.utf8)
    )
    #expect(older.routines == nil)
}

@Test func aRoutineCarriesWhetherItIsOptionalAndWhatTheAthleteDidWithIt() throws {
    let json = #"""
    {"moves":[],"minutes":0,"source":"library","optional":true,"status":"SHORTENED"}
    """#
    let routine = try JSONDecoder().decode(V1SessionRoutine.self, from: Data(json.utf8))
    #expect(routine.routineStatus == .shortened)

    let newer = try JSONDecoder().decode(
        V1SessionRoutine.self,
        from: Data(#"{"moves":[],"minutes":0,"source":"library","status":"HALF"}"#.utf8)
    )
    #expect(newer.routineStatus == nil)
}

@Test func aRoutineStatusIsWrittenToItsOwnFieldAndCleared() {
    var fields = PlannedSessionFields()
    fields.setRoutineStatus(.done, for: .warmup)
    fields.setRoutineStatus(nil, for: .cooldown)
    #expect(fields["warmupStatus"] == .string("DONE"))
    #expect(fields["cooldownStatus"] == .null)
}

@Test func aGroupSentByTheServerIsDecoded() throws {
    let json = #"{ "key": "1-0", "label": "Bloc", "group": "1", "repeat": 5 }"#
    let step = try JSONDecoder().decode(V1PlannedSessionStep.self, from: Data(json.utf8))

    #expect(step.group == "1")
    #expect(step.repeatCount == 5)
}

@Test func aBrickPlateReadsItsChainAndEachLegsLength() {
    let card = SessionCardModel(
        id: "brick-group", kind: .planned, title: "Brick · Vélo → Course", subtitle: "1 h 20 · Sert Ironman Nice",
        metrics: [], sport: "Triathlon", priority: true, plannedSessionId: "bike",
        brickLegs: [
            V1TodayBrickLeg(id: "bike", type: "BIKE", title: "Vélo", durationMin: 60),
            V1TodayBrickLeg(id: "run", type: "RUN", title: "Course", durationMin: 20),
        ]
    )

    #expect(card.brickChain == "Vélo → Course")
}

/// A strength line from Résumé carries its exercises, so « Lancer la séance » shows as the
/// drawer opens rather than after a read of the plan.
@Test func aTodayStrengthLineCanBeFollowedAtOnce() throws {
    let json = """
    {
      "id": "ps-1", "kind": "planned", "title": "Muscu haut du corps", "subtitle": null,
      "metrics": [], "plannedSessionId": "ps-1",
      "strengthPrescription": { "version": 1, "sets": [{ "exercise": "Développé couché", "sets": 4, "reps": 8 }] }
    }
    """
    let session = try JSONDecoder().decode(V1TodaySession.self, from: Data(json.utf8))
    let card = SessionCardModel(
        id: session.id,
        kind: .planned,
        title: session.title,
        subtitle: session.subtitle,
        metrics: session.metrics,
        sport: "Musculation",
        priority: true,
        plannedSessionId: session.plannedSessionId,
        strengthPrescription: session.strengthPrescription
    )

    #expect(PlannedSessionPreview(card: card).canFollowOnPhone)
}

@Test func aTodayLineFromAnOlderServerStillDecodes() throws {
    let json = #"{ "id": "s1", "kind": "planned", "title": "Seuil", "subtitle": null, "metrics": [] }"#
    let session = try JSONDecoder().decode(V1TodaySession.self, from: Data(json.utf8))
    #expect(session.strengthPrescription == nil)
}

@Test func theAdapterCountsWhatItApplies() {
    #expect(PlanAdapterReadout.apply(1) == "Appliquer le changement")
    #expect(PlanAdapterReadout.apply(2) == "Appliquer les 2 changements")
}

@Test func aGeneratedWeekSaysItsTotalAndEachLine() {
    let week = [
        V1GeneratedSession(date: "2026-11-17", type: .run, intensity: "TEMPO", title: "Tempo", description: "", durationMin: 55, load: 68),
        V1GeneratedSession(date: "2026-11-19", type: .strength, intensity: "ENDURANCE", title: "Gainage", description: "", durationMin: 35, load: 0),
        V1GeneratedSession(date: "2026-11-20", type: .bike, intensity: "THRESHOLD", title: "Seuil", description: "", durationMin: 120, load: 85),
    ]
    #expect(GeneratedWeekReadout.detail(week[0]) == "55 min · charge 68")
    #expect(GeneratedWeekReadout.detail(week[1]) == "35 min")
    #expect(GeneratedWeekReadout.duration(120) == "2 h")
    #expect(GeneratedWeekReadout.add(1) == "Ajouter 1 séance")
    #expect(GeneratedWeekReadout.add(4) == "Ajouter 4 séances")
}

@MainActor @Test func aGeneratedWeekIsNamedByItsFirstDay() {
    let week = [
        V1GeneratedSession(date: "2026-11-19", type: .run, intensity: "TEMPO", title: "Tempo", description: "", durationMin: 55, load: 68),
        V1GeneratedSession(date: "2026-11-17", type: .run, intensity: "TEMPO", title: "Tempo", description: "", durationMin: 55, load: 68),
    ]
    #expect(GeneratedWeekReadout.title(week, locale: Locale(identifier: "fr_FR")) == "Semaine du 17 novembre")
    #expect(GeneratedWeekReadout.title([]) == nil)
}

/// The server sends the intensity as its enum (« THRESHOLD »); the drawer read it raw (seen 2026-11-30).
@Test func aSessionsIntensityIsNamedInTheAthletesWords() {
    let session = V1PlannedSessionItem(
        id: "ps-2", date: Date(timeIntervalSince1970: 1_789_000_000), title: "Test FTP",
        type: "BIKE", durationMin: 60, intensity: "THRESHOLD"
    )
    #expect(PlannedSessionPreview(session: session).metrics.contains { $0.label == "Intensité" && $0.value == "Seuil" })
}

/// A day of the threshold test's picker is « Mercredi 2 décembre », not « Mercredi 2 Décembre ».
@Test func aTestDayCapitalisesOnlyItsFirstLetter() throws {
    let day = try #require(ThresholdTestReadout.days().dropFirst(2).first)
    #expect(day.label.dropFirst() == day.label.dropFirst().lowercased())
}

@Test func aStepReadsItsKindAndLengthWhenSent() throws {
    let sent = Data(#"{"key":"0-0","label":"Bloc","detail":"8 min","target":null,"group":"0","repeat":1,"notes":null,"kind":"interval","seconds":480}"#.utf8)
    let step = try JSONDecoder().decode(V1PlannedSessionStep.self, from: sent)
    #expect(step.kind == "interval")
    #expect(step.seconds == 480)
    let older = try JSONDecoder().decode(V1PlannedSessionStep.self, from: Data(#"{"key":"0-0","label":"Bloc"}"#.utf8))
    #expect(older.kind == nil)
}

@Test func anEasyStepCarriesItsGuideAndAnOlderPayloadStillDecodes() throws {
    // Server ADR-191: a warm-up has no target, but a ceiling and a feel.
    let guided = try JSONDecoder().decode(V1PlannedSessionStep.self, from: Data("""
    {"key":"0-0","label":"Échauffement","detail":"15 min","target":null,"repeat":1,"notes":null,
     "kind":"warmup","seconds":900,"guideCeiling":"max 5:38/km","guideFeel":"RPE 2–4 · monte progressivement"}
    """.utf8))
    #expect(guided.guideCeiling == "max 5:38/km")
    #expect(guided.guideFeel == "RPE 2–4 · monte progressivement")

    let older = try JSONDecoder().decode(V1PlannedSessionStep.self, from: Data("""
    {"key":"0-0","label":"Échauffement","detail":"15 min","target":null,"repeat":1,"notes":null}
    """.utf8))
    #expect(older.guideCeiling == nil)
    #expect(older.guideFeel == nil)
}
