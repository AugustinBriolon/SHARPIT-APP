import Testing
@testable import Sharpit

@MainActor
@Test func aStarterReachesCoachWithItsSubjectOnce() {
    let router = ShellRouter()
    let context = CoachDiscuss.describe(.planning(horizonDays: 7))

    router.discussWithCoach(about: context, asking: "Pourquoi ma semaine est construite comme ça ?")

    #expect(router.selectedTab == .coach)
    #expect(router.consumeCoachContext() == context)
    #expect(router.consumeCoachQuestion() == "Pourquoi ma semaine est construite comme ça ?")
    #expect(router.consumeCoachQuestion() == nil)
}
