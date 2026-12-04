import Foundation
import Testing
@testable import Sharpit

@Test func previewKeepsAShortLineAndCapsLongOnes() {
    #expect(CoachReplyPreview.line(from: "  Oui.  ") == "Oui.")
    let long = String(repeating: "a", count: 120)
    let line = CoachReplyPreview.line(from: long)
    #expect(line.count <= 80)
    #expect(line.hasSuffix("…"))
}

@Test func headlineAndDetailMatchPhase() {
    #expect(CoachReplyLiveActivityCopy.headline(phase: .replying) == "Coach · réfléchit")
    #expect(CoachReplyLiveActivityCopy.headline(phase: .ready) == "Coach · réponse prête")
    #expect(CoachReplyLiveActivityCopy.headline(phase: .failed) == "Coach · réponse interrompue")
    #expect(CoachReplyLiveActivityCopy.detail(phase: .replying, preview: "TSB +4") == nil)
    #expect(CoachReplyLiveActivityCopy.detail(phase: .ready, preview: "") == nil)
    #expect(CoachReplyLiveActivityCopy.detail(phase: .ready, preview: "TSB +4") == "TSB +4")
    #expect(CoachReplyLiveActivityCopy.detail(phase: .failed, preview: "") == "La connexion a coupé avant la fin.")
}

@Test func startsOnlyWhenReplyingAndEnabled() {
    #expect(CoachReplyLiveActivityGate.shouldStart(
        isReplying: true, preferenceEnabled: true, activitiesEnabled: true
    ))
    #expect(!CoachReplyLiveActivityGate.shouldStart(
        isReplying: false, preferenceEnabled: true, activitiesEnabled: true
    ))
    #expect(!CoachReplyLiveActivityGate.shouldStart(
        isReplying: true, preferenceEnabled: false, activitiesEnabled: true
    ))
    #expect(!CoachReplyLiveActivityGate.shouldStart(
        isReplying: true, preferenceEnabled: true, activitiesEnabled: false
    ))
}

@Test func liveActivityPreferenceDefaultsToOn() {
    let suite = UserDefaults(suiteName: "group.app.sharpit.ios")
    suite?.removeObject(forKey: CoachReplyLiveActivityPreference.key)
    #expect(CoachReplyLiveActivityPreference.isEnabled)

    CoachReplyLiveActivityPreference.setEnabled(false)
    #expect(!CoachReplyLiveActivityPreference.isEnabled)

    CoachReplyLiveActivityPreference.setEnabled(true)
    #expect(CoachReplyLiveActivityPreference.isEnabled)
    suite?.removeObject(forKey: CoachReplyLiveActivityPreference.key)
}

@Test func theAnswersFirstSentenceLeadsAndTheRestFollows() {
    let split = CoachReplyPreview.verdict(from: "Garde le seuil, mais 3 × 8'. Ta nuit est correcte…")
    #expect(split.lead == "Garde le seuil, mais 3 × 8'.")
    #expect(split.rest == "Ta nuit est correcte…")
    #expect(CoachReplyPreview.verdict(from: "Oui").lead == "Oui")
    #expect(CoachReplyPreview.verdict(from: "Oui !").rest == nil)
}

@Test func theQuestionIsQuotedOnOneLine() {
    #expect(CoachReplyPreview.question("Je garde le seuil ?") == "« Je garde le seuil ? »")
    #expect(CoachReplyPreview.question("  ") == nil)
    #expect(CoachReplyPreview.question(nil) == nil)
}

@Test func theCoachsReadsAreItsToolsInOrderTheLastOneUnderWay() {
    let parts: [JSONValue] = [
        .object(["type": .string("step-start")]),
        .object(["type": .string("tool-listPlannedSessions"), "state": .string("output-available")]),
        .object(["type": .string("tool-explainDayScores"), "state": .string("output-available")]),
        .object(["type": .string("tool-listPlannedSessions"), "state": .string("output-available")]),
        .object(["type": .string("tool-getScenarioProjection"), "state": .string("input-available")]),
        .object(["type": .string("tool-suggestFollowUps"), "state": .string("input-available")]),
    ]
    let steps = CoachActivity.steps(parts: parts)
    #expect(steps.map(\.label) == ["Lecture de ton plan", "Lecture de tes scores du jour", "Projection de ta forme"])
    #expect(steps.map(\.done) == [true, true, false])
    #expect(CoachActivity.steps(parts: []).isEmpty)
}
