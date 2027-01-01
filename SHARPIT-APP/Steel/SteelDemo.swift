#if DEBUG
import ClerkKit
import SwiftUI

/// The steel pages on a made-up week, without an account, to lay them beside their mock-ups:
/// `-SharpitSteelDemo day|week|rest|sick|empty|offline|proposal|done`, and the sessions:
/// `session|brick` to come, `ran|rode|swam|hiked|played` done.
enum SteelDemo: String {
    case day, week, rest, sick, empty, offline, proposal, done
    /// The week with two trips over the same days.
    case crossed
    /// Every field of a session, and one a link names three weeks away.
    case whole, distant
    /// A trip the plan does not fit, and the week written ahead.
    case announced
    case session, brick, ran, rode, swam, hiked, played
    /// Strength: to come, its mobility sister, done, and
    /// the pages opened from them.
    case lift, mobility, lifted, exercise, progress, muscles, picker, note, lifts, adding
    /// The season: its year, and the pages opened from it; a race run, a chain done.
    case season, phase, race, awaited, goal, number, all, records, power, review, raced, chained
    /// The body, and the pages opened from it.
    case body, slept, recovered, strained, fresh, sore, hurting, aching, exercising, confirming, proposed, checking, overnight, weight, pulse, walking, aged, blood, bleeding, shared
    /// The meals and the journal, and the pages opened from them.
    case fuel, meal, dish, serving, told, scan, aiming, diet, crafted, cooking, journal, effects, signals, morning
    /// The coach: an empty thread, a thread for each thing an answer carries, and what it keeps.
    case coach, talked, plated, logged, drawn, cards, asked, answering, barred, talks, kept, keeping, leaving, reminding, trips
    /// The first opening, page by page, what may stop it, and Pro.
    case welcome, signin, coded, secret, asking, level, aim, you, days, spared, agreed, linked, written, consent, stopped, offer, standing
    /// « Toi », and the pages opened from it.
    case me, profile, healthy, thresholds, tested, kit, free, sources, notices, followed, mine, opinion
    /// A source being linked: asked, walked through, linked, refused, then opened again (`-SharpitSteelSource strava` for another).
    case joinable, joining, joined, unjoined, tied
    /// Who comes first for each kind of data.
    case ranked
    /// The goals by level, and the foods the athlete made.
    case aims, larder
    /// The coach's work on the plan.
    case adjusting, adjusted, filling, writing, filled
    /// The race a session was run for.
    case linking
    /// The toast, from its ring to its check, then to its warning.
    case toasting
    /// The movements' pictures, taken; the figures, live.
    case figures

    /// The activity a session's page opens on.
    var activityId: String? { [.ran, .rode, .swam, .hiked, .played, .lifted, .raced].contains(self) ? rawValue : nil }

    static var requested: SteelDemo? {
        UserDefaults.standard.string(forKey: "SharpitSteelDemo").flatMap(SteelDemo.init(rawValue:))
    }

    /// What the made-up athlete wrote, in the language shown: the App Store's pictures are taken in both.
    nonisolated static func said(_ french: String) -> String { AppLanguage.current == .french ? french : english[french] ?? french }

    nonisolated private static let english = [
        "5:20 à 5:38": "5:20 to 5:38",
        "5:38 à 6:48": "5:38 to 6:48",
        "Seuil": "Threshold",
        "Niveau athlète": "Athlete level",
        "Zone saine": "Healthy range",
        "Dans la norme": "In range",
        "Moyenne de ton âge": "Average for your age",
        "Épaules enroulées": "Rounded shoulders",
        "Bassin": "Hips",
        "Course": "Run",
        "Crémet d’Anjou": "Fromage frais",
        "Clémentine": "Clementine",
        "Squat gobelet": "Goblet squat",
        "Foulées de Noël": "Christmas 10K",
        "10 km en 45:00": "10 km in 45:00",
        "Course · Tempo": "Run · Tempo",
        "Jus d’orange": "Orange juice",
        "Dorade": "Sea bream",
        "Salade de lentilles": "Lentil salad",
        "Dorade et salade": "Sea bream and salad",
        "Soupe julienne": "Vegetable soup",
        "Fromage de brebis": "Sheep’s cheese",
        "Pain": "Bread",
        "Il te manque des glucides.": "You’re short on carbs.",
        "145 g sur 300, et une course demain.": "145 g of 300, and a run tomorrow.",
        "Du riz ou du pain avec ta soupe.": "Rice or bread with your soup.",
        "Descends en 3 secondes.": "Lower for 3 seconds.",
        "Je garde le tempo ?": "Keep the tempo?",
        "Comment était ma nuit ?": "How was my night?",
        "Alors on monte à 35. Si ton cœur passe 165, coupe le tempo et rentre en trottinant.": "Then let’s go up to 35. If your heart passes 165, cut the tempo and jog home.",
        "Agitée : tu as passé 1 h 36 éveillé. Ta forme tient, mais ne force pas ce soir.": "Restless: you spent 1 h 36 awake. Your form holds, but don’t push tonight.",
        "Jambes lourdes, je garde le tempo ?": "Heavy legs, do I keep the tempo?",
        "Tempo, ce soir": "Tempo, tonight",
        "Oui, mais plus court. Douze minutes de tempo suffisent.": "Yes, but shorter. Twelve minutes of tempo are enough.",
    ]

    /// Jour's own store over the made-up day, for a test.
    static func dayStore(_ state: SteelDemo) -> SteelDayStore {
        let day = SteelDemoDay(state: state)
        return SteelDayStore(
            today: day, signals: day, nutrition: day, status: SteelDemoStatus(isSick: state == .sick),
            wellness: SteelDemoWellness(), tokenProvider: { "demo" }, modelContext: nil
        )
    }
}

