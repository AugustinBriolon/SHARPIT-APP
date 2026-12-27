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

    @Test("What is missed leaves its day as it passes, and its load goes with it to the new one")
    func theLoadFollowsTheSession() throws {
        let plan = SteelEndlessPlan(), day = try #require((0..<7).first { plan.again($0) != nil }), again = try #require(plan.again(day))
        let load = SteelEndlessPlan.planned(day).load, before = Double(day) - 2, after = Double(day) + 3
        #expect(plan.gone(day, at: before) == 0 && plan.moved(day, at: before) == 0 && plan.load(day, at: before) == load)
        #expect(plan.gone(day, at: after) == 1 && plan.moved(day, at: after) == 1)
        #expect(plan.load(again, at: after) == load && plan.load(day, at: after) < 0.2)
    }

    @Test("A session touched is missed too, on a rest day nothing else was promised")
    func aTouchMissesASession() throws {
        var plan = SteelEndlessPlan()
        let day = try #require((0..<7).first { plan.canMiss($0, at: -5) && plan.again($0) == nil })
        plan.touched[day] = 1
        let again = try #require(plan.again(day))
        #expect(!plan.canMiss(day, at: -5) && again > day && SteelEndlessPlan.planned(again).sport == nil)
        #expect(!days.contains { $0 != day && plan.again($0) == again })
        #expect(abs(plan.load(again, at: 0) - SteelEndlessPlan.planned(day).load) < 0.001)
        // The one the plan was about to miss answers too, and goes where it would have gone.
        let own = try #require((0..<7).first { SteelEndlessPlan().again($0) != nil }), there = plan.again(own)
        #expect(plan.canMiss(own, at: -5))
        plan.touched[own] = 1
        #expect(plan.again(own) == there && plan.moved(own, at: -5) > 0.999)
        // A second one goes elsewhere.
        let next = try #require((day + 1..<day + 14).first { plan.canMiss($0, at: -5) && plan.again($0) == nil })
        plan.touched[next] = 1
        #expect(plan.again(next) != again)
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
