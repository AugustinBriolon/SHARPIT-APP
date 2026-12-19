import Foundation
import Testing
@testable import Sharpit

@MainActor
@Suite struct CoachSessionChoicesTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }

    private func day(_ offset: Int, from today: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))!
    }

    @Test func theListReadsFromYesterdayToSixDaysAhead() {
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 21))!
        let window = CoachSessionChoices.window(today: today, calendar: calendar)
        #expect(window.from == day(-1, from: today))
        #expect(window.to == day(6, from: today))
    }

    @Test func sessionsComeByDayThenHourThenLeg() {
        let today = Date.now
        let sessions = [
            V1PlannedSessionItem(id: "tomorrow", date: day(1, from: today), startTime: "07:00"),
            V1PlannedSessionItem(id: "untimed", date: day(0, from: today)),
            V1PlannedSessionItem(id: "run-leg", date: day(0, from: today), startTime: "18:00", brickOrder: 1),
            V1PlannedSessionItem(id: "bike-leg", date: day(0, from: today), startTime: "18:00", brickOrder: 0),
            V1PlannedSessionItem(id: "morning", date: day(0, from: today), startTime: "06:30"),
        ]
        let ordered = CoachSessionChoices.ordered(sessions, calendar: calendar).map(\.id)
        #expect(ordered == ["morning", "bike-leg", "run-leg", "untimed", "tomorrow"])
    }

    @Test func aPickedSessionTagsTheConversationWithItself() {
        let session = V1PlannedSessionItem(id: "s1", date: .now, startTime: "18:00", title: "Seuil 2 × 12 min", type: "BIKE", durationMin: 75)
        let context = CoachSessionChoices.context(for: session, calendar: calendar)
        #expect(context.target == .plannedSession(sessionId: "s1"))
        #expect(context.label.hasPrefix("Seuil 2 × 12 min · "))
        #expect(context.symbol == V1ActivityType.bike.symbolName)
        #expect(context.prompt == CoachQuickAction.adjustSession.prompt)
    }

    @Test func anUntitledSessionTakesItsSportsName() {
        let session = V1PlannedSessionItem(id: "s1", date: .now, title: "  ", type: "RUN")
        #expect(CoachSessionChoices.title(of: session) == V1ActivityType.run.label)
        #expect(CoachSessionChoices.title(of: V1PlannedSessionItem(id: "s2", date: .now, type: "???")) == V1ActivityType.other.label)
    }

    @Test func theDetailSaysOnlyWhatTheSessionHas() {
        let today = V1PlannedSessionItem(id: "s1", date: .now, startTime: "18:00", durationMin: 45)
        let bare = V1PlannedSessionItem(id: "s2", date: .now)
        #expect(CoachSessionChoices.detail(of: today, calendar: calendar).components(separatedBy: " · ").count == 3)
        #expect(!CoachSessionChoices.detail(of: bare, calendar: calendar).contains("·"))
    }

    @Test func todaysSessionsComeFirstThenAheadThenYesterday() {
        let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!
        let sessions = [
            V1PlannedSessionItem(id: "yesterday", date: day(-1, from: today)),
            V1PlannedSessionItem(id: "monday", date: day(2, from: today)),
            V1PlannedSessionItem(id: "today", date: day(0, from: today), startTime: "18:00"),
            V1PlannedSessionItem(id: "tomorrow", date: day(1, from: today)),
        ]
        let sections = CoachSessionChoices.sections(sessions, today: today, calendar: calendar)
        #expect(sections.map(\.id) == ["today", "ahead", "yesterday"])
        #expect(sections.flatMap(\.subjects).map(\.id) == ["today", "tomorrow", "monday", "yesterday"])
        #expect(CoachSessionChoices.sections([], today: today, calendar: calendar).isEmpty)
    }

    @Test func tiredOrHurtOffersTheWeeksActivitiesNewestFirst() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 12))!
        let hour: TimeInterval = 3_600
        let activities = [
            V1ActivityListItem(id: "old", date: now.addingTimeInterval(-10 * 24 * hour)),
            V1ActivityListItem(id: "yesterday", type: .bike, date: now.addingTimeInterval(-24 * hour), duration: 3_600),
            V1ActivityListItem(id: "this-morning", date: now.addingTimeInterval(-4 * hour)),
            V1ActivityListItem(id: "future", date: now.addingTimeInterval(hour)),
        ]
        let sections = CoachActivityChoices.sections(activities, today: now, calendar: calendar)
        let subjects = sections.flatMap(\.subjects)
        #expect(subjects.map(\.id) == ["this-morning", "yesterday"])
        #expect(subjects.allSatisfy { $0.isDone })
        #expect(subjects[1].context.target == .activity(activityId: "yesterday"))
        #expect(subjects[1].context.prompt == CoachQuickAction.tiredOrHurt.prompt)
        #expect(subjects[1].sport == .bike)
    }

    @Test func onlyTheSessionStartingPointsAskWhich() {
        #expect(CoachQuickAction.allCases.filter { $0.picksASession } == [.adjustSession, .tiredOrHurt])
    }
}

