import Foundation
import Testing
import UIKit
import SwiftUI
@testable import Sharpit

private func decodeFold(_ verdictExtras: String) throws -> TodayFold {
    let json = """
    {
      "apiVersion": 1, "trainingDayId": "2026-10-25", "empty": null,
      "verdict": {
        "eyebrow": "Ce matin", "headline": "Journée légère", "subline": "",
        "posture": "steady", "statusLabel": "Facile",
        \(verdictExtras)
      },
      "weather": null, "sessions": [], "signals": []
    }
    """
    let response = try JSONDecoder().decode(V1TodayResponse.self, from: Data(json.utf8))
    return TodayFoldMapper.map(response)
}

@Test func foldMapsSupportsAndDropsUnknownCodes() throws {
    let fold = try decodeFold(#""supportSignals": ["subjective_ok", "not_a_code", "hrv_ok"]"#)
    #expect(fold.plate.supportSignals == [.subjectiveOk, .hrvOk])
}

@Test func yesterdayLabelShowsOnlyWhenTheVerdictChanged() throws {
    let changed = try decodeFold(#""vsYesterday": "changed", "vsYesterdayVerdictLabel": "Hier : Prudence""#)
    #expect(changed.plate.yesterdayLabel == "Hier : Prudence")
    let same = try decodeFold(#""vsYesterday": "same", "vsYesterdayVerdictLabel": "Hier : Facile""#)
    #expect(same.plate.yesterdayLabel == nil)
    let legacy = try decodeFold(#""vsYesterdayLabel": "Changé depuis hier""#)
    #expect(legacy.plate.yesterdayLabel == nil)
}
