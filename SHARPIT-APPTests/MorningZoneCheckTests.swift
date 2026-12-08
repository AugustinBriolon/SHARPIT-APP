import Foundation
import Testing
@testable import Sharpit

/// The next-morning check (web ADR-181): what the push carries, where a tap leads, what the sheet says.
@Suite struct MorningZoneCheckTests {
    private let payload: [AnyHashable: Any] = [
        "aps": ["category": "SESSION_CHECK_IN_PAIN", "thread-id": "session-done"],
        "url": "/zones/morning-check",
        "morningCheck": [
            "noteId": "n1",
            "activityId": "a1",
            "zoneTitle": "Genou droit",
            "sessionName": "ta course seuil",
            "eveningSeverity": 4,
        ],
    ]

    @Test func aTapOpensTheMorningSheetWithWhatThePushCarries() throws {
        let destination = PushNotificationManager.destination(for: payload)
        let check = MorningZoneCheck(
            noteId: "n1", activityId: "a1", zoneTitle: "Genou droit", sessionName: "ta course seuil", eveningSeverity: 4
        )
        #expect(destination == .morningCheck(check))
    }

    @Test func withoutItsPayloadTheTapOpensRésumé() {
        var bare = payload
        bare["morningCheck"] = nil
        #expect(PushNotificationManager.destination(for: bare) == .tab(.today))
    }

    @Test func theServersReadingOfTheNightPicksThePillAndTheSentence() {
        #expect(MorningZoneOutcome(overnight: "settled") == .settled)
        #expect(MorningZoneOutcome(overnight: "rose") == .rose)
        #expect(MorningZoneOutcome(overnight: nil) == .noted)
        #expect(MorningZoneOutcome.settled.pill?.text == "Redescendue")
        #expect(MorningZoneOutcome.rose.pill?.status == .watch)
        #expect(MorningZoneOutcome.noted.pill == nil)
    }

    @MainActor
    @Test func theSheetNamesTheZoneTheSessionAndLastEvening() {
        let check = MorningZoneCheck(
            noteId: "n1", activityId: "a1", zoneTitle: "Genou droit", sessionName: "ta course seuil", eveningSeverity: 4
        )
        #expect(MorningZoneReadout.title(check) == "Genou droit, ce matin")
        #expect(MorningZoneReadout.subtitle(check) == "Après ta course seuil d’hier")
        #expect(MorningZoneReadout.overnight(evening: 4, morning: nil) == "Hier soir : 4")
        #expect(MorningZoneReadout.overnight(evening: 4, morning: 4) == "Comme hier soir")
        #expect(MorningZoneReadout.overnight(evening: 4, morning: 3) == "↓ 1 depuis hier soir")
        #expect(MorningZoneReadout.overnight(evening: 4, morning: 7) == "↑ 3 depuis hier soir")
    }

    @Test func theStatusDecodesTheNightAndStaysReadableWithoutIt() throws {
        let withNight = try JSONDecoder().decode(
            V1PostSessionStatus.self, from: Data(#"{"checkIn":null,"adaptFocus":"x","overnight":"rose"}"#.utf8)
        )
        #expect(withNight.overnight == "rose")
        let without = try JSONDecoder().decode(V1PostSessionStatus.self, from: Data(#"{"checkIn":null,"adaptFocus":null}"#.utf8))
        #expect(without.overnight == nil)
    }
}