@Suite struct CoachSwipeTests {
    @Test func aSlowDragPastAThirdGoesBack() {
        #expect(CoachSwipe.commits(offset: 130, velocity: 0, width: 340))
        #expect(!CoachSwipe.commits(offset: 100, velocity: 0, width: 340))
    }

    @Test func aFlickGoesBackFromAShortDistance() {
        #expect(CoachSwipe.commits(offset: 20, velocity: 600, width: 340))
    }

    @Test func aFlickTheOtherWayNeverCommits() {
        #expect(!CoachSwipe.commits(offset: 200, velocity: -800, width: 340))
    }

    @Test func dragsRightOneToOneAndResistsLeft() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<10_000 {
            let right = Double.random(in: 0...1_000, using: &generator)
            #expect(CoachSwipe.offset(for: right) == right)
            let left = -Double.random(in: 0.001...2_000, using: &generator)
            let moved = CoachSwipe.offset(for: left)
            // Follows the finger, less than it, and never past the resistance's ceiling.
            #expect(moved < 0 && moved > left && moved > -300 * 0.55 / 0.55)
            #expect(CoachSwipe.offset(for: left * 1.5) <= moved)
        }
    }

    @Test func theProjectionMatchesApplesDeceleration() {
        #expect(abs(CoachSwipe.projection(of: 1_000) - 499) < 0.001)
        #expect(CoachSwipe.relativeVelocity(500, from: 100) == -5)
        #expect(CoachSwipe.relativeVelocity(500, from: 0) == 0)
    }
}

@MainActor
@Test func cancellingADictationGivesBackWhatWasTyped() {
    let dictation = CoachDictation()
    dictation.startDemo(typed: "Ma séance de jeudi") { _ in }
    #expect(dictation.isListening)
    #expect(dictation.cancel() == "Ma séance de jeudi")
    #expect(!dictation.isListening)
}

@Suite struct CoachAttachmentTests {
    @Test func thePlusJoinsWhatTheLinesDoNotAsk() {
        let joined = Set(CoachAttachment.allCases.map(\.label))
        let asked = Set(CoachQuickAction.allCases.map(\.label))
        #expect(joined.isDisjoint(with: asked))
    }

    @Test func sessionsAskWhichTheRestJoinAtOnce() {
        #expect(CoachAttachment.plannedSession.context(trainingDayId: "2026-12-19") == nil)
        #expect(CoachAttachment.doneSession.context(trainingDayId: "2026-12-19") == nil)
        #expect(CoachAttachment.today.context(trainingDayId: "2026-12-19")?.target == .today)
        #expect(CoachAttachment.week.context(trainingDayId: "2026-12-19")?.target == .planning(horizonDays: 7))
        #expect(CoachAttachment.nutrition.context(trainingDayId: "2026-12-19")?.target == .nutrition(trainingDayId: "2026-12-19"))
        #expect(!CoachAttachment.offered(nutritionIsOn: false).contains(.nutrition))
    }

    @Test func aPickKeepsItsStartingPointsQuestionOrNone() {
        let subject = CoachSubject(
            id: "s1", title: "Seuil", detail: "", sport: .run, isDone: false,
            context: CoachDiscussContext(target: .plannedSession(sessionId: "s1"), label: "Seuil", prompt: "x")
        )
        #expect(CoachSubjectPick.quickAction(.adjustSession).context(for: subject).prompt == CoachQuickAction.adjustSession.prompt)
        #expect(CoachSubjectPick.attachment(.plannedSession).context(for: subject).prompt == nil)
        #expect(CoachSubjectPick.attachment(.doneSession).readsDone)
        #expect(CoachSubjectPick.quickAction(.tiredOrHurt).readsDone)
        #expect(!CoachSubjectPick.attachment(.plannedSession).readsDone)
    }
}

