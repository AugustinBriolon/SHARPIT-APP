import Foundation
import Testing
@testable import Sharpit

/// The athlete's remarks of 2026-11-15: the compliance score among the figures, the routines as
/// one line, a day's second session, a trend read under the finger.
struct FeedbackPassTests {
    @Test func routinesReadAsOneLine() {
        let move = V1RoutineMove(name: "Fente basse", dose: "30 s", cue: nil)
        let both = V1SessionRoutines(
            warmup: V1SessionRoutine(moves: [move], minutes: 5, source: "library"),
            cooldown: V1SessionRoutine(moves: [move], minutes: 5, source: "library")
        )
        #expect(ActivityRoutinesReadout.line(both, said: [:]) == "À dire")
        #expect(ActivityRoutinesReadout.line(both, said: [.warmup: .done]) == "\(V1RoutineStatus.done.label) · —")
        #expect(
            ActivityRoutinesReadout.line(both, said: [.warmup: .done, .cooldown: .skipped])
                == "\(V1RoutineStatus.done.label) · \(V1RoutineStatus.skipped.label)"
        )

        // A recovery session carries no stretches: only the warm-up is spoken of.
        let warmupOnly = V1SessionRoutines(warmup: both.warmup, cooldown: V1SessionRoutine(moves: [], minutes: 0, source: "library"))
        #expect(ActivityRoutinesReadout.line(warmupOnly, said: [.warmup: .shortened]) == V1RoutineStatus.shortened.label)
    }

    @Test func aDaysSecondSessionDoesNotRepeatTheDay() {
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(PlanTimelineReadout.lead(day, rank: 0) == PlanTimelineReadout.dayLabel(day))
        #expect(PlanTimelineReadout.lead(day, rank: 1) == "2ᵉ séance")
        #expect(PlanTimelineReadout.lead(day, rank: 2) == "3ᵉ séance")
    }

    /// 2026-11-29: the line's tile shows the sport, so its name no longer repeats it.
    @Test func aPlanLineDropsTheSportItsTileShows() {
        #expect(PlanTimelineReadout.name("Course · Tempo Seuil", sport: .run) == "Tempo Seuil")
        #expect(PlanTimelineReadout.name("Natation Technique", sport: .swim) == "Natation Technique")
        #expect(PlanTimelineReadout.name("Vélo · ", sport: .bike) == "Vélo ·")
        #expect(PlanTimelineReadout.name(nil, sport: .bike) == "Vélo")
        #expect(PlanTimelineReadout.name("  ", sport: .swim) == "Natation")
    }

    @Test func aStrengthSessionIsMirroredOnceIntoAppleHealth() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(StrengthWorkoutMirror.interval(start: start, end: start.addingTimeInterval(2_700))?.duration == 2_700)
        // Too short to be a workout, or a clock that went backwards: nothing is written.
        #expect(StrengthWorkoutMirror.interval(start: start, end: start.addingTimeInterval(30)) == nil)
        #expect(StrengthWorkoutMirror.interval(start: start, end: start.addingTimeInterval(-60)) == nil)

        // Read back from Santé, SharpIt's own workout is not imported a second time.
        #expect(StrengthWorkoutMirror.isOwn(sourceBundleIdentifier: "app.sharpit.ios", app: "app.sharpit.ios"))
        #expect(!StrengthWorkoutMirror.isOwn(sourceBundleIdentifier: "com.apple.health", app: "app.sharpit.ios"))
        #expect(!StrengthWorkoutMirror.isOwn(sourceBundleIdentifier: "app.sharpit.ios", app: nil))
    }

}
