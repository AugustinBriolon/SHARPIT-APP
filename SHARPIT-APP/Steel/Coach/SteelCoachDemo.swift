#if DEBUG
import SwiftUI

/// The coach without an account: a thread for each thing an answer can carry, what it keeps, and a live
/// answer to any question.
enum SteelCoachDemo {
    private static let states: Set<SteelDemo> = [
        .coach, .talked, .plated, .logged, .drawn, .cards, .asked, .answering, .barred, .talks, .kept, .keeping, .leaving, .reminding, .trips,
    ]

    static func page(_ state: SteelDemo) -> AnyView? { states.contains(state) ? AnyView(SteelCoachDemoPage(state: state)) : nil }

    static func services(_ state: SteelDemo = .coach) -> SteelCoachServices {
        SteelCoachServices(chat: SteelDemoChat(), conversations: SteelDemoTalks(), quota: SteelDemoQuota(isPro: state != .barred), turns: nil, feedback: SteelDemoFeedback(), checkIns: SteelDemoCheckIns())
    }

    static func store(_ state: SteelDemo = .coach) -> SteelCoachStore {
        SteelCoachStore(
            services: services(state), memory: SteelDemoMemory(isCrossed: state == .trips), sessions: SteelDemoPlan(state: .week), activities: SteelDemoActivities(state: .week), tokenProvider: { "demo" }, modelContext: nil
        )
    }

