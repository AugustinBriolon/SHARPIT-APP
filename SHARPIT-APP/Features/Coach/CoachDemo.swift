#if DEBUG
import SwiftUI

/// The coach on a scripted answer, to check how the thread moves in the simulator without an
/// account: a question rises to the top, the answer unrolls without moving the view, and the
/// arrow down appears once it runs past the screen. Debug builds only: `-SharpitCoachDemo`;
/// `-SharpitCoachCardsDemo` ends each answer with a workout card and follow-ups (ADR-111);
/// `-SharpitCoachLaidCards` asks three questions, each answered under the card the server laid
/// for it (`data-card`: the day's food, the training load, the week ahead);
/// `-SharpitCoachOneQuestion` asks only the first question; `-SharpitCoachFoodLog` answers with three foods to log.
enum CoachDemo {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-SharpitCoachDemo")
    }

    /// The questions of `-SharpitCoachLaidCards` and the card each answer opens on.
    static let laidCards: [(question: String, card: String)] = [
        ("Qu'est-ce que j'ai mangé aujourd'hui ?", DemoDataset.coachNutritionDay),
        ("Où en est ma charge ?", DemoDataset.coachTrainingLoad),
        ("Qu'est-ce qui m'attend cette semaine ?", DemoDataset.coachWeekAhead),
    ]
}

struct CoachDemoHost: View {
    @State private var router = ShellRouter()

    var body: some View {
        var view = CoachView(client: DemoCoachClient(), conversations: DemoConversations(), quota: DemoQuota(), sessions: DemoPlan(), activities: DemoActivities(), tokenProvider: { "demo" })
        let questions = [String(localized: "Comment était ma nuit ?"), String(localized: "Et pour jeudi, je fais quoi ?")]
        // One question leaves the first answer and its cards on screen, for the store captures.
        let arguments = ProcessInfo.processInfo.arguments
        // `-SharpitCoachEmpty` leaves the thread empty: the ways in over the box, the field at rest.
        view.demoQuestions = arguments.contains("-SharpitCoachEmpty") ? [] : arguments.contains("-SharpitCoachLaidCards") ? CoachDemo.laidCards.map(\.question) : arguments.contains("-SharpitCoachOneQuestion") ? Array(questions.prefix(1)) : questions
        view.demoOpensQuickActions = ProcessInfo.processInfo.arguments.contains("-SharpitCoachQuickActions")
        return view.environment(router)
    }
}

/// A Free budget a third spent, so « Consommation » has something to show.
private struct DemoQuota: CoachQuotaServing {
    func quota(token: String) async throws -> V1CoachQuota {
        V1CoachQuota(isPro: false, dailyQuestions: 6, remainingQuestions: 4, usedRatio: 0.34, retryAfterSeconds: nil)
    }
}

/// Reads the plan, then writes a long answer word by word, at a reading pace.
private struct DemoCoachClient: CoachChatServing {
    private static let answer = String(localized: """
    Ta nuit était courte, 6 h 10, et ta VFC est sous ta moyenne de la semaine. \
    Rien d'alarmant, mais c'est un signal à écouter avant une séance intense. \
    Voici ce que je te propose pour aujourd'hui. D'abord, garde la sortie vélo mais en endurance \
    fondamentale : 75 minutes en zone 2, sans chercher la puissance. Ensuite, décale le travail \
    au seuil à jeudi, quand ta fraîcheur sera remontée. Ton TSB est à moins 12 : tu as de la \
    marge, mais pas assez pour enchaîner deux jours durs. Pense à t'hydrater, surtout avec la \
    chaleur annoncée cet après-midi. Si tes jambes répondent bien après 30 minutes, tu peux \
    ajouter trois accélérations de 20 secondes, pas plus. Et ce soir, vise un coucher avant \
    23 h : une bonne nuit fera plus pour ta forme de jeudi que n'importe quelle séance. \
    Pour la suite de la semaine, on garde le plan : seuil jeudi, repos vendredi, sortie longue \
    samedi. Je reverrai tout ça demain matin avec ta nuit.
    """)

