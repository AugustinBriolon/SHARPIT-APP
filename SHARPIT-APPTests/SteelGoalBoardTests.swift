import Foundation
import Testing
@testable import Sharpit

@Suite("The goals by level")
struct SteelGoalBoardTests {
    private func race(_ id: String, _ priority: GoalPriority?, role: GoalRole? = nil) -> V1Goal {
        var goal = V1Goal(id: id, title: id, kind: .race, achieved: false, priority: priority)
        goal.priorityRole = role
        return goal
    }

    private let main = SteelGoalBoard.header(.primary), step = SteelGoalBoard.header(.step), training = SteelGoalBoard.header(.training)

    @Test("Every level shows, even empty: there is where to drop")
    func levels() {
        #expect(SteelGoalBoard.rows([race("a", .a)]) == [main, "a", step, training])
        #expect(SteelGoalBoard.rows([race("c", .c), race("b", .b), race("a", .a)]) == [main, "a", step, "b", training, "c"])
    }

    @Test("In a level the races keep the order of their days")
    func byDay() {
        #expect(SteelGoalBoard.rows([race("soon", .b), race("later", .b)]) == [main, step, "soon", "later", training])
    }

    @Test("The server's word on the level comes before the letter")
    func serverRole() {
        #expect(SteelGoalBoard.rows([race("x", .a, role: .training)]) == [main, step, training, "x"])
    }

    @Test("A race takes the level it is dropped under")
    func dropped() {
        #expect(SteelGoalBoard.role(of: "x", in: [main, "a", step, "x", training]) == .step)
        #expect(SteelGoalBoard.role(of: "x", in: [main, step, training, "x"]) == .training)
        // Over the first level's name, it is still in it.
        #expect(SteelGoalBoard.role(of: "x", in: ["x", main, step, training]) == .primary)
    }
}
