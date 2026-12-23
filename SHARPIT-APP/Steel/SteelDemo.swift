#if DEBUG
import ClerkKit
import SwiftUI

/// The steel pages on a made-up week, without an account, to lay them beside their mock-ups:
/// `-SharpitSteelDemo day|week|rest|sick|empty|offline|proposal|done`.
enum SteelDemo: String {
    case day, week, rest, sick, empty, offline, proposal, done

    static var requested: SteelDemo? {
        UserDefaults.standard.string(forKey: "SharpitSteelDemo").flatMap(SteelDemo.init(rawValue:))
    }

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

    var body: some View {
        SteelShell(
            sharpit: SteelDemoDay(state: state), sessions: SteelDemoPlan(state: state), activities: SteelDemoActivities(state: state),
            status: SteelDemoStatus(isSick: state == .sick), wellness: SteelDemoWellness(), trips: SteelDemoTrips(),
            tokenProvider: { "demo" }, modelContext: nil
        ) { tab in
            Text(verbatim: "\(tab)").frame(maxWidth: .infinity, maxHeight: .infinity).background(.background)
        }
        .environment(router)
        .environment(toastCenter)
        .environment(Clerk.shared)
        .environment(\.locale, AppLanguage.locale)
        .task { if state == .week { router.select(.plan) } }
    }
}

private struct SteelDemoDay: SteelDayServing {
    let state: SteelDemo

    func today(trainingDayId: String, token: String) async throws -> V1TodayResponse {
        if state == .offline { throw SharpitAPIError.transport }
        var day = try await FixtureTodayClient().today(trainingDayId: trainingDayId, token: token)
        day.verdict.instruction = String(localized: "Ta nuit a été courte, reste facile.")
        if state == .empty { day.empty = V1TodayEmpty(title: "", message: nil, code: .noContent, webURL: "") }
        if state == .proposal {
            day.morningProposal = V1TodayMorningProposal(
                decisionId: "d", sessionId: "tempo", direction: .down, changeSummary: String(localized: "Tempo raccourci à 12 min"),
                why: String(localized: "Ta nuit a été courte."), from: .init(durationMin: 40), to: .init(durationMin: 30)
            )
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
        guard state != .empty, let effort = await ScreenDemoHost.effort else { throw SharpitAPIError.server }
        return effort
    }

    func nutrition(trainingDayId _: String, token _: String) async throws -> V1NutritionResponse { throw SharpitAPIError.server }
}

/// A week around today: one session missed, one done, today's, and the ones ahead. An edit is kept,
/// so a session moved stays where it was put.
private actor SteelDemoPlan: SteelPlanServing {
    private var sessions: [V1PlannedSessionItem]

    init(state: SteelDemo) {
        sessions = Self.week(state)
    }

    func plannedSessions(from: Date, to: Date, token _: String) async throws -> [V1PlannedSessionItem] {
        sessions.filter { $0.date >= from && $0.date <= to }
    }

    func link(sessionId _: String, activityId _: String?, token _: String) async throws {}
    func createSession(_: PlannedSessionFields, token _: String) async throws -> V1PlannedSessionItem { throw SharpitAPIError.server }
    func deleteSession(id: String, token _: String) async throws { sessions.removeAll { $0.id == id } }

    func updateSession(id: String, fields: PlannedSessionFields, token _: String) async throws -> V1PlannedSessionItem {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { throw SharpitAPIError.server }
        var kept = sessions[index]
        if case .string(let day)? = fields.values["date"], let date = TrainingDayId.date(String(day.prefix(10))) {
            kept = await kept.moved(to: date)
        }
        sessions[index] = kept
        return kept
    }

    private static func week(_ state: SteelDemo) -> [V1PlannedSessionItem] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        func step(_ kind: String, _ minutes: Double, _ label: String, _ target: String? = nil) -> V1PlannedSessionStep {
            V1PlannedSessionStep(key: "\(kind)-\(label)", label: label, target: target, kind: kind, seconds: minutes * 60)
        }
        let tempo = V1PlannedSessionBreakdown(steps: [
            step("warmup", 10, "10 min"), step("interval", 22, "22 min", "5:20 à 5:38"), step("cooldown", 8, "8 min"),
        ])
        let long = V1PlannedSessionBreakdown(steps: [
            step("warmup", 10, "10 min"), step("steady", 50, "50 min", "5:38 à 6:48"), step("cooldown", 5, "5 min"),
        ])
        var week = [
            V1PlannedSessionItem(id: "mobility", date: day(-1), title: String(localized: "Mobilité"), type: "OTHER", durationMin: 30),
            V1PlannedSessionItem(id: "long", date: day(1), startTime: "12:45", title: String(localized: "Sortie longue"), type: "RUN", durationMin: 65, intensity: "ENDURANCE", load: 60, breakdown: long, isKey: true),
            V1PlannedSessionItem(id: "swim", date: day(2), startTime: "18:00", title: String(localized: "Natation"), type: "SWIM", durationMin: 45, intensity: "THRESHOLD", load: 40),
        ]
        if state != .rest, state != .done {
            week.append(V1PlannedSessionItem(
                id: "tempo", date: today, startTime: "18:30", title: String(localized: "Tempo"), type: "RUN", durationMin: 40,
                intensity: "THRESHOLD", load: 55, breakdown: tempo, isKey: true
            ))
        }
        for past in 1...7 {
            week.append(V1PlannedSessionItem(id: "p\(past)", date: day(-7 * past), type: "RUN", durationMin: 120 + past * 17, load: 90))
        }
        return state == .empty ? [] : week
    }
}