struct SteelDemoHost: View {
    let state: SteelDemo
    @State private var router = ShellRouter()
    @State private var toastCenter = SharpitToastCenter()
    @State private var dock = GuidedWorkoutDock(kept: GuidedSessionKeep(fileURL: .temporaryDirectory.appending(path: "demo-workout.json")))

    var body: some View {
        if let page {
            NavigationStack { page }.environment(dock).environment(\.steelReadsGarmin, true)
                .environment(router).environment(toastCenter).environment(dock).environment(Clerk.shared).environment(\.locale, AppLanguage.locale)
        } else {
            shell
        }
    }

    /// Made once: made again at each drawing, a session would start over under the finger.
    @State private var page: AnyView?

    init(state: SteelDemo) {
        self.state = state
        _page = State(initialValue: SteelPlanDemo.page(state) ?? SteelStrengthDemo.page(state) ?? SteelSeasonDemo.page(state) ?? SteelBodyDemo.page(state) ?? SteelFoodDemo.page(state) ?? SteelCoachDemo.page(state) ?? SteelStartDemo.page(state) ?? SteelMeDemo.page(state))
    }

    private var shell: some View {
        SteelShell(
            sharpit: state == .body ? SteelDemoBodyDay() as any SteelDayServing : SteelDemoDay(state: state), sessions: SteelDemoPlan(state: state), activities: SteelDemoActivities(state: state),
            status: SteelDemoStatus(isSick: state == .sick), wellness: SteelDemoWellness(), trips: SteelDemoMemory(isCrossed: state == .crossed),
            goals: SteelDemoGoals(), trainingPlans: SteelDemoPlans(), records: SteelDemoRecords(), reviews: SteelDemoReviews(), body: SteelBodyDemo.services, coach: SteelCoachDemo.services(), me: SteelMeDemo.services(),
            tokenProvider: { "demo" }, modelContext: nil
        )
        .environment(dock)
        .environment(router)
        .environment(toastCenter)
        .environment(Clerk.shared)
        .environment(\.locale, AppLanguage.locale)
        .overlay(alignment: .top) { SharpitToastHost(center: toastCenter) }
        .task {
            while state == .toasting, !Task.isCancelled {
                for isGood in [true, false] {
                    let token = toastCenter.begin(String(localized: "Synchronisation…"))
                    try? await Task.sleep(for: .seconds(2))
                    toastCenter.settle(token, isGood ? String(localized: "Synchronisé") : String(localized: "Synchronisation impossible"), tone: isGood ? .success : .error)
                    try? await Task.sleep(for: .seconds(isGood ? 3 : 4.5))
                }
            }
        }
        .task {
            if [.week, .crossed, .session, .brick, .lift, .mobility, .chained, .distant, .announced].contains(state) { router.select(.plan) }
            if state == .season { router.select(.activity) }
            if state == .body { router.select(.body) }
            // As a link or a notification would.
            if state == .session { router.pendingPlannedSessionId = "tempo" }
            if state == .distant { router.pendingPlannedSessionId = "distant" }
            if state == .lift || state == .mobility { router.pendingPlannedSessionId = state.rawValue }
            if let id = state.activityId { router.openActivity(id: id) }
        }
    }
}

/// The made-up proposal, gone once it is answered; new at each launch.
actor SteelDemoOffer {
    static let shared = SteelDemoOffer()
    nonisolated let id = UUID().uuidString
    private(set) var answered: MorningAnswer?
    func answer(_ answer: MorningAnswer) { answered = answer == .undo ? nil : answer }
    /// The length kept, for the plan to follow.
    var minutes: Int? { if case .accept(let minutes)? = answered { minutes ?? 30 } else { nil } }

    /// Always a few hours ahead: once its hour has come, a session is no longer changed.
    nonisolated static var hour: String { "\(min(23, Calendar.current.component(.hour, from: .now) + 3)):\(Calendar.current.component(.hour, from: .now) >= 20 ? "55" : "30")" }

    nonisolated static func proposal(id: String) -> V1TodayMorningProposal {
        func steps(_ minutes: Int) -> [V1SessionShapes.Step] {
            let easy = minutes >= 30 ? 18 : 12
            return [.init(seconds: Double(easy - 8 + (minutes >= 30 ? 0 : 3)) * 60, cost: 0.3, isWork: false), .init(seconds: Double(minutes - easy) * 60, cost: 1, isWork: true), .init(seconds: minutes >= 30 ? 480 : 300, cost: 0.25, isWork: false)]
        }
        return V1TodayMorningProposal(
            decisionId: id, sessionId: "tempo", sessionType: "RUN", direction: .down, changeSummary: String(localized: "Tempo raccourci à 12 min"),
            why: String(localized: "Ta nuit a été courte.") + " " + String(localized: "La séance garde son intensité, avec moins de travail."),
            from: .init(durationMin: 40, strain: 15.6), to: .init(durationMin: 30, strain: 12.8), evidence: [
                V1BodySignal(label: String(localized: "FC au repos"), value: "51 bpm", reference: "50 bpm", status: .high, key: "RESTING_HR", high: 50),
            ], shapes: V1SessionShapes(from: steps(40), to: steps(30)),
            lengths: [20, 25, 30, 35].map { .init(durationMin: $0, strain: 9.4 + Double($0 - 20) * 0.34, summary: "22 min tempo → \($0 - ($0 >= 30 ? 18 : 12)) min tempo · 40 → \($0) min", steps: steps($0)) }, advisedMin: 30
        )
    }
}

struct SteelDemoDay: SteelDayServing, SteelHeartReading, DayHeartServing, MorningProposalServing {
    let state: SteelDemo

