import Foundation
import Testing
@testable import Sharpit

/// What unkind data must not break: a title of spaces, a sport the app has no word for, a sheet
/// the app opens by itself over one the athlete asked for.
struct WorstCaseDataTests {
    @Test func aTitleOfSpacesIsNoTitle() {
        #expect(Optional("   ").named == nil)
        #expect(Optional(" \n\t").named == nil)
        #expect(String?.none.named == nil)
        #expect(Optional("  Footing ").named == "Footing")
    }

    @Test func everySportHasOneFrenchName() {
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        func session(_ type: String?) -> V1PlannedSessionItem { V1PlannedSessionItem(id: "s", date: day, type: type) }

        // The web's words (`ACTIVITY_TYPE_LABELS`): never the raw « Other », never two names.
        #expect(session("OTHER").displayType == "Autre")
        #expect(session("other").displayType == "Autre")
        #expect(session("STRENGTH").displayType == V1ActivityType.strength.label)
        #expect(session("PILATES").displayType == "Autre")
        #expect(session(nil).displayType == "Séance")
        #expect(GoalAnalyticsEngine.sportDisplayName("STRENGTH") == V1ActivityType.strength.label)
        #expect(V1ActivityType.strength.label == "Musculation")
        #expect(V1ActivityType.other.label == "Autre")
    }
}

struct WorstCaseReadoutTests {
    @Test func aTitleTypedOnTwoLinesReadsOnOne() {
        #expect(Optional("Natation\ntechnique").named == "Natation technique")
    }

    @Test func aLengthOfTimeIsSaidOneWay() {
        #expect(SharpitFigureFormat.duration(seconds: 14 * 3_600 + 59 * 60 + 59) == "14 h 59")
        #expect(SharpitFigureFormat.duration(seconds: 45) == "45 s")
        #expect(SharpitFigureFormat.duration(seconds: 0) == "0 min")
        #expect(SharpitFigureFormat.duration(seconds: -1) == "—")
        #expect(SharpitFigureFormat.duration(seconds: .infinity) == "—")
        #expect(SharpitFigureFormat.duration(minutes: 899) == "14 h 59")
        #expect(PlannedSessionFormat.duration(899) == "14 h 59")
        #expect(DoneBrickFormat.duration(4_800) == "1 h 20")
    }

}

@MainActor
struct RequestedSheetTests {
}
