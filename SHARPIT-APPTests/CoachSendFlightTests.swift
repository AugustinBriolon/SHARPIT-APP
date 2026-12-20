import Foundation
import Testing
import UIKit
@testable import Sharpit

/// A question flies from the box to its bubble (the athlete's call, 2026-12-20).
@MainActor
@Suite struct CoachSendFlightTests {
    private let field = CGRect(x: 64, y: 780, width: 220, height: 22)
    private let bubble = CGRect(x: 230, y: 120, width: 150, height: 44)

    @Test func theWordsStartOnTheFieldsWordsAndLandOnTheBubble() {
        let flight = CoachSendFlight()
        flight.launch(text: "Et ça ?", wordsFrom: field, photo: nil, photoFrom: nil)
        #expect(!flight.isReady)
        flight.attach(to: "q1")
        #expect(flight.hides("q1"))
        #expect(!flight.hides("q0"))
        flight.bubbleLaidOut(bubble, for: "q1")
        #expect(flight.isReady)

        let leg = try! #require(flight.textLeg)
        // The copy's words sit on the field's: its origin is the field's, less the bubble's padding.
        let start = CoachSendFlight.frame(of: leg, at: 0, keepsSize: true)
        #expect(start.origin == CGPoint(x: 64 - 15, y: 780 - 11))
        #expect(start.size == bubble.size)
        #expect(CoachSendFlight.frame(of: leg, at: 1, keepsSize: true) == bubble)
    }

    @Test func itFollowsTheBubbleWhileTheThreadScrolls() {
        let flight = CoachSendFlight()
        flight.launch(text: "Et ça ?", wordsFrom: field, photo: nil, photoFrom: nil)
        flight.attach(to: "q1")
        flight.bubbleLaidOut(bubble, for: "q1")
        let risen = bubble.offsetBy(dx: 0, dy: -300)
        flight.bubbleLaidOut(risen, for: "q1")
        #expect(CoachSendFlight.frame(of: flight.textLeg!, at: 1, keepsSize: true) == risen)
    }

    @Test func aPhotoWaitsForItsPictureAndGrowsIntoIt() {
        let flight = CoachSendFlight()
        let thumbnail = CGRect(x: 24, y: 700, width: 64, height: 64)
        flight.launch(text: "", wordsFrom: field, photo: UIImage(), photoFrom: thumbnail)
        flight.attach(to: "q1")
        flight.bubbleLaidOut(bubble, for: "q1")
        #expect(!flight.isReady)
        let picture = CGRect(x: 232, y: 0, width: 148, height: 148)
        flight.photoLaidOut(picture, for: "q1")
        #expect(flight.isReady)
        #expect(CoachSendFlight.frame(of: flight.photoLeg!, at: 0, keepsSize: false) == thumbnail)
        #expect(CoachSendFlight.frame(of: flight.photoLeg!, at: 0.5, keepsSize: false).width == 106)
        // Sent alone, the photo's question appears where it stands: no words left the field.
        #expect(CoachSendFlight.frame(of: flight.textLeg!, at: 0, keepsSize: true) == bubble)
    }

    @Test func onlyTheFirstQuestionAfterTheTapIsTaken() {
        let flight = CoachSendFlight()
        flight.attach(to: "old")
        #expect(!flight.hides("old"))
        flight.launch(text: "Oui", wordsFrom: field, photo: nil, photoFrom: nil)
        flight.attach(to: "q1")
        flight.attach(to: "q2")
        #expect(flight.hides("q1"))
        flight.finish()
        #expect(!flight.hides("q1"))
        #expect(!flight.isActive)
    }
}