    func answerMorningProposal(_: String, _ answer: MorningAnswer, token _: String) async throws { await SteelDemoOffer.shared.answer(answer) }

    /// Computed on the day of rest, the watch's own on the others.
    func dayHeart(_: String, token _: String) async throws -> V1DayHeart {
        SteelDemoBodyDay.battery(until: 21, source: state == .rest ? "sharpit" : "garmin")
    }

    /// A quiet morning, a walk at noon, a tense hour, and the watch left aside for a while.
    func beats(on day: Date) async -> [SteelBeat] {
        let end = Calendar.current.isDateInToday(day) ? Date.now.timeIntervalSince(Calendar.current.startOfDay(for: .now)) / 3_600 : 23.5
        return stride(from: 6.5, to: end, by: 1.0 / 6).filter { !(9.2...10.6).contains($0) }.map { hour in
            let walk = (12.2...13).contains(hour) ? 42.0 : 0, tense = 34 * exp(-pow((hour - 15.3) / 0.6, 2)), evening = 22 * exp(-pow((hour - 19) / 0.8, 2))
            return SteelBeat(hour: hour, bpm: 61 + 5 * sin(hour * 3) + walk + tense + evening)
        }
    }

    /// The way to work, a walk at noon, errands in the evening.
    func moves(on day: Date) async -> [SteelMove] {
        let end = Calendar.current.isDateInToday(day) ? Date.now.timeIntervalSince(Calendar.current.startOfDay(for: .now)) / 3_600 : 23.5
        return stride(from: 6.5, to: end, by: 1.0 / 6).map { hour in
            let walked: Double = (8.4...8.9).contains(hour) ? 820 : (12.2...13).contains(hour) ? 1_050 : (17...18.2).contains(hour) ? 540 : 35 + 30 * sin(hour * 5)
            return SteelMove(hour: hour, steps: max(0, walked))
        }
    }

    func today(trainingDayId: String, token: String) async throws -> V1TodayResponse {
        if state == .offline { throw SharpitAPIError.transport }
        var day = try await FixtureTodayClient().today(trainingDayId: trainingDayId, token: token)
        day.verdict.instruction = String(localized: "Ta nuit a été courte, reste facile.")
        if state == .empty { day.empty = V1TodayEmpty(title: "", message: nil, code: .noContent, webURL: "") }
        if state == .announced {
            day.planHorizon = .init(startDate: SteelPlanDemo.day(7), sessionCount: 4)
            day.travelConflict = .init(travelId: "t", type: .travel, name: "Lyon", startDate: SteelPlanDemo.day(1), endDate: SteelPlanDemo.day(2), trainingConstraint: .allCases[0], sessionCount: 2)
        }
        if state == .proposal {
            let proposal = SteelDemoOffer.proposal(id: SteelDemoOffer.shared.id)
            if let answer = await SteelDemoOffer.shared.answered { day.morningAnswer = proposal.answered(answer) } else { day.morningProposal = proposal }
        }
        return day
    }

