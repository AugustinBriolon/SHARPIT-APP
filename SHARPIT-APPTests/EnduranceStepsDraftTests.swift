import Foundation
import Testing
@testable import Sharpit

/// A coach's 15 min warm-up, 5 × (3 min at threshold, 90 s easy), 10 min cool-down, with what the
/// page does not edit: a target, a note, the pool length key.
private func coachPrescription() -> JSONValue {
    let target: JSONValue = .object(["metric": .string("pace"), "pctMin": .number(98), "pctMax": .number(102)])
    func step(_ kind: String, seconds: Double, target: JSONValue = .object(["metric": .string("none")]), notes: String? = nil) -> JSONValue {
        var object: [String: JSONValue] = [
            "kind": .string(kind),
            "duration": .object(["type": .string("time"), "seconds": .number(seconds)]),
            "target": target,
        ]
        if let notes { object["notes"] = .string(notes) }
        return .object(object)
    }
    return .object([
        "version": .number(1),
        "sport": .string("RUN"),
        "poolLengthM": .null,
        "blocks": .array([
            .object(["kind": .string("step"), "step": step("warmup", seconds: 900)]),
            .object(["kind": .string("repeat"), "iterations": .number(5), "steps": .array([
                step("interval", seconds: 180, target: target, notes: "Relâché"),
                step("recovery", seconds: 90),
            ])]),
            .object(["kind": .string("step"), "step": step("cooldown", seconds: 600)]),
        ]),
    ])
}

@Suite struct EnduranceStepsDraftTests {
    @Test func aPrescriptionReadAndWrittenUnchangedIsTheSame() throws {
        let draft = try #require(EnduranceStepsDraft(json: coachPrescription()))
        #expect(draft.json == coachPrescription())
    }

    @Test func eachStepTakesTheBreakdownsTargetInOrder() throws {
        let read = [
            V1PlannedSessionStep(key: "0", label: "Échauffement"),
            V1PlannedSessionStep(key: "1-0", label: "Bloc", target: "4:05 – 4:20 /km", group: "1", repeatCount: 5),
            V1PlannedSessionStep(key: "1-1", label: "Récup", group: "1", repeatCount: 5),
        ]
        let draft = try #require(EnduranceStepsDraft(json: coachPrescription(), breakdown: read))
        guard case .repeated(_, let iterations, let steps) = draft.blocks[1] else { Issue.record("no repeat"); return }
        #expect(iterations == 5)
        #expect(steps[0].targetText == "4:05 – 4:20 /km")
        #expect(steps[0].displayName == "Bloc")
        #expect(draft.blocks.last.map { if case .step(let step) = $0 { step.displayName } else { "" } } == "Retour au calme")
        #expect(steps[0].lengthText == "3 min")
        #expect(steps[1].lengthText == "90 s")
    }

    @Test func aRepeatsCountChangesAndKeepsWhatThePageDoesNotEdit() throws {
        var draft = try #require(EnduranceStepsDraft(json: coachPrescription()))
        draft.setIterations(8, ofBlock: draft.blocks[1].id)
        let repeated = draft.json?["blocks"]?.array?[1]
        #expect(repeated?["iterations"]?.number == 8)
        let interval = repeated?["steps"]?.array?[0]
        #expect(interval?["target"]?["pctMin"]?.number == 98)
        #expect(interval?["notes"]?.string == "Relâché")
    }

    @Test func aRepeatStaysWithinGarminsLimits() throws {
        var draft = try #require(EnduranceStepsDraft(json: coachPrescription()))
        let id = draft.blocks[1].id
        draft.setIterations(0, ofBlock: id)
        #expect(draft.json?["blocks"]?.array?[1]["iterations"]?.number == 1)
        draft.setIterations(99, ofBlock: id)
        #expect(draft.json?["blocks"]?.array?[1]["iterations"]?.number == 30)
    }

    @Test func aStepTakenOutOfARepeatLeavesTheRestAndTheLastTakesTheRepeat() throws {
        var draft = try #require(EnduranceStepsDraft(json: coachPrescription()))
        guard case .repeated(_, _, let steps) = draft.blocks[1] else { return }
        draft.remove(stepId: steps[1].id)
        #expect(draft.blocks.count == 3)
        draft.remove(stepId: steps[0].id)
        #expect(draft.blocks.count == 2)
    }

