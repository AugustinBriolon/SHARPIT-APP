import Foundation
import Testing
@testable import Sharpit

/// No plan is an answer, a read that failed is none: taken for one another, the page never offered a plan to who had none.
@MainActor
struct SteelSeasonPlanTests {
    private final class Plans: TrainingPlanServing {
        enum Answer { case plan, none, failure }
        private var answer: Answer

        init(_ answer: Answer) { self.answer = answer }

        func says(_ answer: Answer) { self.answer = answer }

        func fetchActivePlan(token _: String) async throws -> V1TrainingPlan? {
            switch answer {
            case .plan: SteelDemoPlans.plan
            case .none: nil
            case .failure: throw SharpitAPIError.transport
            }
        }

        func generatePlan(goalId _: String, token _: String) async throws -> V1TrainingPlan { SteelDemoPlans.plan }
        func archivePlan(id _: String, token _: String) async throws {}
        func fetchReach(token _: String) async throws -> V1SeasonReach? { nil }
    }

    @Test func havingNoPlanIsAnAnswer() async {
        let store = SteelSeasonDemo.store(plans: Plans(.none))
        await store.load()
        #expect(store.hasReadPlan && store.plan == nil)
    }

    @Test func aReadThatFailedKeepsThePlanShown() async {
        let plans = Plans(.plan), store = SteelSeasonDemo.store(plans: plans)
        await store.load()
        plans.says(.failure)
        await store.load()
        #expect(store.hasReadPlan && store.plan != nil)
    }
}
