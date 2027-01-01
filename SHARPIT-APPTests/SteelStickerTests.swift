import Foundation
import SwiftUI
import Testing
@testable import Sharpit

struct SteelStickerTests {
    private let page = CGSize(width: 280, height: 278)
    private static func ids(_ count: Int) -> [String] { Array(JournalCatalogue.all.map(\.id).prefix(count)) }

    /// However many are stuck, each is whole on the page, apart from the others, and always lies the same way.
    @Test(arguments: [1, 2, 5, 9, 10, 13, 16, 23, 40])
    func stickersLieWholeAndApart(count: Int) {
        let ids = Self.ids(count), laid = SteelStickerLayout.laid(ids, in: page)
        #expect(laid.centres.count == count && laid == SteelStickerLayout.laid(ids, in: page))
        // The picture takes two thirds of its square, whose corners are empty.
        let half = laid.side * 0.4
        for (index, centre) in laid.centres.enumerated() {
            #expect(centre.x >= half && centre.x <= page.width - half && centre.y >= half && centre.y <= page.height - half)
            for other in laid.centres.dropFirst(index + 1) { #expect(hypot(centre.x - other.x, centre.y - other.y) >= laid.side * 0.88) }
        }
    }

    @Test func stickersShrinkAsThePageFills() {
        let sides = [1, 4, 9, 12, 16, 23, 40].map { SteelStickerLayout.laid(Self.ids($0), in: page).side }
        #expect(sides == sides.sorted(by: >) && sides[0] == SteelStickerLayout.most)
        // All of the athlete's own still read, and take a finger.
        #expect(sides[5] >= 44)
    }

    /// One placed by hand keeps its spot, and the others leave it that one.
    @Test func noneComesOverOnePlacedByHand() {
        let ids = Self.ids(9), free = SteelStickerLayout.laid(ids, in: page), corner = free.centres[8]
        let laid = SteelStickerLayout.laid(ids, in: page, put: [ids[2]: corner])
        #expect(laid.centres[2] == corner && laid.side == free.side)
        for index in ids.indices where index != 2 { #expect(hypot(laid.centres[index].x - corner.x, laid.centres[index].y - corner.y) >= laid.side * 0.88) }
    }

    @Test func aStickerStaysWhereItWasPut() throws {
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/places.json")
        let places = SteelStickerPlaces(file: file)
        places.put("zinc", at: UnitPoint(x: 0.25, y: 0.75), on: "2026-12-28")
        #expect(SteelStickerPlaces(file: file).place(of: "zinc", on: "2026-12-28") == UnitPoint(x: 0.25, y: 0.75))
        #expect(places.place(of: "zinc", on: "2026-12-27") == nil)
        places.put("zinc", at: nil, on: "2026-12-28")
        #expect(SteelStickerPlaces(file: file).place(of: "zinc", on: "2026-12-28") == nil)
        for day in 10..<90 { places.put("zinc", at: .center, on: "2027-\(day)") }
        #expect(BackupExclusion.isExcluded(file))
        #expect(places.place(of: "zinc", on: "2027-10") == nil && places.place(of: "zinc", on: "2027-89") == .center)
        places.erase()
        #expect(places.place(of: "zinc", on: "2027-89") == nil && !FileManager.default.fileExists(atPath: file.path()))
    }

    @Test func whatIsTakenTogetherIsReadInTheDaysKept() {
        func day(_ yes: String...) -> [String: JournalFactorState] { Dictionary(uniqueKeysWithValues: yes.map { ($0, .yes) }) }
        let trio = Array(repeating: day("zinc", "creatine", "magnesium"), count: 8), ids = ["zinc", "creatine", "magnesium", "omega3"]
        #expect(SteelStickerFamily.together(ids, in: trio + [day("omega3"), day("creatine", "omega3")]) == ["zinc", "creatine", "magnesium"])
        // Too few days, or nothing that goes together: no offer.
        #expect(SteelStickerFamily.together(ids, in: Array(trio.prefix(3))) == nil)
        #expect(SteelStickerFamily.together(ids, in: (0..<12).map { $0.isMultiple(of: 2) ? day("zinc") : day("creatine") }) == nil)
    }

    @Test func everyThingFollowedHasItsPlaceOnce() {
        let factors = JournalCatalogue.all.filter { $0.kind == .factor }
        let families = SteelStickerFamily.all(night: factors.filter { $0.window == .priorNight }, day: factors.filter { $0.window == .calendarDay }, own: [JournalCustomItem(id: "custom_1", label: "kiné", enabled: true)])
        let ids = families.flatMap(\.stickers).map(\.id)
        #expect(ids.count == factors.count + 1 && Set(ids).count == ids.count)
        #expect(families.last?.stickers.first?.face == .letter("K"))
    }

    @Test @MainActor func aStickerTakenOffLeavesNoAnswer() async {
        let journal = SteelBodyDemo.store().journal
        await journal.load()
        #expect(journal.entry.state(of: "zinc") == .yes)
        journal.set(factorId: "zinc", to: .unset)
        #expect(journal.entry.state(of: "zinc") == .unset)
    }

    @Test func theFaceIsWhatTheMorningSaid() {
        let said = V1WellnessEntry(mood: 5, energyLevel: 4, perceivedSoreness: 8, stressLevel: 4, notes: nil)
        #expect(SteelMorningAnswers(checkin: said, moodLabel: nil) == SteelMorningAnswers(mood: 4, energy: 3, soreness: 3, stress: 3))
        // Until the check-in is read, the mood the journal holds: a face with its mouth, and plain eyes.
        #expect(SteelMorningAnswers(checkin: nil, moodLabel: "Bien") == SteelMorningAnswers(mood: 3, energy: 3))
        #expect(SteelMorningAnswers(checkin: nil, moodLabel: nil) == nil)
        #expect(SteelMorningAnswers(mood: 4, energy: 3).said == "Humeur : Top, Énergie : En forme")
    }

    @Test @MainActor func everyFaceIsCutIntoASticker() {
        for answers in [SteelMorningAnswers(mood: 0), SteelMorningAnswers(mood: 4, energy: 3, soreness: 3, stress: 3), SteelMorningAnswers(mood: 1, energy: 0, soreness: 4, stress: 4)] { _ = SteelStickerCut.of(.morning(answers)) }
    }

    @Test func aStepIsTheNearestToTheFinger() {
        func step(_ x: CGFloat) -> Int { SteelStepTrack.step(at: x, width: 332, of: 5) }
        #expect([-40, 16, 50, 60, 166, 316, 400].map(step) == [0, 0, 0, 1, 2, 4, 4])
    }

    @Test func aSealSaysWhatWasDone() {
        #expect(SteelSeal.value("12 207 / 10 000") == "12 207")
        #expect(SteelSeal.value("41 min / ≥ 20 min") == "41 min")
        #expect(SteelSeal.value(nil) == nil)
        func line(_ id: String, _ status: JournalAutoStatus, _ detail: String?) -> V1JournalAutoChecklistItem { .init(id: id, label: "Stress sous cible", status: status, detail: detail) }
        #expect(SteelSeal.name(line("stress_ok", .done, nil)) == "Stress")
        #expect(SteelSeal.holds(line("steps_10k", .missed, "6 280 / 10 000")) && !SteelSeal.holds(line("strength_20", .missed, "0 min / ≥ 20 min")))
        #expect(!SteelSeal.holds(line("nap", .missed, "Aucune sieste")) && !SteelSeal.holds(line("sleep_target", .unavailable, "Données absentes")))
    }
}
