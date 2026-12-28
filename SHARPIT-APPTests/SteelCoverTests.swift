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
}
