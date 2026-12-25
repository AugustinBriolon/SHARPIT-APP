import Foundation
import Testing
@testable import Sharpit

@MainActor
struct SteelCoachTests {
    // MARK: - The first sentence

    @Test func aShortFirstSentenceIsSaidLarge() {
        #expect(SteelCoachReading.lead(of: "Oui, mais plus court. Douze minutes suffisent.", isStreaming: false) == .said("Oui, mais plus court.", rest: "Douze minutes suffisent."))
        #expect(SteelCoachReading.lead(of: "Repose-toi", isStreaming: false) == .said("Repose-toi", rest: ""))
        #expect(SteelCoachReading.lead(of: "6 h 36 de sommeil. C’est court.", isStreaming: false) == .said("6 h 36 de sommeil.", rest: "C’est court."))
    }

    @Test func aFirstSentenceBeingWrittenWaitsForItsEnd() {
        #expect(SteelCoachReading.lead(of: "", isStreaming: true) == .waiting)
        #expect(SteelCoachReading.lead(of: "Oui, mais", isStreaming: true) == .waiting)
        // The point may be the one of « 2.5 »: only a space after it ends the sentence.
        #expect(SteelCoachReading.lead(of: "Cours 2.", isStreaming: true) == .waiting)
        #expect(SteelCoachReading.lead(of: "Cours 2.5 km. Pas plus.", isStreaming: true) == .said("Cours 2.5 km.", rest: "Pas plus."))
    }

    @Test func aLongOrMarkedFirstSentenceStaysAtReadingSize() {
        let long = "Ta charge monte depuis trois semaines et tes nuits ne suivent plus tout à fait. Lève le pied."
        #expect(SteelCoachReading.lead(of: long, isStreaming: false) == .none)
        #expect(SteelCoachReading.lead(of: String(long.prefix(60)), isStreaming: true) == .none)
        for text in ["## Ta semaine\nMardi", "- Mardi : repos", "1. Échauffe-toi", "Garde **ton plan**. Il est bon.", "| Jour | Séance |"] {
            #expect(SteelCoachReading.lead(of: text, isStreaming: false) == .none, "\(text)")
        }
    }

    // MARK: - Opening

    private func facts(pain: [Double] = [], slept: Double? = nil, session: Bool = true) -> SteelCoachFacts {
        SteelCoachFacts(
            hour: 8, pain: pain.isEmpty ? nil : .init(name: "Genou", levels: pain), nightMinutes: slept, nightTarget: 480, session: session ? .init(id: "s", name: "Tempo", hour: 18) : nil
        )
    }

    @Test func aPainGoneDownComesFirstAndOneStillThereIsNotCheeredAt() {
        #expect(SteelCoachReading.opening(facts(pain: [4, 3, 1], slept: 300)).curve == [4, 3, 1])
        #expect(SteelCoachReading.opening(facts(pain: [4, 3, 3])).curve.isEmpty)
        #expect(SteelCoachReading.opening(facts(pain: [1, 1, 0])).curve.isEmpty)
    }

    @Test func aShortNightOnlyMattersWithASessionToday() {
        let tired = SteelCoachReading.opening(facts(slept: 396))
        #expect(tired.context?.target == .plannedSession(sessionId: "s"))
        #expect(tired.why?.contains("Tempo") == true)
        #expect(SteelCoachReading.opening(facts(slept: 396, session: false)).question == nil)
        #expect(SteelCoachReading.opening(facts(slept: 450)).why == nil)
    }

    @Test func foodIsNotOfferedOnceItsPageIsHidden() {
        var facts = facts()
        #expect(SteelCoachReading.hints(facts).contains { $0.symbol == "fork.knife" })
        facts.talksFood = false
        #expect(!SteelCoachReading.hints(facts).contains { $0.symbol == "fork.knife" })
    }

    // MARK: - A session drawn

