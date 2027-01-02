import Foundation
import Testing
@testable import Sharpit

// MARK: - Sources: connected list and « + »

@Test func theOAuthSourcesKeepTheirDisconnectCopy() {
    #expect(ManagedSource.strava.oauth == .strava)
    #expect(ManagedSource.appleHealth.oauth == nil)
    #expect(ManagedSource.strava.disconnectMessage == DisconnectableSource.strava.confirmationMessage)
    #expect(ManagedSource.appleCalendar.disconnectTitle == "Déconnecter Calendrier Apple ?")
}
