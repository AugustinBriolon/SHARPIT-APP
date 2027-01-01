import Foundation
import Testing
@testable import Sharpit

@MainActor
@Suite("The steps")
struct SteelWalkTests {
    private let calendar = Calendar.current
    /// A Friday.
    private var now: Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 19))! }

    private func day(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: now))! }
    private func steps(_ count: Int, _ value: (Int) -> Double) -> SteelWalk { SteelWalk((0..<count).map { CorpsPoint(date: day($0), value: value($0)) }, now: now) }

    @Test func todayIsHeldToItsOwnWeekday() throws {
        let read = steps(100) { $0 == 0 ? 6_280 : $0 % 7 == 0 ? 7_000 : 12_000 }
        #expect(read.now == 6_280)
        #expect(read.usualToday == 7_000)
        // Too few Fridays make no habit.
        #expect(steps(30) { _ in 8_000 }.usualToday == nil)
    }

    @Test func aWatchLeftBehindIsNoWalk() {
        let read = steps(10) { $0 == 3 ? 33 : $0 == 0 ? 120 : 9_000 }
        #expect(read.days.count == 9)
        // Today has only begun.
        #expect(read.now == 120)
        #expect(read.week[3].steps == nil && read.week.count == 7)
    }

    @Test func aDayIsNamedAfterWhatMakesMostSteps() {
        #expect([[], [.strength, .run], [.bike, .swim], [.hike, .run], [.strength]].map { SteelWalk.Kind($0) } == [.rest, .run, .bike, .hike, .strength])
        var sports: [Date: [V1ActivityType]] = [:]
        for back in stride(from: 1, to: 60, by: 3) { sports[day(back)] = [.run] }
        for back in stride(from: 2, to: 60, by: 3) { sports[day(back)] = [.bike] }
        let habits = steps(60) { $0 % 3 == 1 ? 14_000 : $0 % 3 == 2 ? 6_000 : 9_000 }.habits(sports: sports)
        #expect(habits.map(\.kind) == [.run, .rest, .bike])
        #expect(habits.map(\.steps) == [14_000, 9_000, 6_000])
        #expect(steps(60) { _ in 8_000 }.habits(sports: [day(20): [.hike]]).map(\.kind) == [.rest])
    }

    @Test func aMonthStandsOutOrIsNotNamed() throws {
        let august = calendar.date(from: DateComponents(year: 2026, month: 8, day: 1))!
        let read = steps(365) { self.calendar.isDate(self.day($0), equalTo: august, toGranularity: .month) ? 14_000 : 9_000 }
        #expect(try #require(read.greatest).start == august)
        #expect(read.months.count == 12)
        #expect(steps(365) { _ in 9_000 }.greatest == nil)
    }

    @Test func theWeekendIsSaidInTens() {
        #expect(steps(200) { self.calendar.isDateInWeekend(self.day($0)) ? 11_800 : 8_350 }.weekend == 40)
        #expect(steps(200) { _ in 8_000 }.weekend == nil)
    }

    @Test func aGreatDayStillFits() {
        #expect([6_280, 16_000, 22_000, 37_835].map(SteelWalk.stride) == [1_000, 1_000, 2_000, 5_000])
    }
}