    func sleep(trainingDayId: String, token _: String) async throws -> V1SleepResponse {
        guard state != .empty else { throw SharpitAPIError.server }
        return try JSONDecoder().decode(V1SleepResponse.self, from: Data(#"""
        { "apiVersion": 1, "trainingDayId": "\#(trainingDayId)", "nightStatus": "present", "empty": null, "score": 61,
          "adequacy": { "key": "INSUFFICIENT", "label": "" }, "durationMin": 396, "targetMin": 450, "targetDeltaMin": -54, "delta7dMin": 0,
          "stages": { "deepMin": 71, "remMin": 35, "lightMin": 290, "awakeMin": 96 }, "bedtimeMin": 1410, "wakeMin": 408,
          "breakdown": { "durationScore": 60, "architectureScore": 60, "restorativeRatio": 0.5 },
          "averages": { "score": 70, "durationMin": 430, "deepPct": 17, "remPct": 20, "nights": 7 }, "regularityMin": 30,
          "recommendedBedtimeMin": 1350, "recommendedDurationMin": 480, "debt7Min": 60, "debt14Min": 90, "recoveryNote": null,
          "history": [], "insights": [], "confidencePct": 80 }
        """#.utf8))
    }

    func recovery(trainingDayId: String, token _: String) async throws -> V1RecoveryResponse {
        guard state != .empty else { throw SharpitAPIError.server }
        return try JSONDecoder().decode(V1RecoveryResponse.self, from: Data(#"""
        { "apiVersion": 1, "trainingDayId": "\#(trainingDayId)", "empty": null, "readinessScore": 58, "signal": { "label": "", "tone": "moderate" },
          "isCalibrating": false, "limiter": null, "estimatedRecoveryDays": 1, "intensity": "", "rationale": [], "dimensions": [], "pillars": [],
          "dissonanceDetected": false, "today": { "hrv": 56, "restingHr": 48, "bodyBattery": 60, "hrvBaselineLow": 62, "hrvBaselineHigh": 74 },
          "history": [], "alerts": [], "keyEvidence": [], "confidencePct": 80, "completenessLabel": "" }
        """#.utf8))
    }

    func effort(trainingDayId _: String, token _: String) async throws -> V1EffortResponse {
        guard state != .empty, let effort = await SteelDemoEffort.effort else { throw SharpitAPIError.server }
        return effort
    }

    func nutrition(trainingDayId _: String, token _: String) async throws -> V1NutritionResponse { throw SharpitAPIError.server }
}

/// A week around today: one session missed, one done, today's, and the ones ahead. An edit is kept,
/// so a session moved stays where it was put.
actor SteelDemoPlan: SteelPlanServing {
    private var sessions: [V1PlannedSessionItem]

    init(state: SteelDemo) {
        sessions = Self.week(state)
    }

    func plannedSessions(from: Date, to: Date, token _: String) async throws -> [V1PlannedSessionItem] {
        var sessions = sessions
if let index = sessions.firstIndex(where: { $0.id == "tempo" }), let minutes = await SteelDemoOffer.shared.minutes {
            var fields = PlannedSessionFields()
            fields.setDurationMin(minutes)
            sessions[index] = await sessions[index].taking(fields)
        }
        return sessions.filter { $0.date >= from && $0.date <= to }
    }

    func link(sessionId _: String, activityId _: String?, token _: String) async throws {}
    func createSession(_: PlannedSessionFields, token _: String) async throws -> V1PlannedSessionItem { throw SharpitAPIError.server }
    func deleteSession(id: String, token _: String) async throws { sessions.removeAll { $0.id == id } }

    func updateSession(id: String, fields: PlannedSessionFields, token _: String) async throws -> V1PlannedSessionItem {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { throw SharpitAPIError.server }
        sessions[index] = await sessions[index].taking(fields)
        return sessions[index]
    }

    private static func week(_ state: SteelDemo) -> [V1PlannedSessionItem] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        func step(_ kind: String, _ minutes: Double, _ label: String, _ target: String? = nil) -> V1PlannedSessionStep {
            V1PlannedSessionStep(key: "\(kind)-\(label)", label: EnduranceStepDraft.Kind(rawValue: kind)?.label ?? String(localized: "Endurance"), detail: label, target: target, kind: kind, seconds: minutes * 60)
        }
        let tempo = V1PlannedSessionBreakdown(steps: [
            step("warmup", 10, "10 min"), step("interval", 22, "22 min", SteelDemo.said("5:20 à 5:38")), step("cooldown", 8, "8 min"),
        ])
        let steps = try? JSONDecoder().decode(JSONValue.self, from: Data(#"""
        {"version":1,"sport":"RUN","blocks":[{"kind":"step","step":{"kind":"warmup","duration":{"type":"time","seconds":480}}},
         {"kind":"repeat","iterations":2,"steps":[{"kind":"interval","duration":{"type":"time","seconds":20}},{"kind":"recovery","duration":{"type":"time","seconds":40}}]},
         {"kind":"step","step":{"kind":"interval","duration":{"type":"time","seconds":1320}}},{"kind":"step","step":{"kind":"cooldown","duration":{"type":"time","seconds":480}}}]}
        """#.utf8))
        let written = V1PlannedSessionBreakdown(steps: [
            V1PlannedSessionStep(key: "0-0", label: String(localized: "Échauffement"), detail: "8 min", group: "0", kind: "warmup", seconds: 480, guideCeiling: "max 5:38/km", guideFeel: "RPE 2–4 · monte progressivement"),
            V1PlannedSessionStep(key: "1-0", label: String(localized: "Bloc"), detail: "20 s", group: "1", repeatCount: 2, notes: "Vite et relâché, jamais à fond", kind: "interval", seconds: 20),
            V1PlannedSessionStep(key: "1-1", label: String(localized: "Récup"), detail: "40 s", group: "1", repeatCount: 2, kind: "recovery", seconds: 40),
            V1PlannedSessionStep(key: "2-0", label: String(localized: "Bloc"), detail: "22 min", target: "5:20–5:38/km", group: "2", notes: "La même allure, du début à la fin", kind: "interval", seconds: 1_320),
            V1PlannedSessionStep(key: "3-0", label: String(localized: "Retour au calme"), detail: "8 min", group: "3", kind: "cooldown", seconds: 480, guideCeiling: "max 6:32/km", guideFeel: "RPE 1–2 · laisse redescendre le cardio"),
        ], routines: V1SessionRoutines(
            warmup: .init(moves: [.init(name: "Montées de genoux", dose: "45 s", cue: nil), .init(name: "Fentes latérales", dose: "2 × 8", cue: nil)], minutes: 5, source: "library"),
            cooldown: .init(moves: [.init(name: "Étirement des mollets", dose: "2 × 45 s", cue: nil)], minutes: 4, source: "library", optional: true)
        ))
        let ride = V1PlannedSessionBreakdown(steps: [
            step("warmup", 10, "10 min"), step("steady", 40, "40 min", "95–125 W"), step("interval", 10, "10 min", "130–145 W"),
        ])
        let off = V1PlannedSessionBreakdown(steps: [step("steady", 3, "3 min"), step("interval", 9, "9 min", "5:20–5:38/km"), step("cooldown", 3, "3 min")])
        let long = V1PlannedSessionBreakdown(steps: [
            step("warmup", 10, "10 min"), step("steady", 50, "50 min", SteelDemo.said("5:38 à 6:48")), step("cooldown", 5, "5 min"),
        ])
        var week = [
            V1PlannedSessionItem(id: "loose", date: day(-1), title: String(localized: "Mobilité"), type: "OTHER", durationMin: 30),
            V1PlannedSessionItem(id: "long", date: day(1), startTime: "12:45", title: "Endurance 9 km", type: "RUN", durationMin: 55, intensity: "ENDURANCE", load: 60, breakdown: long, isKey: true),
            V1PlannedSessionItem(id: "swim", date: day(2), startTime: "18:00", title: String(localized: "Natation"), type: "SWIM", durationMin: 45, intensity: "THRESHOLD", load: 40),
        ]
        if state != .rest, state != .done, state != .ran, state != .brick {
            week.append(V1PlannedSessionItem(
                id: "tempo", date: today, startTime: state == .proposal ? SteelDemoOffer.hour : "18:30", title: String(localized: "Tempo"), type: "RUN", durationMin: 40,
                intensity: "THRESHOLD", load: 35, endurancePrescription: steps, goalId: "lacanau", breakdown: state == .week || state == .day ? tempo : written, isKey: true,
                rationale: String(localized: "Un tempo par semaine garde ta vitesse pendant que tu construis ton fond."), garminWorkoutId: "w",
                garminWorkoutScheduledDate: APIDate.dayString(today),
                conditions: V1SessionConditions(advisories: [], weather: V1SessionWeather(minTemperatureC: 6, maxTemperatureC: 6, maxPrecipitationProbabilityPct: 10, maxWindMps: 3.3))
            ))
        }
        // Opened by itself, it must stand in this week: tomorrow is another one on a Sunday.
        week.append(V1PlannedSessionItem(
            id: "lift", date: day(state == .lift ? 0 : 1), startTime: "17:00", title: String(localized: "Renfo"), type: "STRENGTH", durationMin: 45, intensity: "ENDURANCE", load: 30,
            strengthPrescription: SteelStrengthDemo.prescription, rationale: String(localized: "Deux renfos par semaine protègent tes genoux.")
        ))
        week.append(V1PlannedSessionItem(
            id: "mobility", date: day(state == .mobility ? 0 : 2), startTime: "12:30", title: String(localized: "Mobilité"), type: "OTHER", durationMin: 30, strengthPrescription: SteelStrengthDemo.stretches
        ))
        if state == .brick {
            if UserDefaults.standard.bool(forKey: "SharpitSteelThree") {
                week.append(V1PlannedSessionItem(id: "dip", date: day(0), startTime: "09:00", type: "SWIM", durationMin: 20, intensity: "ENDURANCE", brickGroupId: "b", brickOrder: -1))
            }
            week.append(V1PlannedSessionItem(id: "ride", date: day(0), startTime: "09:30", type: "BIKE", durationMin: 60, intensity: "ENDURANCE", load: 45, goalId: "lacanau", breakdown: ride, brickGroupId: "b", brickOrder: 0, isKey: true, rationale: String(localized: "Courir juste après le vélo habitue tes jambes au triathlon."), conditions: V1SessionConditions(advisories: [], weather: V1SessionWeather(minTemperatureC: 8, maxTemperatureC: 8, maxPrecipitationProbabilityPct: 10, maxWindMps: 3.3))))
            week.append(V1PlannedSessionItem(id: "off", date: day(0), startTime: "10:30", type: "RUN", durationMin: 15, intensity: "TEMPO", load: 16, breakdown: off, brickGroupId: "b", brickOrder: 1))
        }
        week.append(V1PlannedSessionItem(id: "asked", date: today, startTime: "07:00", title: SteelDemo.said("Course · Tempo"), type: "RUN", durationMin: 45, intensity: "THRESHOLD", load: 40, completed: true, activityId: "ran", breakdown: V1PlannedSessionBreakdown(steps: [
            step("warmup", 15, "15 min"), step("interval", 20, "20 min", "5:20–5:38/km"), step("cooldown", 10, "10 min"),
        ])))
        week.append(V1PlannedSessionItem(
            id: "liftAsked", date: day(-2), title: String(localized: "Renfo"), type: "STRENGTH", durationMin: 45, load: 30,
            strengthPrescription: SteelStrengthDemo.prescription, completed: true, activityId: "lifted"
        ))
        if state == .chained {
            week.append(V1PlannedSessionItem(id: "ride", date: day(0), startTime: "09:30", type: "BIKE", durationMin: 60, intensity: "ENDURANCE", load: 45, completed: true, activityId: "rode", breakdown: ride, brickGroupId: "b", brickOrder: 0))
            week.append(V1PlannedSessionItem(id: "off", date: day(0), startTime: "10:30", type: "RUN", durationMin: 15, intensity: "TEMPO", load: 16, completed: true, activityId: "ran", breakdown: off, brickGroupId: "b", brickOrder: 1))
        }
        if state == .distant { week.append(V1PlannedSessionItem(id: "distant", date: day(24), startTime: "09:00", title: String(localized: "Sortie longue"), type: "RUN", durationMin: 90, load: 80)) }
        for past in 1...7 {
            week.append(V1PlannedSessionItem(id: "p\(past)", date: day(-7 * past), type: "RUN", durationMin: 120 + past * 17, load: 90))
        }
        return state == .empty ? [] : week
    }
}

private extension V1PlannedSessionItem {
    /// What the server would keep of a change: enough of it to look at the page.
    func taking(_ fields: PlannedSessionFields) -> V1PlannedSessionItem {
        var draft = PlannedSessionDraft(session: self)
        if case .string(let day)? = fields.values["date"], let date = TrainingDayId.date(String(day.prefix(10))) { draft.day = date }
        if case .string(let hour)? = fields.values["startTime"] { draft.startTime = PlannedSessionClock.date(from: hour, on: draft.day) }
        if case .number(let minutes)? = fields.values["durationMin"] { draft.durationMin = Int(minutes) }
        if let steps = fields.values["endurancePrescription"], let read = EnduranceStepsDraft(json: steps, breakdown: breakdown?.steps ?? []) { draft.steps = read }
        return applying(draft)
    }
}

/// Recordings made of waves: a loop that goes nowhere the athlete has been.
private enum SteelDemoRecording {
    static func detail(_ id: String) throws -> V1ActivityDetail {
        let day = Calendar.current.date(byAdding: .day, value: id == "ran" ? 0 : -2, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let start = APIDate.wallClock(day.addingTimeInterval(id == "ran" ? 26_100 : 65_400))
        let body = switch id {
        case "rode": #"""
        "type":"BIKE","title":"Vélo · Endurance","duration":5520,"load":59,"rpe":4,"bikeMetrics":{"distanceM":42100,"elevationM":163,"avgPower":101,"avgHr":103,"avgCadence":63,"calories":610},
        "narrativeAnalysis":{"headline":"Une vraie sortie d’endurance","narrative":"Ton cœur est resté bas du début à la fin. Tu as gardé la même puissance sur les quarante derniers kilomètres, sans forcer dans les bosses. C’est exactement ce qui construit ton fond."}
        """#
        case "swam": #"""
        "type":"SWIM","title":"Natation","duration":2700,"load":40,"rpe":3,"swimMetrics":{"distanceM":2200,"avgPaceSecPer100m":113,"avgHr":146,"swolf":87,"lengths":[\#(lengths)]},
        "plannedSession":{"id":"swim","title":"Natation","analysis":{"complianceScore":95,"verdict":"AS_PLANNED","summary":"Trois blocs réguliers.","strengths":["3 blocs réguliers, entre 1:48 et 1:51"],"improvements":["200 m de plus que prévu"],"recommendation":"La prochaine fois, passe à 4 × 400 m."}}
        """#
        case "lifted": #"""
        "type":"STRENGTH","title":"Renfo","duration":1812,"load":27,"rpe":6,"strengthSets":[\#(SteelStrengthDemo.sets)],
        "plannedSession":{"id":"liftAsked","title":"Renfo","goal":{"id":"ten","title":"\#(SteelDemo.said("10 km en 45:00"))"},"analysis":{"complianceScore":97,"verdict":"AS_PLANNED","summary":"Tout y est, une série de moins sur les anneaux.","strengths":["Toutes tes charges tenues"],"improvements":[],"recommendation":"Monte à 22,5 kg au squat la prochaine fois."}}
        """#
        case "raced": #"""
        "type":"TRIATHLON","title":"Triathlon de Versailles","duration":20400,"load":310,"rpe":9,
        "raceAnalysis":{"target":{"label":"Sub 6h","seconds":21600},"total":{"seconds":20400,"deltaSec":-1200},"runHrDriftPct":4.1,"legs":[
         {"kind":"swim","label":"Natation","durationSec":2110,"distanceM":1900,"avgHr":148,"pacing":{"unit":"sec_per_100m","firstHalf":109,"secondHalf":113,"changePct":3.6}},
         {"kind":"transition","label":"T1","durationSec":262},
         {"kind":"bike","label":"Vélo","durationSec":11400,"distanceM":90000,"avgHr":139,"sourceActivityId":"rode","pacing":{"unit":"kmh","firstHalf":28.9,"secondHalf":27.8,"changePct":3.8}},
         {"kind":"transition","label":"T2","durationSec":198},
         {"kind":"run","label":"Course","durationSec":6430,"distanceM":21100,"avgHr":156,"sourceActivityId":"ran","pacing":{"unit":"sec_per_km","firstHalf":298,"secondHalf":311,"changePct":4.4}}],"load":{"tss":310,"recoveryHours":48}},
        "multisportLegs":[
         {"kind":"swim","label":"Natation","durationSec":2110,"distanceM":1900,"avgHr":148},
         {"kind":"transition","label":"T1","durationSec":262,"movingDurationSec":170,"transitionIndex":1},
         {"kind":"bike","label":"Vélo","durationSec":11400,"distanceM":90000,"avgHr":139,"elevationM":640},
         {"kind":"transition","label":"T2","durationSec":198,"movingDurationSec":120,"transitionIndex":2},
         {"kind":"run","label":"Course","durationSec":6430,"distanceM":21100,"avgHr":156}]
        """#
        case "played": #"""
        "type":"OTHER","sport":"soccer","title":"Vincennes Football","duration":3260,"rpe":7,"measures":{"distanceM":5840,"avgHr":147,"maxHr":176,"maxSpeedMps":7.1,"calories":612,"device":"Garmin Forerunner 955"},"source":"garmin"
        """#
        case "hiked": #"""
        "type":"HIKE","title":"Du Chabournéou à la Chapelle","duration":10920,"load":64,"hikeMetrics":{"distanceM":11200,"elevationM":735,"avgHr":100}
        """#
        default: #"""
        "type":"RUN","title":"Course","duration":2412,"load":47,"rpe":4,"runMetrics":{"distanceM":7410,"elevationM":25,"paceSecPerKm":326,"avgHr":151,"avgCadence":161,"avgPower":366},
        "weather":"{\"avgTempC\":11}","loadImpact":{"ratio":1.6,"ctl":29,"band":"HIGH"},
        "plannedSession":{"id":"asked","title":"\#(SteelDemo.said("Course · Tempo"))","goal":{"id":"lacanau","title":"Lacanau"},"analysis":{"complianceScore":75,"verdict":"SHORTER","summary":"Le tempo est presque tenu, la fin manque.","strengths":["Allure tenue 16 min, entre 5:20 et 5:38","Cœur stable, sans dérive"],"improvements":["Il manque 4 min de tempo et le retour au calme"],"recommendation":"La prochaine fois, garde 10 min pour finir en douceur."}}
        """#
        }
        return try JSONDecoder().decode(V1ActivityDetail.self, from: Data(#"{"id":"\#(id)","date":"\#(start)",\#(body)}"#.utf8))
    }

    private static var lengths: String {
        var start = 0.0
        return [(400.0, 122.0), (400, 108), (400, 109), (400, 111), (600, 125)].map { distance, pace in
            let swum = (0..<Int(distance / 50)).map { _ in
                defer { start += pace / 2 }
                return #"{"startSec":\#(start),"durationSec":\#(pace / 2),"distanceM":50,"active":true,"strokes":32,"stroke":"freestyle"}"#
            }.joined(separator: ",")
            defer { start += 30 }
            return swum + #",{"startSec":\#(start),"durationSec":30,"distanceM":0,"active":false}"#
        }.joined(separator: ",")
    }

    static func stream(_ id: String) throws -> V1ActivityStreamPayload {
        let count = 400
        let seconds = id == "rode" ? 5_520.0 : id == "hiked" ? 10_920 : id == "swam" ? 2_700 : id == "played" ? 3_260 : 2_412
        let metres = id == "rode" ? 42_100.0 : id == "hiked" ? 11_200 : id == "played" ? 5_840 : 7_410
        var samples: [String] = []
        var path: [String] = []
        var lived: [Double] = []
        /// Up within each set, down at each wall: a swim breathes.
        func swum(_ u: Double) -> Double {
            let set = u * 5, within = set - set.rounded(.down)
            return (within < 0.88 ? 128 + 26 * (1 - exp(-within * 5)) : 154 - 46 * (within - 0.88) / 0.12) + 3 * sin(u * 90)
        }
        for index in 0...count {
            let u = Double(index) / Double(count)
            let beats = id == "rode" ? 100 + 6 * sin(u * 40) + 4 * u : id == "swam" ? swum(u) : 118 + 42 * (1 - exp(-u * 6)) + 4 * sin(u * 30)
            lived.append(beats)
            let height = id == "hiked" ? 1_500 + 700 * pow(sin(min(1, u * 1.05) * .pi), 1.4) - 420 * u + 40 * sin(u * 21) : 40 + 6 * sin(u * 9)
            let speed = id == "played" ? max(0, 1.8 + 2.9 * sin(u * 130) * sin(u * 17)) : metres / seconds * (1 + 0.1 * sin(u * 24) + 0.12 * (u - 0.5))
            let watts = id == "rode" ? #","watts":\#(101 + 22 * sin(u * 55) + 14 * sin(u * 23))"# : ""
            // The ground covered at that very speed, so that no two kilometres are alike.
            func covered(_ u: Double) -> Double { u + 0.1 * (1 - cos(24 * u)) / 24 + 0.06 * (u * u - u) }
            let run = id == "played" ? u : covered(u) / covered(1)
            samples.append(#"{"t":\#(u * seconds),"d":\#(id == "swam" ? 0 : run * metres),"alt":\#(height),"hr":\#(beats),"speed":\#(id == "swam" ? 0 : speed)\#(watts)}"#)
            let turn = u * 2 * .pi * 0.94
            let reach = 1 + 0.22 * sin(turn * 3) + 0.08 * sin(turn * 7)
            path.append("[\(48.8370 + 0.0082 * reach * cos(turn)),\(2.4330 + 0.0150 * reach * sin(turn))]")
        }
        func zones(_ bounds: [(Int, Int?)], _ shares: [Double]) -> String {
            zip(bounds, shares).enumerated().map { index, zone in
                #"{"id":"z\#(index + 1)","label":"Zone \#(index + 1)","shortLabel":"Z\#(index + 1)","seconds":\#(zone.1 * seconds),"percent":\#(zone.1 * 100),"min":\#(zone.0.0),"max":\#(zone.0.1.map(String.init) ?? "null")}"#
            }.joined(separator: ",")
        }
        // Counted on the very line that is drawn.
        let bounds: [(Int, Int?)] = [(0, 136), (136, 150), (150, 157), (157, 168), (168, nil)]
        let heart = zones(bounds, bounds.map { low, high in Double(lived.count { $0 >= Double(low) && $0 < Double(high ?? .max) }) / Double(lived.count) })
        let power = id == "rode" ? #","power":{"normalized":108,"zones":[\#(zones([(0, 95), (95, 130), (130, 156), (156, 182), (182, 208), (208, nil)], [0.33, 0.65, 0.02, 0, 0, 0]))]}"# : ""
        let hasPath = ["ran", "hiked", "raced", "played"].contains(id)
        return try JSONDecoder().decode(V1ActivityStreamPayload.self, from: Data(#"""
        {"available":true,"path":\#(hasPath ? "[" + path.joined(separator: ",") + "]" : "null"),"samples":[\#(samples.joined(separator: ","))],
         "stats":{"totalDistance":\#(metres),"avgSpeed":null,"totalAscent":null},"analysis":{"hr":{"zones":[\#(heart)],"decouplingPct":0.4}\#(power)}}
        """#.utf8))
    }
}

struct SteelDemoActivities: ActivityServing, ActivityMutating {
    let state: SteelDemo

    func activities(token _: String) async throws -> [V1ActivityListItem] {
        guard state != .empty else { return [] }
        let morning = Calendar.current.startOfDay(for: .now).addingTimeInterval(7.5 * 3_600)
        func ago(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: -days, to: morning) ?? morning }
        var done = [V1ActivityListItem(id: "ride", type: .bike, date: ago(2), title: String(localized: "Vélo, tempo"), duration: 4_500, load: 62, rpe: 6)]
        if state == .done || state == .day {
            done.append(V1ActivityListItem(id: "easy", type: .bike, date: ago(0), title: String(localized: "Vélo"), duration: 1_500, load: 18, rpe: 2))
        }
        if state == .week {
            let read = V1PlannedSessionAnalysis(complianceScore: 75, verdict: "SHORTER", summary: nil, remarks: nil, strengths: nil, improvements: nil, scoreTags: nil, recommendation: nil, physicalReassessments: nil)
            done.append(V1ActivityListItem(id: "ran", type: .run, date: ago(0), title: String(localized: "Tempo"), duration: 2_412, load: 47, rpe: 4, distanceM: 7_410, plannedSession: .init(id: "asked", title: SteelDemo.said("Course · Tempo"), analysis: read)))
        }
        if state == .ran || state == .done { done.append(V1ActivityListItem(id: "ran", type: .run, date: ago(0), title: String(localized: "Tempo"), duration: 2_412, load: 47, rpe: 4, distanceM: 7_410)) }
        if state == .chained {
            done.append(V1ActivityListItem(id: "rode", type: .bike, date: ago(0), title: String(localized: "Vélo"), duration: 3_600, load: 45, rpe: 4, distanceM: 28_000))
            done.append(V1ActivityListItem(id: "ran", type: .run, date: ago(0).addingTimeInterval(3_724), title: String(localized: "Course"), duration: 900, load: 18, rpe: 6, distanceM: 2_800))
        }
        if state == .season {
            done.append(V1ActivityListItem(id: "raced", type: .triathlon, date: ago(73), title: "Triathlon de Versailles", duration: 20_400, load: 310, rpe: 9))
            done.append(V1ActivityListItem(id: "ran", type: .run, date: ago(2), title: SteelDemo.said("Foulées de Noël"), duration: 2_781, load: 60, rpe: 8, distanceM: 10_000))
            done.append(V1ActivityListItem(id: "swam", type: .swim, date: ago(8), title: String(localized: "Natation"), duration: 2_700, rpe: 5, distanceM: 2_200))
            done.append(V1ActivityListItem(id: "lifted", type: .strength, date: ago(7), title: String(localized: "Renfo"), duration: 1_812, rpe: 6))
        }
        if state == .session {
            done.append(V1ActivityListItem(id: "walk", type: .hike, date: ago(0), title: String(localized: "Marche"), duration: 1_440, distanceM: 1_900))
            done.append(V1ActivityListItem(id: "jog", type: .run, date: ago(0), title: String(localized: "Course"), duration: 2_280, distanceM: 7_000))
        }
        done.append(V1ActivityListItem(id: "before", type: .run, date: ago(9), title: String(localized: "Tempo"), duration: 2_213, load: 41, rpe: 6, distanceM: 6_297))
        for past in 1...7 { done.append(V1ActivityListItem(id: "a\(past)", type: .run, date: ago(7 * past + 1), duration: 6_000, load: 70)) }
        return done
    }

    func activity(id: String, token _: String) async throws -> V1ActivityDetail { try await SteelDemoRecording.detail(id) }
    func activityStream(id: String, token _: String) async throws -> V1ActivityStreamPayload { try await SteelDemoRecording.stream(id) }
    func multisportStreams(id: String, token _: String) async throws -> [V1MultisportLegStream] {
        var legs: [V1MultisportLegStream] = []
        for (leg, own) in zip(try await SteelDemoRecording.detail(id).multisportLegs.filter { $0.kind != "transition" }, ["swam", "rode", "ran"]) {
            legs.append(V1MultisportLegStream(leg: leg, stream: try await SteelDemoRecording.stream(own)))
        }
        return legs
    }
    func generateNarrative(id _: String, token _: String) async throws -> V1ActivityDetail { throw SharpitAPIError.server }
    func createActivity(_: [String: JSONValue], token _: String) async throws -> String { "lifted" }
    func updateActivity(id _: String, fields _: [String: JSONValue], token _: String) async throws {}
    func deleteActivity(id _: String, token _: String) async throws {}
    func updateSubjective(id _: String, rpe _: Double?, feeling _: String?, token _: String) async throws {}
}

/// A chain judged once, that forgets what it is told.
struct SteelDemoEvaluations: BrickEvaluationServing {
    func evaluation(brickGroupId: String, token _: String) async throws -> V1BrickEvaluation? {
        V1BrickEvaluation(brickGroupId: brickGroupId, rpe: 8, transitionRating: 5)
    }
    func save(_: V1BrickEvaluation, token _: String) async throws {}
}

struct SteelDemoStatus: ActivityStatusServing {
    let isSick: Bool

    func activityStatus(token _: String) async throws -> V1ActivityStatusStore {
        V1ActivityStatusStore(status: isSick ? .sick : .active, retention: .untilModified)
    }
    func setActivityStatus(_ write: V1ActivityStatusWrite, token _: String) async throws -> V1ActivityStatusStore {
        V1ActivityStatusStore(status: write.status, retention: .untilModified)
    }
    func activityStatusDays(from: String, to _: String, token _: String) async throws -> [V1ActivityStatusDay] { [V1ActivityStatusDay(day: from, status: .active)] }
    func setActivityStatus(_ status: ActivityStatusId, on day: String, token _: String) async throws -> V1ActivityStatusDay {
        V1ActivityStatusDay(day: day, status: status)
    }
}

struct SteelDemoWellness: WellnessServing {
    func wellnessCheckin(trainingDayId _: String, token _: String) async throws -> V1WellnessCheckin {
        // With `-SharpitSteelFace 5,4,8,4`, that morning was told.
        let said = UserDefaults.standard.string(forKey: "SharpitSteelFace")?.split(separator: ",").compactMap { Int($0) } ?? []
        return V1WellnessCheckin(completed: said.count == 4, entry: said.count == 4 ? V1WellnessEntry(mood: said[0], energyLevel: said[1], perceivedSoreness: said[2], stressLevel: said[3], notes: nil) : nil)
    }
    func wellnessCheckinStatus(token _: String) async throws -> V1WellnessCheckinStatus { V1WellnessCheckinStatus(localDate: "", completed: false) }
    func submitWellnessCheckin(_: V1WellnessEntry, trainingDayId _: String, token _: String) async throws -> V1WellnessSubmitResponse { throw SharpitAPIError.server }
}
#endif
