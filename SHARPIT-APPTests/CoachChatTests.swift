import Foundation
import AVFoundation
import Testing
@testable import Sharpit

// MARK: - Stream parsing

// The route answers with the AI SDK's UI-message stream. Unknown event types are skipped
// rather than rejected, so a new one on the server cannot blank an installed app.

@Test func aTextDeltaIsReadFromItsEventLine() {
    let line = #"data: {"type":"text-delta","delta":"Bon"}"#

    #expect(CoachChatClient.textDelta(inEventLine: line) == "Bon")
}

@Test func theOlderFieldNameIsStillRead() {
    let line = #"data: {"type":"text-delta","textDelta":"Bon"}"#

    #expect(CoachChatClient.textDelta(inEventLine: line) == "Bon")
}

@Test func everyOtherEventTypeIsSkipped() {
    for line in [
        #"data: {"type":"start"}"#,
        #"data: {"type":"tool-call","toolName":"plan"}"#,
        #"data: {"type":"finish"}"#,
    ] {
        #expect(CoachChatClient.textDelta(inEventLine: line) == nil)
    }
}

@Test func streamBookkeepingLinesAreSkipped() {
    #expect(CoachChatClient.textDelta(inEventLine: "data: [DONE]") == nil)
    #expect(CoachChatClient.textDelta(inEventLine: "") == nil)
    #expect(CoachChatClient.textDelta(inEventLine: ": keep-alive") == nil)
    #expect(CoachChatClient.textDelta(inEventLine: "event: message") == nil)
}

@Test func aMalformedPayloadIsSkippedRatherThanCrashing() {
    #expect(CoachChatClient.textDelta(inEventLine: "data: {not json") == nil)
}

@Test func whitespaceInsideADeltaSurvives() {
    // Trimming the payload must not trim the text — a lost leading space glues words.
    let line = #"data: {"type":"text-delta","delta":" ton allure"}"#

    #expect(CoachChatClient.textDelta(inEventLine: line) == " ton allure")
}

// MARK: - Wire shape

@Test func aQuestionTravelsAsAUIMessageWithTextParts() {
    let wire = CoachChatClient.wireMessage(CoachMessage(id: "m1", role: .user, text: "Et demain ?"))

    #expect(wire["id"] as? String == "m1")
    #expect(wire["role"] as? String == "user")
    let parts = wire["parts"] as? [[String: String]]
    #expect(parts == [["type": "text", "text": "Et demain ?"]])
}

@Test func theSubjectTravelsAsMetadataNotAsProse() {
    // The athlete's words stay theirs; the server is told what they were looking at.
    let context = CoachDiscuss.describe(.activity(activityId: "a-1"), name: "Sortie longue")
    let wire = CoachChatClient.wireMessage(CoachMessage(role: .user, text: "Alors ?", context: context))

    let metadata = wire["metadata"] as? [String: String]
    #expect(metadata?["discussKind"] == "activity")
    #expect(metadata?["activityId"] == "a-1")
    let parts = wire["parts"] as? [[String: String]]
    #expect(parts?.first?["text"] == "Alors ?")
}

/// The server reads the horizon against a set of numbers, so a string "7" is rejected and the
/// message is treated as an ordinary conversation — the coach is never told the window.
@Test func aPlanningHorizonTravelsAsAJSONNumber() throws {
    let context = CoachDiscuss.describe(.planning(horizonDays: 7))
    let wire = CoachChatClient.wireMessage(CoachMessage(role: .user, text: "Et ma semaine ?", context: context))

    let body = try JSONSerialization.data(withJSONObject: ["messages": [wire]])
    let sent = try JSONSerialization.jsonObject(with: body) as? [String: Any]
    let metadata = ((sent?["messages"] as? [[String: Any]])?.first?["metadata"]) as? [String: Any]

    #expect(metadata?["discussKind"] as? String == "planning")
    // `as? Int` does not convert a string, so this fails if the horizon is sent as text.
    #expect(metadata?["horizonDays"] as? Int == 7)
}

@Test func aMessageWithoutASubjectCarriesNoMetadata() {
    let wire = CoachChatClient.wireMessage(CoachMessage(role: .user, text: "Salut"))

    #expect(wire["metadata"] == nil)
}

// MARK: - Store