    @Test func metresTakeWhatIsLeftOfTheTime() throws {
        let steps = try JSONDecoder().decode(CoachWorkout.Endurance.self, from: Data(#"{"blocks":[{"steps":[{"kind":"warmup","minutes":10}]},{"times":2,"steps":[{"kind":"interval","meters":1000,"effort":"THRESHOLD"},{"kind":"recovery","minutes":1}]}]}"#.utf8))
        let shape = try #require(SteelCoachReading.shape(of: steps, minutes: 20) { _ in 0.9 })
        #expect(shape.map(\.seconds) == [600, 240, 60, 240, 60])
        #expect(shape[1].effort == 0.9)
        // Without the session's time, the metres say nothing and no line is made up.
        #expect(SteelCoachReading.shape(of: steps, minutes: nil) { _ in 0.9 } == nil)
        #expect(SteelCoachReading.shape(of: nil, minutes: 20) { _ in 0.9 } == nil)
    }

    @Test func aProposalCarriesItsSteps() {
        let read = SteelCoachReading.prescription(in: SteelCoachDemo.proposal)
        #expect(read.minutes == 30)
        #expect(read.steps?.blocks.count == 3)
        #expect(SteelCoachReading.prescription(in: nil).steps == nil)
    }

    // MARK: - Past conversations

    @Test func conversationsStandUnderTheirWeekNewestFirst() throws {
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 12)))
        func talk(_ id: String, _ days: Double) -> CoachConversationSummary { .init(id: id, title: "Séance \(id)", updatedAt: now.addingTimeInterval(-days * 86_400)) }
        let groups = SteelCoachReading.groups([talk("old", 20), talk("now", 0.1), talk("week", 3), talk("later", 2)], matching: "", now: now)
        #expect(groups.map { $0.talks.map(\.id) } == [["now"], ["later", "week"], ["old"]])
        #expect(SteelCoachReading.groups([talk("old", 20), talk("now", 0.1)], matching: "SEANCE OLD", now: now).flatMap(\.talks).map(\.id) == ["old"])
    }

    // MARK: - What is kept

    @Test func aTripSaysItsDaysAndWhatItLeaves() throws {
        func day(_ text: String) throws -> Date { try #require(APIDate.day(text, calendar: APIDate.utcCalendar)) }
        var trip = CoachMemoryEntry(type: .travel, locationLabel: "Lyon", startDate: try day("2027-01-31"), endDate: try day("2027-01-31"), trainingConstraint: .none)
        #expect(SteelMemoryRow.note(trip)?.contains(",") == true)
        #expect(SteelMemoryRow.days(trip) == SteelBodyWords.shortDay(MemoryEntryDraft(entry: trip).startDay))
        trip.trainingConstraint = .full
        // Nothing narrowed: only its days are said.
        #expect(SteelMemoryRow.note(trip) == SteelMemoryRow.days(trip))
    }

    // MARK: - Talking

    @Test func aProposalAcceptedSettlesInItsTurn() async throws {
        let store = SteelCoachDemo.store()
        await store.talk.open(conversationId: "talked")
        #expect(store.talk.hasPendingApproval)
        await store.talk.respond(to: "yes", approved: true)
        #expect(!store.talk.hasPendingApproval)
        let last = try #require(store.talk.messages.last)
        guard case .proposal(let settled)? = CoachSegment.segments(of: last).last else {
            Issue.record("no proposal")
            return
        }
        #expect(settled.status == .applied)
    }

    @Test func aConversationDeletedLeavesTheThread() async throws {
        let store = SteelCoachDemo.store()
        await store.history.load()
        await store.talk.open(conversationId: "talked")
        guard case .loaded(let talks) = store.history.phase else {
            Issue.record("not read")
            return
        }
        await store.history.delete(try #require(talks.first { $0.id == "talked" }))
        #expect(store.talk.isEmpty)
    }

    @Test("Days gone by leave the list, an open-ended note never does")
    func whatIsOver() {
        let day = 86_400.0, now = Date.now
        func entry(_ type: CoachMemoryType, end: Date) -> CoachMemoryEntry {
            CoachMemoryEntry(type: type, startDate: now.addingTimeInterval(-9 * day), endDate: end)
        }
        #expect(SteelMemoryPage.isOver(entry(.travel, end: now.addingTimeInterval(-3 * day)), now: now))
        #expect(!SteelMemoryPage.isOver(entry(.travel, end: now.addingTimeInterval(3 * day)), now: now))
        #expect(!SteelMemoryPage.isOver(entry(.note, end: now.addingTimeInterval(-3 * day)), now: now))
    }
}
