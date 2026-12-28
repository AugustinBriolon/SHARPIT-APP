import Foundation
import Testing
@testable import Sharpit

/// The welcome: a plan without end that repairs itself, and the way it runs under the finger.
@Suite("Steel: the welcome")
struct SteelWelcomeTests {
    private let days = -70...70

    @Test("Every week misses a session, which finds a rest day after it")
    func everyWeekRepairsItself() throws {
        let plan = SteelEndlessPlan()
        for week in -10...9 {
            let missed = (week * 7..<week * 7 + 7).filter { plan.again($0) != nil }
            #expect(missed.count == 1)
            let day = try #require(missed.first), again = try #require(plan.again(day))
            #expect(again > day && SteelEndlessPlan.planned(day).sport != nil && SteelEndlessPlan.planned(again).sport == nil)
        }
        // Two weeks in a row are never the same.
        for week in -10...9 {
            #expect((0..<7).map { SteelEndlessPlan.planned(week * 7 + $0) } != (0..<7).map { SteelEndlessPlan.planned(week * 7 + 7 + $0) })
        }
    }

    @Test("What is missed leaves its day, and its load goes with it to the new one")
    func theLoadFollowsTheSession() throws {
        var plan = SteelEndlessPlan()
        let day = try #require((0..<7).first { plan.again($0) != nil }), again = try #require(plan.again(day)), load = SteelEndlessPlan.planned(day).load
        #expect(plan.gone(day) == 0 && plan.moved(day) == 0 && plan.load(day) == load && plan.arrival(on: again) == nil)
        plan.missed[day] = 1
        #expect(plan.gone(day) == 1 && plan.moved(day) == 1 && plan.arrival(on: again) == day)
        #expect(plan.load(again) == load && plan.load(day) < 0.2)
    }

    @Test("The plan misses its own session once, as it is read, and never one it only passes")
    func thePlanMissesItsOwnOnce() throws {
        var plan = SteelEndlessPlan()
        let day = try #require((0..<7).first { plan.again($0) != nil })
        #expect(plan.due(at: Double(day) + 0.3) == day && plan.due(at: Double(day) + 0.7) == nil)
        plan.missed[day] = 0
        #expect(plan.due(at: Double(day)) == nil && plan.load(day) == SteelEndlessPlan.planned(day).load)
    }

    @Test("A session touched is missed too, on a rest day nothing else was promised")
    func aTouchMissesASession() throws {
        var plan = SteelEndlessPlan()
        let day = try #require((0..<7).first { plan.canMiss($0) && plan.again($0) == nil })
        plan.missed[day] = 1
        let again = try #require(plan.again(day))
        #expect(!plan.canMiss(day) && again > day && SteelEndlessPlan.planned(again).sport == nil)
        #expect(!days.contains { $0 != day && plan.again($0) == again })
        #expect(abs(plan.load(again) - SteelEndlessPlan.planned(day).load) < 0.001)
        // A second one goes elsewhere.
        let next = try #require((day + 1..<day + 14).first { plan.canMiss($0) && plan.again($0) == nil })
        plan.missed[next] = 1
        #expect(plan.again(next) != again)
    }

    @Test("The line goes through every day, without a corner and never past one")
    func theLineIsSmooth() {
        let loads = [0.1, 0.5, 0.7, 0.1, 0.9, 0.85, 0.1], shore = SteelShore(loads)
        for (day, load) in loads.enumerated() { #expect(abs(shore.value(at: Double(day)) - load) < 0.0001) }
        let values = stride(from: 0.0, through: 6, by: 0.01).map(shore.value), steps = zip(values.dropFirst(), values).map { $0 - $1 }
        #expect(values.allSatisfy { $0 > 0.0999 && $0 < 0.9001 })
        #expect(zip(steps.dropFirst(), steps).allSatisfy { abs($0 - $1) < 0.001 })
    }

    @Test("A throw crosses a few days, never whole weeks")
    func aThrowIsHeldBack() {
        let thrown = SteelDrift(speed: 80)
        #expect(thrown.place(at: 3) < 7 && thrown.place(at: 3) > 2)
    }

    @Test("The plan runs by itself, keeps the finger's speed, then takes its own again")
    func theDriftSettles() {
        let calm = SteelDrift()
        #expect(calm.place(at: 0) == 0 && abs(calm.place(at: 10) - calm.place(at: 9) - SteelDrift.pace) < 0.001)
        let thrown = SteelDrift(place: 3, at: 5, speed: -6)
        #expect(thrown.place(at: 5) == 3)
        #expect(abs((thrown.place(at: 5.001) - 3) / 0.001 + 6) < 0.1)
        #expect(abs(thrown.place(at: 20) - thrown.place(at: 19) - SteelDrift.pace) < 0.001)
        let still = SteelDrift(place: 3, at: 5, speed: 0, pace: 0)
        #expect(still.place(at: 60) == 3)
    }
}