struct StubCoachClient: CoachChatServing {
    var deltas: [String] = []
    /// Raw chunks, sent instead of `deltas` when set.
    var chunks: [JSONValue]?
    var failure: (any Error)?
    /// Thrown once the words are out: the connection cut in the middle of an answer.
    var cut: (any Error)?

    func reply(to request: CoachChatRequest, token: String) -> AsyncThrowingStream<JSONValue, Error> {
        AsyncThrowingStream { continuation in
            if let failure {
                continuation.finish(throwing: failure)
                return
            }
            (chunks ?? Self.textChunks(deltas)).forEach { continuation.yield($0) }
            continuation.finish(throwing: cut)
        }
    }

    static func textChunks(_ deltas: [String]) -> [JSONValue] {
        guard !deltas.isEmpty else { return [] }
        return [chunk(#"{"type":"start-step"}"#), chunk(#"{"type":"text-start","id":"t"}"#)]
            + deltas.map { .object(["type": .string("text-delta"), "id": .string("t"), "delta": .string($0)]) }
            + [chunk(#"{"type":"text-end","id":"t"}"#), chunk(#"{"type":"finish-step"}"#)]
    }
}

nonisolated func chunk(_ json: String) -> JSONValue {
    (try? JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))) ?? .null
}

@MainActor
private func store(_ client: StubCoachClient = StubCoachClient(deltas: ["Oui"])) -> CoachStore {
    CoachStore(client: client, tokenProvider: { "token" })
}

@MainActor
@Test func sendingAppendsTheQuestionThenTheAnswer() async {
    let coach = store(StubCoachClient(deltas: ["Tu ", "peux ", "y aller."]))
    coach.draft = "Je pousse demain ?"

    await coach.send()

    #expect(coach.messages.count == 2)
    #expect(coach.messages[0].role == .user)
    #expect(coach.messages[0].text == "Je pousse demain ?")
    #expect(coach.messages[1].role == .assistant)
    #expect(coach.messages[1].text == "Tu peux y aller.")
    #expect(coach.draft.isEmpty)
}

@MainActor
@Test func theAttachedSubjectTravelsWithThatTurnAndIsThenReleased() async {
    let coach = store()
    coach.attach(CoachDiscuss.describe(.today))
    coach.draft = "Alors ?"

    await coach.send()

    #expect(coach.messages.first?.context?.kind == "today")
    // Released, so the next question is not silently about the same thing.
    #expect(coach.pendingContext == nil)
}

@MainActor
@Test func theAthleteCanDropTheSubjectBeforeSending() {
    let coach = store()
    coach.attach(CoachDiscuss.describe(.today))

    coach.dropContext()

    #expect(coach.pendingContext == nil)
}

@MainActor
@Test func anEmptyDraftCannotBeSent() async {
    let coach = store()
    coach.draft = "   "

    #expect(coach.canSend == false)
    await coach.send()
    #expect(coach.messages.isEmpty)
}

@MainActor
@Test func anAnswerThatNeverArrivesLeavesNoEmptyBubble() async {
    let coach = store(StubCoachClient(deltas: []))
    coach.draft = "Alors ?"

    await coach.send()

    #expect(coach.messages.count == 1)
    #expect(coach.messages[0].role == .user)
    #expect(coach.failure != nil)
}

@MainActor
@Test func aFailedStreamKeepsTheQuestionAndReportsIt() async {
    let coach = store(StubCoachClient(failure: SharpitAPIError.transport))
    coach.draft = "Alors ?"

    await coach.send()

    #expect(coach.messages.map(\.role) == [.user])
    #expect(coach.failure != nil)
}

@MainActor
@Test func anExpiredSessionSaysSoRatherThanFailingSilently() async {
    let coach = store(StubCoachClient(failure: SharpitAPIError.unauthorized))
    coach.draft = "Alors ?"

    await coach.send()

    #expect(coach.failure?.contains("Reconnecte") == true)
}

/// Words are shown thirty times a second: those that came between two showings are not lost with the line.
@MainActor
@Test func anAnswerCutShortKeepsItsLastWords() async {
    let coach = store(StubCoachClient(deltas: ["Tu ", "peux ", "y aller."], cut: URLError(.networkConnectionLost)))
    coach.draft = "Je pousse demain ?"

    await coach.send()

    #expect(coach.messages.last?.text == "Tu peux y aller.")
}

@MainActor
@Test func withoutATokenTheQuestionIsKeptAndTheReasonGiven() async {
    let coach = CoachStore(client: StubCoachClient(deltas: ["Oui"]), tokenProvider: nil)
    coach.draft = "Alors ?"

    await coach.send()

    #expect(coach.messages.map(\.role) == [.user])
    #expect(coach.failure != nil)
}

@Test func anErrorInsideTheStreamIsReadNotSkipped() {
    #expect(CoachChatClient.event(inEventLine: #"data: {"type":"error","errorText":"Quota dépassé"}"#) == .error("Quota dépassé"))
    #expect(CoachChatClient.event(inEventLine: #"data: {"type":"error","errorText":"An error occurred."}"#)
        == .error("Le coach a rencontré une erreur. Réessaie."))
    #expect(CoachChatClient.event(inEventLine: #"data: {"type":"tool-approval-request","approvalId":"a","toolCallId":"t"}"#) == .approvalRequest)
    #expect(CoachChatClient.event(inEventLine: #"data: {"type":"reasoning-delta","id":"r","delta":"…"}"#) == .other("reasoning-delta"))
    #expect(CoachChatClient.event(inEventLine: "data: [DONE]") == nil)
}

@Test func aRefusalSaysWhy() {
    let body = Data(#"{"error":"Active le traitement IA dans Confidentialité.","code":"ai_processing_consent_required"}"#.utf8)
    #expect(CoachChatClient.errorMessage(inBody: body) == "Active le traitement IA dans Confidentialité.")
    #expect(CoachChatError.refused(status: 429, message: nil).errorDescription == "Trop de messages d'affilée. Réessaie dans un instant.")
    // A thread past the server's cap (SHARPIT ADR-089) says what to do, even without a body.
    #expect(CoachChatError.refused(status: 413, message: nil).errorDescription == "Cette conversation est trop longue pour le coach. Ouvre une nouvelle conversation.")
}

// MARK: - Server-owned conversation

@Test func aStoredConversationSendsOnlyItsIdAndTheTurn() {
    let question = CoachMessage(id: "q", role: .user, text: "Et vendredi ?")
    let body = CoachChatRequest.stored(conversationId: "c1", message: question).body

    #expect(body["conversationId"] as? String == "c1")
    #expect((body["message"] as? [String: Any])?["id"] as? String == "q")
    #expect(body["messages"] == nil)
    #expect(body["widgets"] as? Int == 1)
}

@Test func aThreadTheServerDoesNotKeepGoesWhole() {
    let thread = [CoachMessage(id: "a", role: .user, text: "Un"), CoachMessage(id: "b", role: .assistant, text: "Deux")]
    let body = CoachChatRequest.thread(thread).body

    #expect((body["messages"] as? [[String: Any]])?.count == 2)
    #expect(body["conversationId"] == nil)
    // Both shapes tell the server this build draws the cards it lays itself.
    #expect(body["widgets"] as? Int == 1)
}

@Test func theAssemblerReadsTheIdTheServerGaveTheAnswer() {
    var assembler = CoachUIMessageAssembler()
    #expect(assembler.messageId == nil)
    assembler.apply(chunk(#"{"type":"start","messageId":"srv-1"}"#))
    #expect(assembler.messageId == "srv-1")
}

@MainActor
@Test func theAnswerTakesTheIdTheServerSavesItUnder() async {
    let chunks = [chunk(#"{"type":"start","messageId":"srv-1"}"#)] + StubCoachClient.textChunks(["Oui"])
    let coach = store(StubCoachClient(chunks: chunks))
    coach.draft = "Je pousse demain ?"

    await coach.send()

    #expect(coach.messages.last?.id == "srv-1")
    #expect(coach.messages.last?.text == "Oui")
}

// MARK: - Thread layout

@Test func theTurnUnderWayStartsAtTheLastQuestion() {
    let messages = [
        CoachMessage(id: "q1", role: .user, text: "Ma nuit ?"),
        CoachMessage(id: "a1", role: .assistant, text: "Courte."),
        CoachMessage(id: "q2", role: .user, text: "Et demain ?"),
        CoachMessage(id: "a2", role: .assistant, text: "Repos."),
    ]
    let layout = CoachThreadLayout(messages: messages)

    #expect(layout.earlier.map(\.id) == ["q1", "a1"])
    #expect(layout.current.map(\.id) == ["q2", "a2"])
}

@Test func aThreadWithoutQuestionHasNoTurnUnderWay() {
    let layout = CoachThreadLayout(messages: [CoachMessage(id: "a", role: .assistant, text: "Bonjour")])
    #expect(layout.earlier.map(\.id) == ["a"])
    #expect(layout.current.isEmpty)
}

@Test func theArrowShowsOnlyOnceTheAnswerRunsPastTheScreen() {
    #expect(!CoachThreadLayout.showsJumpToLatest(contentHeight: 800, visibleBottom: 790))
    #expect(CoachThreadLayout.showsJumpToLatest(contentHeight: 1_200, visibleBottom: 790))
}

// MARK: - Composer button

@Test func anEmptyFieldOffersTheMicrophone() {
    #expect(CoachComposerAction(isReplying: false, isDictating: false, draft: "") == .dictate)
    #expect(CoachComposerAction(isReplying: false, isDictating: false, draft: "   ") == .dictate)
}

@Test func wordsOfferToSendListeningToStopAndAnAnswerWaits() {
    #expect(CoachComposerAction(isReplying: false, isDictating: false, draft: "Ma nuit ?") == .send)
    #expect(CoachComposerAction(isReplying: false, isDictating: true, draft: "Ma nuit") == .stopDictation)
    #expect(CoachComposerAction(isReplying: true, isDictating: false, draft: "") == .waiting)
    #expect(CoachComposerAction(isReplying: true, isDictating: false, draft: "").accessibilityLabel == "Arrêter la réponse")
    #expect(CoachComposerAction(isReplying: true, isDictating: false, draft: "").isProminent)
}

@Test func returnAtEndOfACleanLineSendsButPasteWithNewlinesDoesNot() {
    #expect(CoachComposerDraft.shouldSendOnNewline(old: "Bonjour", new: "Bonjour\n"))
    #expect(!CoachComposerDraft.shouldSendOnNewline(old: "", new: "ligne1\nligne2\n"))
    #expect(!CoachComposerDraft.shouldSendOnNewline(old: "déjà\nlà", new: "déjà\nlà\n"))
    #expect(!CoachComposerDraft.shouldSendOnNewline(old: "x", new: "x"))
}

@Test func dictatedWordsFollowWhatWasTyped() {
    #expect(CoachDictation.merged(typed: "", heard: "comment était ma nuit") == "comment était ma nuit")
    #expect(CoachDictation.merged(typed: "Salut", heard: "comment était ma nuit") == "Salut comment était ma nuit")
    #expect(CoachDictation.merged(typed: "Salut", heard: "  ") == "Salut")
}

@Test func aPauseKeepsWhatWasSaidBeforeIt() {
    var transcript = DictationTranscript()
    transcript.hear("Comment", closesUtterance: false)
    transcript.hear("Comment était ma nuit", closesUtterance: true)
    transcript.hear("Et", closesUtterance: false)
    transcript.hear("Et est-ce que je peux courir", closesUtterance: false)
    #expect(transcript.text == "Comment était ma nuit Et est-ce que je peux courir")
    #expect(CoachDictation.merged(typed: "Salut", heard: transcript.text)
        == "Salut Comment était ma nuit Et est-ce que je peux courir")
}

@Test func anUnannouncedRestartKeepsWhatWasSaidBeforeIt() {
    var transcript = DictationTranscript()
    transcript.hear("Comment était ma nuit", closesUtterance: false)
    transcript.hear("Et", closesUtterance: false)
    transcript.hear("Et demain", closesUtterance: false)
    #expect(transcript.text == "Comment était ma nuit Et demain")
}

@Test func aRevisionReplacesTheUtteranceInsteadOfRepeatingIt() {
    var transcript = DictationTranscript()
    transcript.hear("Comment était ma nuit", closesUtterance: false)
    transcript.hear("Comment était ma", closesUtterance: false)
    transcript.hear("Comment était ma nuit de sommeil", closesUtterance: false)
    transcript.hear("Quelle était ma nuit de sommeil", closesUtterance: false)
    transcript.hear("  ", closesUtterance: false)
    #expect(transcript.text == "Quelle était ma nuit de sommeil")
}

@Test func tapNeedsALiveMicrophoneFormat() {
    let live = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    #expect(CoachDictation.canTap(live))
    let noRate = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 0, channels: 1, interleaved: false)!
    #expect(!CoachDictation.canTap(noRate))
    let noChannel = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100, channels: 0, interleaved: false)!
    #expect(!CoachDictation.canTap(noChannel))
}

// MARK: - Copy

@Test func copyingACoachTurnUsesTheAssembledProse() {
    let message = CoachMessage(role: .assistant, text: "Paragraphe un.\n\nParagraphe deux.")
    #expect(CoachMessageCopy.plainText(of: message) == "Paragraphe un.\n\nParagraphe deux.")
    #expect(CoachMessageCopy.labeledTurn(message) == "Coach\nParagraphe un.\n\nParagraphe deux.")
}

@Test func labeledTranscriptPrefixesEachTurn() {
    let messages = [
        CoachMessage(role: .user, text: "Salut"),
        CoachMessage(role: .assistant, text: "Coucou"),
    ]
    #expect(
        CoachMessageCopy.labeledTranscript(messages: messages)
            == "Moi\nSalut\n\nCoach\nCoucou"
    )
}

@Test func copyingFallsBackToTextPartsWhenTheAssembledLineIsEmpty() {
    let message = CoachMessage(
        role: .assistant,
        text: "",
        parts: [
            .object(["type": .string("text"), "text": .string("Premier")]),
            .object(["type": .string("text"), "text": .string("Second")]),
        ]
    )
    #expect(CoachMessageCopy.plainText(of: message) == "Premier\n\nSecond")
}

// MARK: - Dictation level meter

@Suite struct DictationLevelMeterTests {
    /// `seconds` of one loudness, in 10 ms windows handed over in 100 ms packets as the iPhone does.
    private func run(_ meter: inout DictationLevelMeter, _ decibels: Double, seconds: Double, from clock: inout Double) {
        let windows = Int((seconds / DictationLevelMeter.window).rounded())
        for index in 0..<windows {
            clock += DictationLevelMeter.window
            let arrival = clock + 0.1 - Double(index % 10) * 0.01
            meter.hear(decibels: decibels, at: clock, arrivedAt: arrival)
        }
    }

    private func newest(_ meter: DictationLevelMeter) -> Double { meter.slots.last?.level ?? 0 }

    @Test func silenceIsDots() {
        var meter = DictationLevelMeter(); var clock = 100.0
        run(&meter, -70, seconds: 2, from: &clock)
        #expect(meter.slots.allSatisfy { $0.level == 0 })
    }

    @Test func aSteadyRoomStaysDots() {
        // A fan at -35 dB: loud in absolute terms, but the room's floor, not a voice.
        var meter = DictationLevelMeter(); var clock = 100.0
        run(&meter, -35, seconds: 2, from: &clock)
        #expect(meter.slots.allSatisfy { $0.level == 0 })
    }

    @Test func aVoiceOverTheRoomRaisesTheDots() {
        var meter = DictationLevelMeter(); var clock = 100.0
        run(&meter, -50, seconds: 1, from: &clock)
        run(&meter, -22, seconds: 0.2, from: &clock)
        #expect(newest(meter) > 0.8)
    }

    @Test func aDotRisesAtOnceAndFallsSoftly() {
        var meter = DictationLevelMeter(); var clock = 100.0
        run(&meter, -50, seconds: 1, from: &clock)
        run(&meter, -22, seconds: 0.05, from: &clock)
        let peak = meter.slots.map(\.level).max()!
        run(&meter, -50, seconds: 0.09, from: &clock)
        #expect(peak > 0.8)
        #expect(newest(meter) > 0 && newest(meter) < peak)
    }

    @Test func aSentenceDoesNotBecomeTheRoom() {
        var meter = DictationLevelMeter(); var clock = 100.0
        run(&meter, -50, seconds: 1, from: &clock)
        run(&meter, -24, seconds: 3, from: &clock)
        #expect(newest(meter) > 0.5)
    }

    @Test func theLagFollowsThePackets() {
        var meter = DictationLevelMeter(); var clock = 100.0
        run(&meter, -50, seconds: 1, from: &clock)
        #expect(meter.lag >= 0.09 && meter.lag <= 0.11)
        #expect(DictationLevelLayout.delay(lag: meter.lag) > meter.lag)
    }

    @Test func heightsStayInRangeAndGrowWithLoudness() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<10_000 {
            var meter = DictationLevelMeter(); var clock = 100.0
            for _ in 0..<Int.random(in: 1...60, using: &generator) {
                run(&meter, Double.random(in: -200...10, using: &generator), seconds: 0.01, from: &clock)
            }
            #expect(meter.slots.count <= DictationLevelMeter.keptSlots)
            #expect(meter.slots.allSatisfy { (0...1).contains($0.level) })
            #expect(zip(meter.slots, meter.slots.dropFirst()).allSatisfy { $0.index < $1.index })
            let floor = Double.random(in: -80 ... -20, using: &generator)
            let quiet = Double.random(in: -90...0, using: &generator)
            let loud = quiet + Double.random(in: 0...30, using: &generator)
            #expect(DictationLevelMeter.height(of: quiet, over: floor) <= DictationLevelMeter.height(of: loud, over: floor))
        }
    }

    @Test func nonFiniteReadingsAreSilence() {
        var meter = DictationLevelMeter(); var clock = 100.0
        run(&meter, .nan, seconds: 0.1, from: &clock)
        run(&meter, -.infinity, seconds: 0.1, from: &clock)
        #expect(meter.slots.allSatisfy { $0.level == 0 })
    }

    /// The row slides: between two frames every dot moves left by exactly the time elapsed —
    /// never a jump when a slot turns over or a packet lands.
    @Test func theRowSlidesContinuously() {
        var generator = SystemRandomNumberGenerator()
        let pitch = 7.0
        let speed = pitch / DictationLevelMeter.slot
        for _ in 0..<10_000 {
            let now = Double.random(in: 1_000...2_000, using: &generator)
            let frame = Double.random(in: 1.0 / 120 ... 1.0 / 30, using: &generator)
            let lag = 0.1
            let before = DictationLevelLayout.bars(slots: [], lag: lag, now: now, count: 30, pitch: pitch)
            let after = DictationLevelLayout.bars(slots: [], lag: lag, now: now + frame, count: 30, pitch: pitch)
            #expect(before.count == 30 && after.count == 30)
            #expect(before.allSatisfy { $0.distance >= 0 })
            #expect(zip(before, before.dropFirst()).allSatisfy { abs($1.distance - $0.distance - pitch) < 1e-6 })
            // Same dot one frame later sits `frame × speed` further left, modulo a slot turning over.
            let moved = (after[0].distance - before[0].distance).truncatingRemainder(dividingBy: pitch)
            let expected = (frame * speed).truncatingRemainder(dividingBy: pitch)
            #expect(abs(((moved - expected) + pitch).truncatingRemainder(dividingBy: pitch)) < 1e-6
                || abs(((moved - expected) + pitch).truncatingRemainder(dividingBy: pitch) - pitch) < 1e-6)
        }
    }

