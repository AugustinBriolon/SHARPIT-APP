import Foundation
import SwiftUI
import Testing
@testable import Sharpit

private func spot(_ part: String, _ side: SensitiveZoneBody.Side, _ face: SensitiveZoneBody.Face = .front) throws -> SensitiveZoneBody.Spot {
    try #require(SensitiveZoneBody.spots.first { $0.part == part && $0.side == side && $0.face == face })
}

@Test func everyPartTheWebOffersHasAPlaceOnTheBody() {
    for part in OnboardingInjuryDraft.bodyParts {
        #expect(SensitiveZoneBody.mappedParts.contains(part), "\(part)")
    }
}

@Test func theFrontMirrorsTheAthletesSidesAndTheBackDoesNot() throws {
    #expect(try spot("Genou", .left).x > 0.5)
    #expect(try spot("Épaule", .left, .back).x < 0.5)
}

@Test func theChosenZoneIsNamedInPlainFrench() {
    #expect(SensitiveZoneBody.caption(part: "Genou", side: "LEFT") == "Genou gauche")
    #expect(SensitiveZoneBody.caption(part: "Épaule", side: "RIGHT") == "Épaule droite")
    #expect(SensitiveZoneBody.caption(part: "Mollet", side: "BILATERAL") == "Mollet · des deux côtés")
    #expect(SensitiveZoneBody.caption(part: "Dos", side: "NA") == "Dos")
}

/// The web's `COMMON_BODY_PARTS`: none of them should fall back to a chip under the body.
@Test func everyCommonBodyPartHasAPlaceOnTheBody() {
    let common = [
        "Pied", "Cheville", "Tendon d'Achille", "Mollet", "Tibia", "Genou", "Quadriceps", "Ischio",
        "Adducteurs", "Hanche", "Fessier", "Psoas", "Bassin", "Abdominaux", "Lombaires", "Dos",
        "Trapèzes", "Épaule", "Pectoraux", "Cou", "Bras", "Coude", "Poignet",
    ]
    for part in common {
        #expect(SensitiveZoneBody.mappedParts.contains(part), "\(part)")
    }
}

/// A spot off the body reads as a misplaced dot: every one sits on the body map's drawing — a
/// muscle or the skin of its face (`MuscleFigure`, 100 × 200).
@Test func everySpotSitsOnTheBody() {
    for spot in SensitiveZoneBody.spots {
        let front = spot.face == .front
        let shapes = MuscleOutlines.skin(front: front) + MuscleOutlines.muscles(front: front).map(\.1)
        let point = CGPoint(x: spot.x * 100, y: spot.y * 200)
        #expect(
            shapes.contains { $0.path { $0 }.contains(point) },
            "\(spot.part) \(spot.side.rawValue) on the \(spot.face.rawValue)"
        )
    }
}
