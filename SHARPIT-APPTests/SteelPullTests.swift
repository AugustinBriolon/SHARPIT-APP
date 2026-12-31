import Testing
@testable import Sharpit

@MainActor
struct SteelPullTests {
    /// Garmin was not asked anything while Apple Health kept silent.
    @Test(.timeLimit(.minutes(1))) func garminIsPulledWhileAppleHealthKeepsSilent() async {
        var reads = 0
        await SteelPull.run(
            patience: .milliseconds(50), health: { try? await Task.sleep(for: .seconds(3_600)); return true }, providers: { true }, readAgain: { reads += 1 }
        )
        #expect(reads == 1)
    }

    /// Both at once, the same session made two activities on the server.
    @Test(.timeLimit(.minutes(1))) func garminWaitsForAnAppleHealthThatAnswers() async {
        var steps: [String] = []
        await SteelPull.run(
            health: { try? await Task.sleep(for: .milliseconds(100)); steps.append("health"); return true },
            providers: { steps.append("garmin"); return true }, readAgain: { steps.append("read") }
        )
        #expect(steps == ["health", "read", "garmin", "read"])
    }
}