    func reply(to request: CoachChatRequest, token: String) -> AsyncThrowingStream<JSONValue, Error> {
        if ProcessInfo.processInfo.arguments.contains("-SharpitCoachMeal") { return Self.mealReply() }
        if ProcessInfo.processInfo.arguments.contains("-SharpitCoachFoodLog") { return Self.foodLogReply() }
        return AsyncThrowingStream { continuation in
            let task = Task {
                // The wait as the route spends it: the athlete's state gathered, the model
                // thinking, the plan read, then the words — so the activity line can be watched.
                try? await Task.sleep(for: .milliseconds(1100))
                continuation.yield(chunk(["type": "start", "messageId": "demo-\(UUID().uuidString)"]))
                // The card the server lays before the first word, for the question that asks for it.
                if let laid = CoachDemo.laidCards.first(where: { $0.question == request.latest?.text }),
                   let card = DemoDataset.decode(JSONValue.self, laid.card) {
                    continuation.yield(card)
                }
                continuation.yield(chunk(["type": "start-step"]))
                try? await Task.sleep(for: .milliseconds(900))
                continuation.yield(.object([
                    "type": .string("tool-input-available"), "toolCallId": .string("demo-plan"),
                    "toolName": .string("listPlannedSessions"), "input": .object([:]),
                ]))
                try? await Task.sleep(for: .milliseconds(1200))
                continuation.yield(.object([
                    "type": .string("tool-output-available"), "toolCallId": .string("demo-plan"),
                    "output": .object(["ok": .bool(true)]),
                ]))
                continuation.yield(chunk(["type": "finish-step"]))
                continuation.yield(chunk(["type": "start-step"]))
                try? await Task.sleep(for: .milliseconds(900))
                continuation.yield(chunk(["type": "text-start", "id": "t"]))
                for word in Self.answer.split(separator: " ") {
                    try? await Task.sleep(for: .milliseconds(70))
                    continuation.yield(chunk(["type": "text-delta", "id": "t", "delta": "\(word) "]))
                }
                continuation.yield(chunk(["type": "text-end", "id": "t"]))
                if ProcessInfo.processInfo.arguments.contains("-SharpitCoachCardsDemo") {
                    Self.cards.forEach { continuation.yield($0) }
                }
                continuation.yield(chunk(["type": "finish-step"]))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Three foods the coach asks to log, waiting for the athlete's answer. `-SharpitCoachFoodLog`.
    private static func foodLogReply() -> AsyncThrowingStream<JSONValue, Error> {
        let input = #"{"date":"2026-12-20","meal":"LUNCH","items":[{"name":"Riz basmati cuit","grams":180,"kcalPer100g":130,"proteinPer100g":2.7,"carbsPer100g":28,"fatPer100g":0.3},{"name":"Blanc de poulet grillé","grams":150,"kcalPer100g":165,"proteinPer100g":31,"carbsPer100g":0,"fatPer100g":3.6},{"name":"Haricots verts à l'huile d'olive et aux amandes effilées","grams":120,"kcalPer100g":75,"proteinPer100g":2.2,"carbsPer100g":5,"fatPer100g":5}]}"#
        return AsyncThrowingStream { continuation in
            continuation.yield(.object(["type": .string("start"), "messageId": .string("demo-food")]))
            continuation.yield(.object(["type": .string("start-step")]))
            if let data = try? JSONDecoder().decode(JSONValue.self, from: Data(input.utf8)) {
                continuation.yield(.object(["type": .string("tool-input-available"), "toolCallId": .string("demo-food"), "toolName": .string("logFoods"), "input": data]))
            }
            continuation.yield(.object(["type": .string("tool-approval-request"), "toolCallId": .string("demo-food"), "approvalId": .string("demo-food-ap")]))
            continuation.yield(.object(["type": .string("finish-step")]))
            continuation.finish()
        }
    }

    /// A meal photo turn as the route sends it (SHARPIT-WEBAPP ADR-219): the photo read, its card,
    /// then two sentences and the follow-ups. `-SharpitCoachMeal`.
    private static func mealReply() -> AsyncThrowingStream<JSONValue, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                try? await Task.sleep(for: .milliseconds(2200))
                continuation.yield(.object(["type": .string("start"), "messageId": .string("demo-meal")]))
                if let data = try? JSONDecoder().decode(JSONValue.self, from: Data(mealJSON.utf8)) {
                    continuation.yield(.object(["type": .string("data-meal"), "id": .string("meal"), "data": data]))
                }
                continuation.yield(.object(["type": .string("start-step")]))
                try? await Task.sleep(for: .milliseconds(700))
                continuation.yield(.object(["type": .string("text-start"), "id": .string("t")]))
                for word in mealAnswer.split(separator: " ") {
                    try? await Task.sleep(for: .milliseconds(40))
                    continuation.yield(.object(["type": .string("text-delta"), "id": .string("t"), "delta": .string("\(word) ")]))
                }
                continuation.yield(.object(["type": .string("text-end"), "id": .string("t")]))
                let followUps: JSONValue = .object(["suggestions": .array([
                    .string(String(localized: "Combien en manger ce midi ?")), .string(String(localized: "Que manger avec pour les protéines ?")),
                ])])
                continuation.yield(.object(["type": .string("tool-input-available"), "toolCallId": .string("demo-fu"), "toolName": .string("suggestFollowUps"), "input": followUps]))
                continuation.yield(.object(["type": .string("tool-output-available"), "toolCallId": .string("demo-fu"), "output": .object(["ok": .bool(true)])]))
                continuation.yield(.object(["type": .string("finish-step")]))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static let mealAnswer = String(localized: "Une vraie base de glucides lents et de protéines végétales : parfait trois heures avant ta course de 18 h. Il te manque encore 70 g de protéines sur la journée : ajoute un œuf ou un yaourt grec pour compléter.")

    private static let mealJSON = #"""
    {"dishes":[{"name":"Lentilles mijotées aux carottes","items":[
      {"name":"Lentilles vertes cuites","grams":203,"kcal":235,"protein":18.3,"carbs":35,"fat":1,"per100g":{"kcal":116,"protein":9,"carbs":17.3,"fat":0.5},"product":null,"match":"generic","source":"ciqual","confidence":"high"},
      {"name":"Carotte cuite","grams":62,"kcal":14,"protein":0.4,"carbs":2.5,"fat":0.1,"per100g":{"kcal":22,"protein":0.6,"carbs":4,"fat":0.2},"product":null,"match":"generic","source":"ciqual","confidence":"high"},
      {"name":"Oignon cuit","grams":30,"kcal":11,"protein":0.3,"carbs":2,"fat":0.1,"per100g":{"kcal":36,"protein":1,"carbs":6.7,"fat":0.2},"product":null,"match":"generic","source":"ciqual","confidence":"medium"},
      {"name":"Huile d'olive","grams":8,"kcal":72,"protein":0,"carbs":0,"fat":8,"per100g":{"kcal":900,"protein":0,"carbs":0,"fat":100},"product":null,"match":null,"source":"estimate","confidence":"low"}
    ]}],"items":[]}
    """#

    /// The web's contract fixtures, streamed as the route sends them.
    private static let cards: [JSONValue] = {
        let workout: JSONValue = .object([
            "type": .string("RUN"), "title": .string(String(localized: "6 × 1000 m au seuil")),
            "purpose": .string(String(localized: "Relever ton seuil à six semaines du semi, sur des jambes fraîches.")),
            "intensity": .string("THRESHOLD"), "durationMin": .number(60), "load": .number(72),
            "endurancePrescription": .object(["blocks": .array([
                .object(["steps": .array([.object(["kind": .string("warmup"), "minutes": .number(15), "effort": .string("ENDURANCE")])])]),
                .object(["times": .number(6), "steps": .array([
                    .object(["kind": .string("interval"), "meters": .number(1000), "effort": .string("THRESHOLD"), "notes": .string(String(localized: "Régulier, pas plus vite au dernier."))]),
                    .object(["kind": .string("recovery"), "minutes": .number(2), "effort": .string("RECOVERY")]),
                ])]),
                .object(["steps": .array([.object(["kind": .string("cooldown"), "minutes": .number(10), "effort": .string("RECOVERY")])])]),
            ])]),
            "warnings": .array([.string(String(localized: "Ton mollet gauche était sensible mardi : arrête au moindre pincement."))]),
        ])
        let followUps: JSONValue = .object(["suggestions": .array([
            .string(String(localized: "Et si je n’ai que 45 min ?")), .string(String(localized: "Je peux la faire sur home trainer ?")),
        ])])
        let drawn: JSONValue = .object(["ok": .bool(true), "schemaVersion": .number(1)])
        return [("presentWorkout", workout), ("suggestFollowUps", followUps)].flatMap { name, input in
            [
                JSONValue.object(["type": .string("tool-input-available"), "toolCallId": .string("demo-\(name)"), "toolName": .string(name), "input": input]),
                JSONValue.object(["type": .string("tool-output-available"), "toolCallId": .string("demo-\(name)"), "output": drawn]),
            ]
        }
    }()

    private func chunk(_ fields: [String: String]) -> JSONValue {
        .object(fields.mapValues(JSONValue.string))
    }
}

private struct DemoConversations: CoachConversationServing {
    func conversations(token: String) async throws -> [CoachConversationSummary] { [] }
    func conversation(id: String, token: String) async throws -> CoachConversation {
        CoachConversation(id: id, messages: [])
    }
    func create(messages: [CoachMessage], token: String) async throws -> String { "demo" }
    func delete(id: String, token: String) async throws {}
}
#endif
