import Foundation
import Photos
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

    @Test func thePanelsLinesNeverRepeatTheCameraOfItsStrip() {
        // The camera leads the photo strip; the lines under it never repeat it.
        #expect(CoachAttachment.panelRows == [.library, .plannedSession, .doneSession])
        #expect(CoachAttachment.library.panelLabel == "Toutes les photos")
        #expect(Set(CoachAttachment.allCases.map(\.label)).isDisjoint(with: Set(CoachQuickAction.allCases.map(\.label))))
    }

    @Test func theStripShowsPhotosOnlyOnceTheLibraryIsOpen() {
        #expect(CoachRecentPhotos.access(of: .authorized) == .granted)
        // The pictures the athlete chose are enough for the strip.
        #expect(CoachRecentPhotos.access(of: .limited) == .granted)
        #expect(CoachRecentPhotos.access(of: .notDetermined) == .unknown)
        #expect(CoachRecentPhotos.access(of: .denied) == .refused)
        #expect(CoachRecentPhotos.access(of: .restricted) == .refused)
    }

    @MainActor @Test func thePanelTakesTheHeightOfTheLastRealKeyboard() {
        let kept = CoachKeyboardHeight.last
        defer { CoachKeyboardHeight.last = kept; CoachKeyboardHeight.panelIsUp = false }
        CoachKeyboardHeight.record(360)
        #expect(CoachKeyboardHeight.last == 360)
        // The panel's own rise, and a keyboard's accessory bar alone, never set it.
        CoachKeyboardHeight.panelIsUp = true
        CoachKeyboardHeight.record(300)
        CoachKeyboardHeight.panelIsUp = false
        CoachKeyboardHeight.record(44)
        #expect(CoachKeyboardHeight.last == 360)
    }
}
