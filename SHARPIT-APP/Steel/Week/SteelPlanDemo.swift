#if DEBUG
import SwiftUI

/// The coach's work on the plan, made up: its questions, its changes, a week asked, being written, and written.
enum SteelPlanDemo {
    static func page(_ state: SteelDemo) -> AnyView? {
        switch state {
        case .adjusting, .adjusted: AnyView(SteelAdjustDemo(isAsked: state == .adjusting))
        case .filling, .writing, .filled: AnyView(SteelFillDemo(state: state))
        case .whole: AnyView(SteelWholeDemo())
        case .linking: AnyView(SteelRacePage(linked: nil, date: .now, read: { try await SteelDemoGoals().goals(token: "demo") }) { _ in })
        default: nil
        }
    }

    nonisolated static func day(_ offset: Int) -> String {
        TrainingDayId.today(now: Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now)
    }
}

private struct SteelWholeDemo: View {
    @State private var item: V1PlannedSessionItem?

    var body: some View {
        ZStack {
            if let item {
                let draft = PlannedSessionDraft(session: item)
                SteelSheetRoot { SteelWholeSessionPage(item: item, original: draft, shown: draft, tokenProvider: { "demo" }) { _ in } }
            }
        }
        .task { item = try? await SteelDemoPlan(state: .session).plannedSessions(from: .distantPast, to: .distantFuture, token: "demo").first { $0.id == "tempo" } }
    }
}

private struct SteelAdjustDemo: View {
    @State private var store: PlanAdjustmentStore

    init(isAsked: Bool) { _store = State(initialValue: PlanAdjustmentStore(client: SteelDemoAdapter(isAsked: isAsked), tokenProvider: { "demo" })) }

    var body: some View { SteelAdjustPage(store: store) {} }
}

private struct SteelFillDemo: View {
    let state: SteelDemo
    @State private var store: PlanGenerationStore

    init(state: SteelDemo) {
        self.state = state
        _store = State(initialValue: PlanGenerationStore(plan: SteelDemoWriter(state: state), goalClient: SteelDemoGoals(), defaults: UserDefaults(suiteName: "steel-demo") ?? .standard, tokenProvider: { "demo" }))
    }

    var body: some View {
        SteelFillPage(store: store) {}.task { if state != .filling { store.start() } }
    }
}

private struct SteelDemoAdapter: PlanAdjustmentServing {
    let isAsked: Bool

    func adaptPlan(days _: Int, focus _: String?, answers: [V1AdaptAnswer], token _: String, onReasoning _: @escaping @Sendable (String) -> Void) async throws -> V1AdaptPlanResult {
        try await Task.sleep(for: .seconds(4))
        if isAsked, answers.isEmpty {
            return V1AdaptPlanResult(summary: "", changes: [], questions: [
                .init(question: "Ta douleur au genou est là en courant ?", choices: ["Oui, dès le début", "Après 30 minutes", "Seulement après"]),
                .init(question: "Tu peux rouler ?", choices: ["Oui, sans gêne", "Non"]),
            ])
        }
        return V1AdaptPlanResult(summary: "Ton genou a besoin de trois jours sans impact. Je garde ton volume à vélo.", changes: [
            V1AdaptChange(action: .modify, date: SteelPlanDemo.day(1), type: .run, title: "Endurance 9 km", durationMin: 30, reason: "Plus courte, sur du plat."),
            V1AdaptChange(action: .remove, date: SteelPlanDemo.day(2), type: .run, title: "Tempo", durationMin: 40, reason: "Trop d’impact avec une douleur à 4 sur 10."),
            V1AdaptChange(action: .add, date: SteelPlanDemo.day(3), type: .bike, title: "Vélo tranquille", durationMin: 60, reason: "Pour garder ton fond sans toucher au genou."),
        ])
    }

    func applyAdjustments(_: [V1AdaptChange], token _: String) async throws { try await Task.sleep(for: .seconds(1)) }
}

private nonisolated struct SteelDemoWriter: CoachPlanServing, PlanJobServing {
    let state: SteelDemo

    func generateWeek(days _: Int, goalId _: String?, focus _: String?, startDate _: Date?, token _: String, onDraft _: @escaping @Sendable ([V1GeneratedSession]) -> Void) async throws -> V1GeneratedPlan { try week() }
    func insertWeek(_: [V1GeneratedSession], goalId _: String?, token _: String) async throws { try await Task.sleep(for: .seconds(1)) }
    func latestPlanJob(token _: String) async throws -> V1PlanJob? { nil }
    func planJob(id _: String, token _: String) async throws -> V1PlanJob? { try job() }
    func startWeekJob(days _: Int, goalId _: String?, focus _: String?, startDate _: Date?, token _: String) async throws -> V1PlanJob { try job() }

    private func job() throws -> V1PlanJob {
        let facts = [V1PlanFact(kind: .load, value: 212), V1PlanFact(kind: .recovery, value: 86), V1PlanFact(kind: .targetLoad, value: 260)]
        return state == .writing
            ? V1PlanJob(id: "demo", status: "running", stage: .writing, facts: facts, updatedAt: .now, drafts: Array(try week().sessions.prefix(2)))
            : V1PlanJob(id: "demo", status: "ready", facts: facts, updatedAt: .now, plan: try week())
    }

    private func week() throws -> V1GeneratedPlan {
        func session(_ day: Int, _ type: String, _ title: String, _ minutes: Int, _ load: Int, at time: String, isKey: Bool = false) -> String {
            #"{"dayOffset":\#(day),"date":"\#(SteelPlanDemo.day(day))","startTime":"\#(time)","type":"\#(type)","intensity":"ENDURANCE","title":"\#(title)","description":"Reste à l’aise, tu dois pouvoir parler.","durationMin":\#(minutes),"load":\#(load),"key":\#(isKey)}"#
        }
        let sessions = [
            session(0, "RUN", "Endurance", 45, 42, at: "18:30"), session(1, "STRENGTH", "Renfo jambes", 40, 0, at: "12:30"),
            session(3, "BIKE", "Tempo", 75, 88, at: "18:00", isKey: true), session(5, "SWIM", "Technique", 45, 38, at: "12:30"),
            session(6, "RUN", "Sortie longue", 90, 92, at: "09:00", isKey: true),
        ]
        let gate = (0..<sessions.count).map { $0 == 3 ? #"{"status":"REJECTED","findings":[{"severity":"REJECTED","rationale":"Trop près de ta séance de la veille."}]}"# : #"{"status":"ACCEPTED","findings":[]}"# }
        return try JSONDecoder().decode(V1GeneratedPlan.self, from: Data(#"{"summary":"Deux séances clés, et deux jours légers autour.","sessions":[\#(sessions.joined(separator: ","))],"gate":{"sessions":[\#(gate.joined(separator: ","))]}}"#.utf8))
    }
}
#endif
