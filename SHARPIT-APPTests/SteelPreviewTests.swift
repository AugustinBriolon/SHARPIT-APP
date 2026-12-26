import Foundation
import Testing
@testable import Sharpit

struct SteelPreviewTests {
    @Test func theAppStoreNeverOffersIt() {
        #expect(!SteelPreview.isOffered(isDebug: false, isTestFlight: false))
        #expect(SteelPreview.isOffered(isDebug: false, isTestFlight: true))
        #expect(SteelPreview.isOffered(isDebug: true, isTestFlight: false))
    }

    @Test func theLastAnswerStandsUntilAnother() throws {
        let defaults = try #require(UserDefaults(suiteName: "steel.preview.\(UUID().uuidString)"))
        SteelPreview.remember(isTestFlight: true, defaults: defaults)
        #expect(defaults.bool(forKey: SteelPreview.testFlightKey))
        // Offline, StoreKit says nothing.
        SteelPreview.remember(isTestFlight: nil, defaults: defaults)
        #expect(defaults.bool(forKey: SteelPreview.testFlightKey))
        // The same iPhone, now from the App Store.
        SteelPreview.remember(isTestFlight: false, defaults: defaults)
        #expect(!defaults.bool(forKey: SteelPreview.testFlightKey))
    }
}
