import Foundation
import Testing
@testable import Sharpit

struct ProPriceReadoutTests {
    /// The local StoreKit config sells what the paywall is built for: a monthly plan with a
    /// one-month intro offer, and a yearly one without.
    @Test func theLocalStoreKitConfigCarriesTheFirstMonthOffer() throws {
        let config = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Config/SharpitPro.storekit")
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: config)) as? [String: Any])
        let groups = try #require(json["subscriptionGroups"] as? [[String: Any]])
        let subscriptions = groups.flatMap { $0["subscriptions"] as? [[String: Any]] ?? [] }
        let monthly = try #require(subscriptions.first { $0["productID"] as? String == SharpitProProduct.monthly })
        let offer = try #require(monthly["introductoryOffer"] as? [String: Any])
        let price = try #require(Decimal(string: monthly["displayPrice"] as? String ?? ""))
        let offerPrice = try #require(Decimal(string: offer["displayPrice"] as? String ?? ""))

        #expect(offer["subscriptionPeriod"] as? String == "P1M")
        #expect(offer["numberOfPeriods"] as? Int == 1)
        #expect(offerPrice * 2 <= price)
    }
}
