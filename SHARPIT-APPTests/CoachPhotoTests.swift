import Foundation
import Testing
import UIKit
@testable import Sharpit

@Suite struct CoachPhotoTests {
    private func picture(_ width: CGFloat, _ height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            // Noise, the worst case for JPEG.
            for y in stride(from: 0, to: Int(height), by: 8) {
                for x in stride(from: 0, to: Int(width), by: 8) {
                    UIColor(hue: .random(in: 0...1), saturation: 1, brightness: .random(in: 0...1), alpha: 1).setFill()
                    context.fill(CGRect(x: x, y: y, width: 8, height: 8))
                }
            }
        }
    }

    @Test func aLargePictureIsBroughtDownToItsLongEdgeAndASmallOneLeftAlone() {
        #expect(CoachPhoto.sentSize(for: CGSize(width: 4_032, height: 3_024)) == CGSize(width: 1_024, height: 768))
        #expect(CoachPhoto.sentSize(for: CGSize(width: 3_024, height: 4_032)) == CGSize(width: 768, height: 1_024))
        #expect(CoachPhoto.sentSize(for: CGSize(width: 640, height: 480)) == CGSize(width: 640, height: 480))
        #expect(CoachPhoto.sentSize(for: .zero) == .zero)
    }

    @Test func whatIsSentFitsTheServersLimit() throws {
        let jpeg = try #require(CoachPhoto.prepared(picture(4_032, 3_024)))
        #expect(jpeg.count <= CoachPhoto.maximumBytes)
        let url = try #require(CoachPhoto.filePart(jpeg)["url"] as? String)
        #expect(url.hasPrefix("data:image/jpeg;base64,"))
        #expect(url.count <= 600_000)
        let sent = try #require(UIImage(data: jpeg))
        #expect(max(sent.size.width, sent.size.height) == 1_024)
    }

    @Test func aQuestionGoesWithItsPhotoFirstAndIsSavedWithoutIt() throws {
        let message = CoachMessage(role: .user, text: "Mon repas", photo: Data([1, 2, 3]))
        let sent = try #require(CoachChatClient.wireMessage(message)["parts"] as? [[String: Any]])
        #expect(sent.count == 2)
        #expect(sent[0]["type"] as? String == "file")
        #expect(sent[0]["mediaType"] as? String == "image/jpeg")
        #expect(sent[1]["text"] as? String == "Mon repas")

        let saved = try CoachConversationClient.body(for: [message])
        let text = String(decoding: saved, as: UTF8.self)
        #expect(!text.contains("base64"))
        #expect(text.contains(CoachPhoto.markerType))
    }

    @Test func onlyTheQuestionBeingAnsweredCarriesItsPhoto() throws {
        let thread = [
            CoachMessage(role: .user, text: "Avant", photo: Data([1])),
            CoachMessage(role: .assistant, text: "Vu", parts: []),
            CoachMessage(role: .user, text: "Et là ?", photo: Data([2])),
        ]
        let wire = try #require(CoachChatRequest.thread(thread).body["messages"] as? [[String: Any]])
        let kinds = wire.map { ($0["parts"] as? [[String: Any]])?.first?["type"] as? String }
        #expect(kinds[0] == CoachPhoto.markerType)
        #expect(kinds[2] == "file")
    }

    @Test func aStoredQuestionRemembersItHadAPhoto() throws {
        let stored = JSONValue.object([
            "id": .string("u1"),
            "role": .string("user"),
            "parts": .array([
                .object(["type": .string(CoachPhoto.markerType), "data": .object([:])]),
                .object(["type": .string("text"), "text": .string("Mon repas")]),
            ]),
        ])
        let message = try #require(CoachMessage(stored: stored))
        #expect(message.hadPhoto)
        #expect(message.photo == nil)
        #expect(message.text == "Mon repas")
        #expect(CoachMessage(role: .user, text: "Sans").hadPhoto == false)
    }

    @Test func theCardListsTheCameraOnlyWhereThereIsOne() {
        #expect(CoachAttachment.menuRows(hasCamera: false) == [.library, .plannedSession, .doneSession])
        #expect(CoachAttachment.menuRows(hasCamera: true).first == .camera)
        #expect(Set(CoachAttachment.allCases.map(\.menuLabel)).isDisjoint(with: Set(CoachQuickAction.allCases.map(\.label))))
    }

    @Test func theMenuGrowsAroundThePlusAndStaysOnScreen() {
        let screen = CGSize(width: 402, height: 874)
        // The keyboard up: the « + » sits mid-screen and the menu stands around it.
        let raised = CGRect(x: 22, y: 488, width: 44, height: 44)
        let height = CoachAttachLayout.menuHeight(rows: 4, dividers: 0)
        let menu = CoachAttachLayout.menuFrame(height: height, anchor: raised, screen: screen, topInset: 62)
        #expect(menu.contains(CGPoint(x: raised.midX, y: raised.midY)))
        #expect(menu.height == height)
        // Its lowest action's line is centred on the « + ».
        let lowestRowMidY = menu.maxY - CoachAttachLayout.menuPadding - CoachAttachLayout.rowHeight / 2
        #expect(lowestRowMidY == raised.midY)
        // The keyboard down: the « + » is at the foot of the screen; the lowest line still sits on it.
        let resting = CGRect(x: 22, y: 800, width: 44, height: 44)
        let low = CoachAttachLayout.menuFrame(height: height, anchor: resting, screen: screen, topInset: 62)
        #expect(low.maxY - CoachAttachLayout.menuPadding - CoachAttachLayout.rowHeight / 2 == resting.midY)
        #expect(low.maxY <= screen.height - CoachAttachLayout.bottomGap)
        // Nine lines mid-conversation still fit under the status bar.
        let tall = CoachAttachLayout.menuFrame(height: CoachAttachLayout.menuHeight(rows: 9, dividers: 1), anchor: resting, screen: screen, topInset: 62)
        #expect(tall.minY >= 62 && tall.maxY <= screen.height - CoachAttachLayout.bottomGap)
        // A menu taller than the room over a raised « + » keeps its last line on it and is cut
        // at the top (it scrolls), never pushed down over the keys.
        let crowded = CoachAttachLayout.menuFrame(height: CoachAttachLayout.menuHeight(rows: 12, dividers: 1), anchor: raised, screen: screen, topInset: 62)
        #expect(crowded.minY == 70)
        #expect(crowded.maxY - CoachAttachLayout.menuPadding - CoachAttachLayout.rowHeight / 2 == raised.midY)
    }

    @Test func theCameraCardTakesTheKeyboardsPlaceAsChatGPTs() {
        let screen = CGSize(width: 402, height: 874)
        // Measured on ChatGPT: from 128 pt over the box to 12 pt off the edge, 11 pt from the sides.
        let card = CoachAttachLayout.cardFrame(anchor: CGRect(x: 22, y: 488, width: 44, height: 44), screen: screen, topInset: 62)
        #expect(card == CGRect(x: 11, y: 360, width: 380, height: 502))
        // The keyboard down, it keeps a camera's height rather than hugging the box.
        let low = CoachAttachLayout.cardFrame(anchor: CGRect(x: 22, y: 800, width: 44, height: 44), screen: screen, topInset: 62)
        #expect(low.height == CoachAttachLayout.minimumCardHeight)
        // A picture lands on the thumbnail's place, over the « + ».
        let landing = CoachAttachLayout.landingFrame(anchor: CGRect(x: 22, y: 488, width: 44, height: 44))
        #expect(landing.maxY < 488 && landing.width == 64)
    }

    @Test func withoutKeyboardTheCardIsLaidInTheAppsTopLayer() {
        #expect(CoachAttachOverlayWindow.isTopLayer("UITextEffectsWindow"))
        #expect(!CoachAttachOverlayWindow.isTopLayer("UIWindow"))
    }

    @MainActor @Test func theEmptyKeyboardTakesTheHeightOfTheLastRealOne() {
        let kept = CoachKeyboardHeight.last
        defer { CoachKeyboardHeight.last = kept; CoachKeyboardHeight.isHeld = false }
        CoachKeyboardHeight.record(352)
        #expect(CoachKeyboardHeight.last == 352)
        // Its own rise, and an accessory bar alone, never set it.
        CoachKeyboardHeight.isHeld = true
        CoachKeyboardHeight.record(300)
        CoachKeyboardHeight.isHeld = false
        CoachKeyboardHeight.record(44)
        #expect(CoachKeyboardHeight.last == 352)
    }
}
