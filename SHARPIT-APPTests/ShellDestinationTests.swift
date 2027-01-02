import Testing
@testable import Sharpit

@Test func shellDestinationsMatchTabCopy() {
    #expect(ShellDestination.plan.title == "Plan")
    #expect(ShellDestination.coach.title == "Coach")
    #expect(ShellDestination.activity.title == "Activité")
    #expect(ShellDestination.body.title == "Santé")
}