    /// What is drawn at the right edge has been heard: the playhead stays behind the newest window.
    @Test func theRightEdgeHasBeenHeard() {
        var meter = DictationLevelMeter(); var clock = 100.0
        run(&meter, -50, seconds: 1, from: &clock)
        run(&meter, -22, seconds: 1, from: &clock)
        let arrival = clock + 0.1
        let playhead = arrival - DictationLevelLayout.delay(lag: meter.lag)
        #expect(playhead <= clock + DictationLevelMeter.window)
        let bars = DictationLevelLayout.bars(slots: meter.slots, lag: meter.lag, now: arrival, count: 10, pitch: 7)
        #expect(bars.allSatisfy { $0.level > 0.5 })
    }
}

@Test func aFullScaleSineReadsMinusThreeDecibels() {
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800)!
    buffer.frameLength = 4_800
    for index in 0..<4_800 { buffer.floatChannelData![0][index] = Float(sin(Double(index) * 2 * .pi / 48)) }
    let windows = CoachDictation.windows(of: buffer, startingAt: 10)
    #expect(windows.count == 10)
    #expect(windows.allSatisfy { abs($0.decibels - (-3.01)) < 0.05 })
    #expect(abs(windows[9].time - 10.09) < 1e-9)
    buffer.frameLength = 0
    #expect(CoachDictation.windows(of: buffer, startingAt: 10).isEmpty)
}
