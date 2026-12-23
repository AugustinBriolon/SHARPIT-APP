#if DEBUG
import SwiftUI

/// A made-up strength session, for the demo pages.
enum SteelStrengthDemo {
    static let prescription = json(#"""
    {"version":1,"sets":[
     {"exercise":"Clamshell","sets":4,"reps":12,"order":0,"notes":"Garde le bassin immobile.","perSide":true},
     {"exercise":"Oiseau avec élastique (Band Pull-Apart)","sets":5,"reps":16,"weightKg":9,"order":1,"notes":"Resserre fort les omoplates."},
     {"exercise":"Rowing aux anneaux","sets":5,"reps":10,"order":2,"notes":"Corps droit, poitrine fière."},
     {"exercise":"Squat gobelet","sets":4,"reps":12,"weightKg":22.5,"restSec":90,"restMode":"time","order":3,"notes":"Descends en 3 secondes."},
     {"exercise":"Pont fessier","sets":4,"reps":15,"order":4,"notes":"Cherche la position neutre."},
     {"exercise":"Planche","sets":4,"reps":0,"durationSec":60,"order":5,"notes":"Dos plat, sans cambrer."}]}
    """#)

    static let stretches = json(#"""
    {"version":1,"sets":[
     {"exercise":"Chat-vache","sets":1,"reps":10,"order":0,"notes":"Déroule le dos, lentement."},
     {"exercise":"90/90","sets":2,"reps":0,"durationSec":60,"perSide":true,"order":1,"notes":"Grandis-toi, puis penche-toi."},
     {"exercise":"Hip flexor stretch","sets":2,"reps":0,"durationSec":60,"perSide":true,"order":2,"notes":"Ouvre la hanche."},
     {"exercise":"Posture de l’enfant","sets":2,"reps":0,"durationSec":60,"order":3,"notes":"Relâche les épaules."}]}
    """#)

    /// What was done of it, as the server gives it back.
    static let sets = #"""
    {"exercise":"Oiseau avec élastique (Band Pull-Apart)","sets":4,"reps":16,"durationSec":null,"weightKg":9},
    {"exercise":"Rowing aux anneaux","sets":4,"reps":10,"durationSec":null,"weightKg":null},
    {"exercise":"Squat gobelet","sets":3,"reps":12,"durationSec":null,"weightKg":20},
    {"exercise":"Planche","sets":3,"reps":0,"durationSec":60,"weightKg":null}
    """#

    private static func json(_ text: String) -> JSONValue? { try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)) }

    private struct Nothing: ActivityMutating {
        func createActivity(_: [String: JSONValue], token _: String) async throws -> String { "lifted" }
        func updateActivity(id _: String, fields _: [String: JSONValue], token _: String) async throws {}
        func deleteActivity(id _: String, token _: String) async throws {}
    }

    static func workout(at state: SteelDemo) -> SteelWorkout {
        let asked = GuidedStrengthSession.make(title: String(localized: "Renfo"), plannedSessionId: nil, prescription: prescription, startedAt: .now.addingTimeInterval(-1_290))
        let workout = SteelWorkout(
            session: asked ?? .logging(title: "Renfo", exercises: []), finish: GuidedStrengthFinishContext(client: Nothing(), tokenProvider: { "demo" }), live: nil
        )
        func done(_ exercise: Int, _ count: Int) {
            for index in workout.groups[exercise].indices.prefix(count) { workout.complete(workout.session.targets[index].id) }
            workout.endRest()
        }
        for exercise in 0..<3 { done(exercise, 9) }
        done(3, 2)
        switch state {
        case .pause: workout.act()
        case .hold:
            done(3, 9)
            workout.go(to: workout.groups[5].name)
            workout.act()
            workout.skipAhead()
        case .ending: workout.end()
        default: break
        }
        return workout
    }

    @MainActor
    static func page(_ state: SteelDemo) -> AnyView? {
        let workout = workout(at: state)
        let token: () async throws -> String = { "demo" }
        switch state {
        case .sets: return AnyView(SteelSetPage(workout: workout, openCoach: {}, close: {}))
        case .pause, .hold: return AnyView(SteelCountPage(workout: workout, openCoach: {}, close: {}))
        case .ending: return AnyView(SteelWorkoutEndPage(workout: workout, save: {}, goBack: {}))
        case .exercise, .progress, .muscles:
            return AnyView(SteelExercisePage(
                name: "Squat gobelet", back: String(localized: "Renfo"), next: StrengthExerciseDraft.exercises(in: prescription)[3], tokenProvider: token, view: state == .progress ? .progress : state == .muscles ? .muscles : .how,
                days: [("2026-10-06", 16.0, 4, 10), ("2026-10-28", 16, 4, 10), ("2026-11-28", 18, 4, 10), ("2026-11-30", 18, 4, 10), ("2026-12-16", 20, 3, 12)].map { day, kilograms, sets, reps in
                    V1ExerciseSession(date: day, blocks: [.init(sets: sets, reps: reps, weightKg: kilograms, durationSec: nil)], bestWeightKg: kilograms, bestDurationSec: nil, volumeKg: 0)
                }
            ))
        case .order: return AnyView(SteelOrderPage(workout: workout, small: String(localized: "\(workout.session.title), les exercices"), go: { _ in }, stop: {}))
        case .lifts: return AnyView(SteelLiftEditPage(exercises: StrengthExerciseDraft.exercises(in: prescription), small: String(localized: "Renfo"), back: String(localized: "Renfo"), tokenProvider: token) { _ in })
        case .picker: return AnyView(SteelPickerPage(taken: [StrengthExerciseKey.of("Air squat")], tokenProvider: token) { _ in })
        case .note: return AnyView(SteelNotePage(name: "Squat gobelet", key: "goblet-squat", tokenProvider: token))
        case .hosted: return AnyView(Color.gray.ignoresSafeArea())
        case .adding:
            let plan = PlanStore(client: SteelDemoPlan(state: .day), activityClient: SteelDemoActivities(state: .day), tokenProvider: token)
            let desk = SteelSessionDesk(
                editor: PlanEditor(mutator: SteelDemoPlan(state: .day), tokenProvider: token, plan: plan), sessions: SteelDemoPlan(state: .day),
                activities: SteelDemoActivities(state: .day), tokenProvider: token
            ) { false }
            return AnyView(SteelNewSessionPage(desk: desk, day: .now, weekMinutes: { _ in 200 }, onAdded: {}, start: { _ in }))
        case .belt: return AnyView(SteelSensorPage(monitor: workout.heart))
        default: return nil
        }
    }
}
#endif