private extension V1PlannedSessionItem {
    func moved(to day: Date) -> V1PlannedSessionItem {
        var draft = PlannedSessionDraft(session: self)
        draft.day = day
        return applying(draft)
    }
}

private struct SteelDemoActivities: ActivityServing {
    let state: SteelDemo

    func activities(token _: String) async throws -> [V1ActivityListItem] {
        guard state != .empty else { return [] }
        let morning = Calendar.current.startOfDay(for: .now).addingTimeInterval(7.5 * 3_600)
        func ago(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: -days, to: morning) ?? morning }
        var done = [V1ActivityListItem(id: "ride", type: .bike, date: ago(2), title: String(localized: "Vélo, tempo"), duration: 4_500, load: 62, rpe: 6)]
        if state == .done || state == .day {
            done.append(V1ActivityListItem(id: "easy", type: .bike, date: ago(0), title: String(localized: "Vélo"), duration: 1_500, load: 18, rpe: 2))
        }
        for past in 1...7 { done.append(V1ActivityListItem(id: "a\(past)", type: .run, date: ago(7 * past + 1), duration: 6_000, load: 70)) }
        return done
    }

    func activity(id _: String, token _: String) async throws -> V1ActivityDetail { throw SharpitAPIError.server }
    func activityStream(id _: String, token _: String) async throws -> V1ActivityStreamPayload { throw SharpitAPIError.server }
    func generateNarrative(id _: String, token _: String) async throws -> V1ActivityDetail { throw SharpitAPIError.server }
    func updateSubjective(id _: String, rpe _: Double?, feeling _: String?, token _: String) async throws {}
}

private struct SteelDemoStatus: ActivityStatusServing {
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

private struct SteelDemoWellness: WellnessServing {
    func wellnessCheckin(trainingDayId _: String, token _: String) async throws -> V1WellnessCheckin { throw SharpitAPIError.server }
    func wellnessCheckinStatus(token _: String) async throws -> V1WellnessCheckinStatus { V1WellnessCheckinStatus(localDate: "", completed: false) }
    func submitWellnessCheckin(_: V1WellnessEntry, trainingDayId _: String, token _: String) async throws -> V1WellnessSubmitResponse { throw SharpitAPIError.server }
}

private struct SteelDemoTrips: CoachMemoryServing {
    func snapshot(token _: String) async throws -> CoachMemorySnapshot {
        CoachMemorySnapshot(entries: [
            CoachMemoryEntry(type: .travel, label: "Annecy", startDate: .now.addingTimeInterval(-86_400), endDate: .now.addingTimeInterval(86_400), trainingConstraint: .reduced),
        ], activeId: nil, profileContext: "")
    }
    func saveProfileContext(_: String, token _: String) async throws {}
    func createEntry(_: CreateCoachMemoryInput, token _: String) async throws -> CoachMemoryEntry { throw SharpitAPIError.server }
    func updateEntry(id _: String, _: CreateCoachMemoryInput, token _: String) async throws -> CoachMemoryEntry { throw SharpitAPIError.server }
    func deleteEntry(id _: String, token _: String) async throws {}
}
#endif
