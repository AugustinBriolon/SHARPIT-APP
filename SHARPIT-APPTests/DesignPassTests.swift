import Foundation
import Testing
import UserNotifications
@testable import Sharpit

/// The 2026-12-17 design pass (`docs/adr/0076`): what each new readout says.

@Test func aNotificationWithTheAppOpenIsATitleInTheToastAndNoBanner() {
    #expect(ForegroundNotice.line(title: " 📅 Ta semaine est prête ", body: "4 séances") == "📅 Ta semaine est prête")
    #expect(ForegroundNotice.line(title: "", body: "Ta séance t'attend") == "Ta séance t'attend")
    #expect(ForegroundNotice.line(title: "", body: "  ") == nil)
    #expect(!ForegroundNotice.options.contains(.banner))
    #expect(!ForegroundNotice.options.contains(.sound))
    #expect(ForegroundNotice.options.contains(.list))
}
