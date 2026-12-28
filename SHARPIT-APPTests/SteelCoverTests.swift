import Foundation
import Testing
@testable import Sharpit

/// What only the first design did, and the new one now does.
@Suite(.serialized)
struct SteelCoverTests {
    private static let today = Calendar.current.startOfDay(for: .now)

    private func session(_ id: String, brick: String? = nil) -> V1PlannedSessionItem {
        V1PlannedSessionItem(id: id, date: Self.today, type: "RUN", durationMin: 40, brickGroupId: brick)
    }

    @Test("A link names a session: itself, the brick it is a leg of, or what was done for it")
    func namedByALink() throws {
        let ride = session("ride", brick: "b"), run = session("run", brick: "b")
        let entries: [PlanEntry] = [.planned(session("a")), .missed(session("late")), .brick(PlanBrick(id: "b", legs: [ride, run], isMissed: false))]
        #expect(entries.entry(ofSession: "a")?.id == "planned-a")
        #expect(entries.entry(ofSession: "late")?.id == "missed-late")
        #expect(entries.entry(ofSession: "run")?.id == "brick-b")
        #expect(entries.entry(ofSession: "gone") == nil)
    }

    @Test("Given another sport, a session is told in words, unless the athlete wrote some")
    func toldInWords() {
        var original = PlannedSessionDraft.new(on: Self.today)
        original.description = "Footing"
        var swim = original
        swim.changeSport(to: .swim, from: original)
        swim.description = ""
        let told = SteelSessionWords.told(swim, from: original)
        #expect(!told.description.isEmpty)
        #expect(told.missingRequirement(editing: original) == nil)
        swim.description = "Vingt longueurs"
        #expect(SteelSessionWords.told(swim, from: original).description == "Vingt longueurs")
        #expect(SteelSessionWords.told(original, from: original) == original)
    }

    @Test("The season gives the sessions done to the widgets and the search, never the copy the iPhone kept")
    func sharedOnceRead() async {
        let season = SteelSeasonDemo.store()
        await SharpitLastAnswer.recall(season) { await season.goals.load() }
        await season.recall()
        #expect(season.shared.isEmpty)
        await season.load()
        #expect(!season.goals.activities.isEmpty)
        #expect(season.shared == season.goals.activities)
        #expect(SpotlightEntryStore.shared.all().contains { $0.kind == .activity })
    }

    @Test("What goes wrong with the load is said, and nothing when nothing does")
    func warned() async throws {
        let day = SteelDemoBodyDay(), id = TrainingDayId.today()
        let effort = try await day.effort(trainingDayId: id, token: ""), calm = try await day.adaptation(trainingDayId: id, token: "")
        #expect(SteelStrainPage.warnings(effort: effort, adaptation: calm).isEmpty)
        #expect(SteelStrainPage.warnings(effort: effort, adaptation: nil).isEmpty)
    }

    @Test("A goal of a figure gains a day, or loses it, and the server is told")
    func datedOrNot() {
        var dated = GoalDraft.new()
        dated.kind = .metric
        var undated = dated
        undated.hasTargetDate = false
        #expect(undated.changes(from: dated)["targetDate"] == .null)
        #expect(dated.changes(from: undated)["targetDate"] != nil)
    }

    @Test("A sore place the body does not show is kept under the athlete's words")
    func ownPlace() {
        var draft = SensitiveZoneDraft.newReport()
        #expect(draft.region == nil)
        (draft.customBodyPart, draft.side, draft.severity) = ("mâchoire", "NA", 4)
        #expect(draft.region == "mâchoire")
        #expect(draft.isComplete)
    }

    @Test("A race is read sport by sport, each with its own recording and zones, its changes left out")
    func readLegByLeg() async throws {
        let race = SteelDemoActivities(state: .raced)
        let detail = try await race.activity(id: "raced", token: ""), streams = try await race.multisportStreams(id: "raced", token: "")
        let legs = SteelRecording.legs(of: detail, stream: nil, legStreams: streams)
        #expect(legs.keys.sorted() == [0, 2, 4])
        #expect(legs[2]?.detail.type == .bike)
        #expect(legs[2]?.detail.duration == 11_400)
        // It starts once the swim and the change are over.
        #expect(legs[2]?.detail.date == detail.date.addingTimeInterval(detail.multisportLegs.prefix(2).reduce(0) { $0 + $1.durationSec }))
        #expect(Set(legs.values.map(\.groundId)).count == 3)
        // Without a recording, nothing is offered to read.
        #expect(SteelRecording.legs(of: detail, stream: nil, legStreams: []).isEmpty)
        #expect(SteelRace.pause(detail.multisportLegs[1]) != nil)
        #expect(SteelRace.pause(detail.multisportLegs[0]) == nil)
    }

    @Test("The review sets the load against the week before, and says nothing it does not know")
    func reviewFacts() {
        var stats = V1WeeklyStats()
        #expect(SteelReviewPage.facts(stats).isEmpty)
        (stats.totalLoad, stats.prevTotalLoad) = (300, 400)
        stats.sleep = .init(avgDurationMin: 432)
        #expect(SteelReviewPage.facts(stats).map(\.value) == ["−25 %", SteelBodyWords.minutes(432)])
    }

    @Test("The night's shares leave the time awake out, and time in bed crosses midnight")
    func nightFigures() async throws {
        let stages = V1SleepStages(deepMin: 60, remMin: 60, lightMin: 120, awakeMin: 60)
        #expect(SteelNightFigures.share(.deep, of: stages) == 25)
        #expect(SteelNightFigures.share(.awake, of: stages) == nil)
        let sleep = try await SteelDemoBodyDay().sleep(trainingDayId: TrainingDayId.today(), token: "")
        // In bed at 1:20, up at 9:32.
        #expect(SteelNightFigures.inBed(sleep) == 492)
        #expect(SteelNightFigures.facts(sleep, wakings: 1).count == 3)
    }

    @Test("The days left to recover are said, and nothing once there are none")
    func recoveredIn() {
        #expect(SteelRecoveryPage.ahead(nil) == nil)
        #expect(SteelRecoveryPage.ahead(0) == nil)
        #expect(SteelRecoveryPage.ahead(1.6)?.contains("2") == true)
    }

    @Test("An iPhone keeps its column; an iPad's page is wide enough for two halves, a form is not")
    func widths() {
        for phone in [375.0, 402, 440] as [CGFloat] {
            #expect(SteelWidth.wide.widest(in: phone) >= phone)
            #expect(SteelWidth.margin(in: phone) == 24)
            #expect(!SteelWidth.hasTwoSides(phone))
        }
        #expect(SteelWidth.hasTwoSides(834))
        #expect(!SteelWidth.hasTwoSides(507))
        #expect(SteelWidth.wide.widest(in: 1_376) == 1_180)
        #expect(SteelWidth.narrow.widest(in: 1_376) == 440)
    }
}