    @Test func everyStepGoneClearsThePrescription() throws {
        var draft = try #require(EnduranceStepsDraft.empty(for: .run))
        let step = EnduranceStepDraft(kind: .interval, length: .time(seconds: 300))
        draft.append(step)
        #expect(draft.json?["blocks"]?.array?.count == 1)
        draft.remove(stepId: step.id)
        #expect(draft.json == nil)
    }

    @Test func aNewStepCarriesNoTargetTheServerCouldRefuse() throws {
        var draft = try #require(EnduranceStepsDraft.empty(for: .bike))
        draft.append(EnduranceStepDraft(kind: .interval, length: .distance(meters: 400)))
        let step = draft.json?["blocks"]?.array?[0]["step"]
        #expect(step?["target"]?["metric"]?.string == "none")
        #expect(step?["duration"]?["meters"]?.number == 400)
        #expect(draft.json?["sport"]?.string == "BIKE")
        #expect(draft.json?["version"]?.number == 1)
    }

    @Test func onlyRunRideAndSwimTakeSteps() {
        #expect(EnduranceStepsDraft.empty(for: .strength) == nil)
        #expect(EnduranceStepsDraft.empty(for: .hike) == nil)
        #expect(EnduranceStepsDraft.empty(for: .swim)?.sport == "SWIM")
    }

    @Test func aJSONThePageCannotReadWholeIsLeftAlone() {
        #expect(EnduranceStepsDraft(json: .object(["sport": .string("RUN")])) == nil)
        #expect(EnduranceStepsDraft(json: .object([
            "sport": .string("RUN"),
            "blocks": .array([.object(["kind": .string("step"), "step": .object(["kind": .string("sprint")])])]),
        ])) == nil)
    }

    @Test func theLocalBreakdownGathersARepeatAsTheDrawerDoes() throws {
        let draft = try #require(EnduranceStepsDraft(json: coachPrescription()))
        let sets = PlannedStepSet.sets(from: draft.breakdown.steps)
        #expect(sets.map(\.repeatCount) == [1, 5, 1])
        #expect(sets[1].steps.map(\.detail) == ["3 min", "90 s"])
        #expect(sets[1].steps[0].notes == "Relâché")
    }

    @Test func theSummaryIsTheWrittenDeroule() throws {
        let draft = try #require(EnduranceStepsDraft(json: coachPrescription()))
        #expect(draft.summary == "15 min échauffement, 5 × (3 min effort, 90 s récupération), 10 min retour au calme")
    }

    @Test(arguments: [
        (EnduranceStepDraft.Length.time(seconds: 90), 1, EnduranceStepDraft.Length.time(seconds: 105)),
        (.time(seconds: 300), 1, .time(seconds: 360)),
        (.time(seconds: 300), -1, .time(seconds: 285)),
        (.time(seconds: 5), -1, .time(seconds: 5)),
        (.distance(meters: 400), 1, .distance(meters: 425)),
        (.distance(meters: 2000), 1, .distance(meters: 2100)),
        (.lap, 1, .lap),
    ])
    func aLengthStepsByWhatSuitsIt(from: EnduranceStepDraft.Length, direction: Int, to: EnduranceStepDraft.Length) {
        #expect(EnduranceStepFormat.stepped(from, by: direction) == to)
    }

    @Test func lengthsReadAsTheDrawerReadsThem() {
        #expect(EnduranceStepFormat.time(45) == "45 s")
        #expect(EnduranceStepFormat.time(75) == "1 min 15")
        #expect(EnduranceStepFormat.time(3900) == PlannedSessionFormat.duration(65))
        #expect(EnduranceStepFormat.distance(400) == "400 m")
        #expect(EnduranceStepFormat.distance(2000) == "2 km")
        #expect(EnduranceStepFormat.distance(2500) == "2,5 km")
    }
}

@Suite struct SessionEditEmojiTests {
    private func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: TrainingDayId.date("2026-10-08")!)!
    }

    @Test func theClockFaceShowsTheHourOfTheChip() {
        #expect(SessionEditEmoji.clock(at(18, 0)) == "🕕")
        #expect(SessionEditEmoji.clock(at(7, 12)) == "🕖")
        #expect(SessionEditEmoji.clock(at(16, 33)) == "🕟")
        #expect(SessionEditEmoji.clock(at(11, 50)) == "🕛")
        #expect(SessionEditEmoji.clock(at(0, 0)) == "🕛")
    }
}