    nonisolated static func json(_ text: String) -> JSONValue { (try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))) ?? .null }

    nonisolated static func text(_ words: String) -> JSONValue { .object(["type": .string("text"), "text": .string(SteelDemo.said(words))]) }

    nonisolated static let proposal = json(#"""
    {"type":"tool-updatePlannedSession","toolCallId":"change","state":"approval-requested","approval":{"id":"yes"},"input":{"id":"tempo","title":"\#(SteelDemo.said("Course · Tempo"))","type":"RUN","durationMin":30,"intensity":"TEMPO","startTime":"18:00",
     "endurancePrescription":{"blocks":[{"steps":[{"kind":"warmup","minutes":10,"effort":"ENDURANCE"}]},{"steps":[{"kind":"interval","minutes":12,"effort":"TEMPO"}]},{"steps":[{"kind":"cooldown","minutes":8,"effort":"RECOVERY"}]}]}}}
    """#)

    nonisolated static let removal = json(#"{"type":"tool-deletePlannedSession","toolCallId":"drop","state":"approval-requested","approval":{"id":"drop-yes"},"input":{"id":"tempo","title":"Course · Tempo","date":"2026-12-23"}}"#)
}

private struct SteelCoachDemoPage: View {
    let state: SteelDemo
    @State private var store: SteelCoachStore
    @State private var bodily = SteelBodyDemo.store()
    @State private var isReady = false
    @Environment(ShellRouter.self) private var router

    init(state: SteelDemo) {
        self.state = state
        _store = State(initialValue: SteelCoachDemo.store(state))
    }

    var body: some View {
        ZStack { if isReady { page } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .steelPage()
            .task {
                // The page puts itself together once its tab is come to.
                router.select(.coach)
                await bodily.zones.load()
                let days = (from: Date.now.addingTimeInterval(-7 * 86_400), to: Date.now.addingTimeInterval(7 * 86_400))
                let planned = (try? await SteelDemoPlan(state: .week).plannedSessions(from: days.from, to: days.to, token: "demo")) ?? []
                store.planned = { id in planned.first { $0.id == id } }
                await store.memory.load()
                await store.history.load()
                await store.talk.refreshQuota()
                if [.talked, .plated, .logged, .drawn, .cards, .asked].contains(state) { await store.talk.open(conversationId: state.rawValue) }
                isReady = true
                guard state == .answering else { return }
                try? await Task.sleep(for: .seconds(1.5))
                store.talk.draft = "Je fais quoi cette semaine ?"
                await store.talk.send()
            }
    }

    @ViewBuilder
    private var page: some View {
        switch state {
        case .talks: SteelTalksPage(store: store)
        case .kept: SteelMemoryPage(store: store, pains: bodily.zones.zones?.openPains ?? []) {}
        case .keeping: SteelRememberPage(memory: store.memory) {}
        case .leaving: SteelRememberPage(memory: store.memory, entry: store.memory.entries.first { $0.type == .travel })
        case .reminding: SteelReminderPage(store: store.checkIns)
        case .trips: SteelTripsPage(memory: store.memory)
        default:
            SteelCoachPage(
                store: store, facts: SteelCoachFacts(
                    hour: 7.33, pain: .init(name: "Genou gauche", levels: [4, 4, 3, 3, 2, 1, 1, 0], since: .now.addingTimeInterval(-10 * 86_400)), session: .init(id: "tempo", name: "Tempo", hour: 18)
                ),
                food: bodily.food, pains: bodily.zones.zones?.openPains ?? [], open: { _ in }, wayBack: SteelWayBack(tab: .today, tabs: [.today, .plan, .activity, .body]) {})
        }
    }
}

private struct SteelDemoTalks: CoachConversationServing {
    func conversations(token _: String) async throws -> [CoachConversationSummary] {
        let talks: [(String, String, Double)] = [
            ("talked", "Je garde le tempo ?", 0.01), ("trip", "Que faire pendant mon déplacement ?", 1.2), ("back", "Mes épaules enroulées", 2.4), ("week", "Bilan de la semaine", 3.1), ("swim", "Natation, bien poser le bras", 12), ("race", "Reprendre après Versailles", 21),
        ]
        return talks.map { CoachConversationSummary(id: $0.0, title: SteelDemo.said($0.1), updatedAt: .now.addingTimeInterval(-$0.2 * 86_400)) }
    }

    func conversation(id: String, token _: String) async throws -> CoachConversation {
        func asked(_ text: String, _ context: CoachDiscussContext? = nil, photo: Bool = false) -> CoachMessage { CoachMessage(role: .user, text: SteelDemo.said(text), context: context, hadPhoto: photo) }
        func said(_ parts: JSONValue...) -> CoachMessage { CoachMessage(role: .assistant, text: CoachUIParts.text(in: parts), parts: parts) }
        let messages: [CoachMessage] = switch id {
        case "plated":
            [asked("C’est bon pour ce soir ?", photo: true), said(.object(["type": .string("data-meal"), "id": .string("m"), "data": SteelCoachDemo.json(Self.plate)]), SteelCoachDemo.text("Parfait avant ton tempo. Ajoute un peu de pain si tu pars dans moins de deux heures."))]
        case "logged":
            [asked("Ajoute mon déjeuner : riz, poulet, haricots"), said(SteelCoachDemo.json(Self.lunch))]
        case "drawn":
            [asked("Fais-moi une séance au seuil"), said(SteelCoachDemo.text("Voilà de quoi relever ton seuil."), SteelCoachDemo.json(Self.workout), SteelCoachDemo.json(Self.next))]
        case "cards":
            [asked("Fais le point"), said(SteelCoachDemo.json(DemoDataset.coachDayScores)), asked("Et ce que j’ai mangé ?"), said(SteelCoachDemo.json(DemoDataset.coachNutritionDay)), asked("Ma charge ?"), said(SteelCoachDemo.json(DemoDataset.coachTrainingLoad)), asked("Ma semaine ?"), said(SteelCoachDemo.json(DemoDataset.coachWeekAhead), SteelCoachDemo.removal)]
        case "asked":
            [asked("Je pars en week-end"), said(SteelCoachDemo.json(#"{"type":"tool-askQuestions","toolCallId":"q","state":"output-available","output":{"ok":true,"schemaVersion":1},"input":{"questions":[{"question":"Tu auras un vélo ?","choices":["Oui","Non","Peut-être"]}]}}"#))]
        default:
            [asked("Comment était ma nuit ?"), said(SteelCoachDemo.json(DemoDataset.coachSleepVsReadiness), SteelCoachDemo.text("Agitée : tu as passé 1 h 36 éveillé. Ta forme tient, mais ne force pas ce soir.")),
             asked("Jambes lourdes, je garde le tempo ?", CoachDiscussContext(target: .plannedSession(sessionId: "tempo"), label: SteelDemo.said("Tempo, ce soir"))), said(SteelCoachDemo.text("Oui, mais plus court. Douze minutes de tempo suffisent."), SteelCoachDemo.proposal)]
        }
        return CoachConversation(id: id, messages: messages)
    }

    func create(messages _: [CoachMessage], token _: String) async throws -> String { "new" }
    func delete(id _: String, token _: String) async throws {}

    private static let plate = #"""
    {"dishes":[{"name":"Saumon, pommes de terre, champignons","items":[
      {"name":"Saumon vapeur","grams":150,"kcal":293,"protein":33,"carbs":0,"fat":18,"per100g":{"kcal":195,"protein":22,"carbs":0,"fat":12},"product":null,"match":"generic","source":"ciqual","confidence":"high"},
      {"name":"Pommes de terre","grams":100,"kcal":93,"protein":2,"carbs":20,"fat":0.1,"per100g":{"kcal":93,"protein":2,"carbs":20,"fat":0.1},"product":null,"match":"generic","source":"ciqual","confidence":"high"},
      {"name":"Champignons","grams":20,"kcal":6,"protein":0.6,"carbs":0.6,"fat":0.1,"per100g":{"kcal":30,"protein":3,"carbs":3,"fat":0.5},"product":null,"match":null,"source":"estimate","confidence":"low"}]}],"items":[]}
    """#
    private static let lunch = #"""
    {"type":"tool-logFoods","toolCallId":"food","state":"approval-requested","approval":{"id":"food-yes"},"input":{"date":"2026-12-23","meal":"LUNCH","items":[{"name":"Riz basmati cuit","grams":180,"kcalPer100g":130,"proteinPer100g":2.7,"carbsPer100g":28,"fatPer100g":0.3},{"name":"Blanc de poulet grillé","grams":150,"kcalPer100g":165,"proteinPer100g":31,"carbsPer100g":0,"fatPer100g":3.6},{"name":"Haricots verts","grams":120,"kcalPer100g":31,"proteinPer100g":2.2,"carbsPer100g":5,"fatPer100g":0.2}]}}
    """#
    private static let workout = #"""
    {"type":"tool-presentWorkout","toolCallId":"w","state":"output-available","output":{"ok":true,"schemaVersion":1},"input":{"type":"RUN","title":"6 × 1 000 m au seuil","purpose":"Relever ton seuil à six semaines du semi, sur des jambes fraîches.","intensity":"THRESHOLD","durationMin":65,"load":72,
     "endurancePrescription":{"blocks":[{"steps":[{"kind":"warmup","minutes":15,"effort":"ENDURANCE"}]},{"times":6,"steps":[{"kind":"interval","meters":1000,"effort":"THRESHOLD","notes":"Régulier, pas plus vite au dernier."},{"kind":"recovery","minutes":2,"effort":"RECOVERY"}]},{"steps":[{"kind":"cooldown","minutes":10,"effort":"RECOVERY"}]}]},"warnings":["Ton mollet était sensible mardi : arrête au moindre pincement."]}}
    """#
    private static let next = #"{"type":"tool-suggestFollowUps","toolCallId":"n","state":"output-available","output":{"ok":true,"schemaVersion":1},"input":{"suggestions":["Et si je n’ai que 45 minutes ?","Je peux la faire sur tapis ?"]}}"#
}

/// Reads the plan, then writes at a reading pace; answers a yes by saying the change is done.
private struct SteelDemoChat: CoachChatServing {
    func reply(to request: CoachChatRequest, token _: String) -> AsyncThrowingStream<JSONValue, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                func send(_ text: String, after wait: Int) async {
                    try? await Task.sleep(for: .milliseconds(wait))
                    continuation.yield(SteelCoachDemo.json(text))
                }
                if request.latest?.role == .assistant {
                    let id = request.latest?.parts?.last?["toolCallId"]?.string ?? "change"
                    await send(#"{"type":"tool-output-available","toolCallId":"\#(id)","output":{"ok":true,"title":"Course · Tempo","date":"2026-12-23"}}"#, after: 900)
                    return continuation.finish()
                }
                await send(#"{"type":"start","messageId":"live-\#(UUID().uuidString)"}"#, after: 900)
                await send(#"{"type":"start-step"}"#, after: 10)
                if case .morningBrief? = request.latest?.context?.target {
                    await send(#"{"type":"text-start","id":"t"}"#, after: 700)
                    for word in SteelDemo.said("Alors on monte à 35. Si ton cœur passe 165, coupe le tempo et rentre en trottinant.").split(separator: " ") {
                        try? await Task.sleep(for: .milliseconds(60))
                        continuation.yield(.object(["type": .string("text-delta"), "id": .string("t"), "delta": .string("\(word) ")]))
                    }
                    await send(#"{"type":"text-end","id":"t"}"#, after: 10)
                    await send(#"{"type":"tool-input-available","toolCallId":"set","toolName":"setMorningLength","input":{"durationMin":35}}"#, after: 200)
                    await send(#"{"type":"tool-output-available","toolCallId":"set","output":{"ok":true,"durationMin":35}}"#, after: 100)
                    return continuation.finish()
                }
                await send(#"{"type":"tool-input-available","toolCallId":"plan","toolName":"listPlannedSessions","input":{}}"#, after: 900)
                await send(#"{"type":"tool-output-available","toolCallId":"plan","output":{"ok":true}}"#, after: 1_000)
                await send(#"{"type":"text-start","id":"t"}"#, after: 700)
                let answer = "Garde ton plan, il est bien posé. Ta charge monte **doucement** et tes nuits suivent.\n\n- Mercredi : ton tempo, douze minutes tenues\n- Vendredi : une nage facile\n- Dimanche : la sortie longue, sans regarder l’allure\n\nSi tes jambes restent lourdes jeudi, dis-le-moi : on enlèvera la nage avant de toucher à dimanche. C’est la seule séance de la semaine qui compte vraiment pour ta course, le reste sert à y arriver frais. Pense à manger dans l’heure qui suit, surtout après le tempo, et à te coucher avant 23 h samedi."
                for word in answer.split(separator: " ", omittingEmptySubsequences: false) {
                    try? await Task.sleep(for: .milliseconds(60))
                    continuation.yield(.object(["type": .string("text-delta"), "id": .string("t"), "delta": .string("\(word) ")]))
                }
                await send(#"{"type":"text-end","id":"t"}"#, after: 10)
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

private struct SteelDemoQuota: CoachQuotaServing {
    let isPro: Bool

    func quota(token _: String) async throws -> V1CoachQuota {
        isPro ? V1CoachQuota(isPro: true, dailyQuestions: 62, remainingQuestions: 38, usedRatio: 0.39, retryAfterSeconds: nil) : V1CoachQuota(isPro: false, dailyQuestions: 0, remainingQuestions: 0, usedRatio: 1, retryAfterSeconds: nil)
    }
}

private struct SteelDemoFeedback: CoachAnswerFeedbackServing {
    func send(conversationId _: String, messageId _: String, reason _: CoachAnswerFeedbackReason, token _: String) async throws {}
}

private actor SteelDemoCheckIns: CoachCheckInServing {
    private var kept = [
        V1CoachCheckIn(id: "back", instruction: "Comment va mon dos ?", moment: .morning, weekdays: [1], once: false, active: true),
        V1CoachCheckIn(id: "long", instruction: "Suis-je prêt pour ma sortie longue ?", moment: .midday, weekdays: [5], once: false, active: false),
    ]

    func checkIns(token _: String) async throws -> [V1CoachCheckIn] { kept }
    func create(_ draft: CoachCheckInDraft, token _: String) async throws -> V1CoachCheckIn {
        let made = V1CoachCheckIn(id: UUID().uuidString, instruction: draft.instruction, moment: draft.moment, weekdays: draft.weekdays.sorted(), once: draft.once, active: true)
        kept.append(made)
        return made
    }
    func setActive(id _: String, active _: Bool, token _: String) async throws {}
    func delete(id: String, token _: String) async throws { kept.removeAll { $0.id == id } }
}

/// What the coach keeps of the made-up athlete; written to while the page lives.
actor SteelDemoMemory: CoachMemoryServing {
    private var words = "Je cours rarement le lundi, je nage en bassin de 25 m, et je veux finir Bayman en 12 h."
    private var entries = [
        CoachMemoryEntry(id: "trip", type: .travel, label: "Annecy", locationLabel: "Annecy", startDate: .now.addingTimeInterval(-86_400), endDate: .now.addingTimeInterval(86_400), trainingConstraint: .reduced, isActive: true),
        CoachMemoryEntry(id: "next", type: .travel, locationLabel: "Lyon", startDate: .now.addingTimeInterval(39 * 86_400), endDate: .now.addingTimeInterval(53 * 86_400), allowedDisciplines: ["RUN", "STRENGTH", "MOBILITY"]),
        CoachMemoryEntry(id: "class", type: .constraint, label: "Garde des enfants", startDate: .now.addingTimeInterval(6 * 86_400), endDate: .now.addingTimeInterval(8 * 86_400), trainingConstraint: .reduced),
        CoachMemoryEntry(id: "legs", type: .note, startDate: .now, endDate: .distantFuture, note: "Jambes lourdes le lendemain d’une sortie longue"),
        CoachMemoryEntry(id: "early", type: .preference, startDate: .now, endDate: .distantFuture, note: "Je préfère nager tôt le matin"),
    ]

    /// Crossed, two trips share days, the second with a long name.
    init(isCrossed: Bool = false) {
        guard isCrossed else { return }
        entries.insert(CoachMemoryEntry(id: "crossed", type: .travel, locationLabel: "Saint-Germain-en-Laye, France", startDate: .now, endDate: .now.addingTimeInterval(86_400), trainingConstraint: .reduced), at: 1)
    }

    func snapshot(token _: String) async throws -> CoachMemorySnapshot { 
        CoachMemorySnapshot(entries: entries, activeId: nil, profileContext: words, pastTrips: [
            CoachMemoryEntry(id: "gone", type: .travel, locationLabel: "Strasbourg, France", startDate: .now.addingTimeInterval(-8 * 86_400), endDate: .now.addingTimeInterval(-4 * 86_400)),
        ])
    }
    func saveProfileContext(_ context: String, token _: String) async throws { words = context }
    func createEntry(_ input: CreateCoachMemoryInput, token _: String) async throws -> CoachMemoryEntry {
        let made = entry(UUID().uuidString, input)
        entries.append(made)
        return made
    }
    func updateEntry(id: String, _ input: CreateCoachMemoryInput, token _: String) async throws -> CoachMemoryEntry {
        let made = entry(id, input)
        entries = entries.map { $0.id == id ? made : $0 }
        return made
    }
    func deleteEntry(id: String, token _: String) async throws { entries.removeAll { $0.id == id } }

    private func entry(_ id: String, _ input: CreateCoachMemoryInput) -> CoachMemoryEntry {
        CoachMemoryEntry(
            id: id, type: input.type, label: input.label, locationLabel: input.locationLabel, startDate: input.startDate, endDate: input.endDate, note: input.note,
            trainingConstraint: input.trainingConstraint ?? .full, allowedDisciplines: input.allowedDisciplines
        )
    }
}
#endif
