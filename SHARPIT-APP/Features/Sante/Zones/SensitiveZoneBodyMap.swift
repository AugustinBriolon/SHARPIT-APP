import SwiftUI

/// Where each of the web's body parts (`COMMON_BODY_PARTS`) sits on a silhouette, and how a tap
/// on it reads as a part and a side. The part's name is the server's own string, so a zone picked
/// here is one the plan can check; a part the server adds later and the map does not know stays
/// a chip under it.
nonisolated enum SensitiveZoneBody {
    enum Face: String, CaseIterable, Hashable, Sendable {
        case front, back
    }

    /// The athlete's own side, as the web stores it.
    enum Side: String, Hashable, Sendable {
        case left = "LEFT"
        case right = "RIGHT"
        case none = "NA"
    }

    /// One place to touch. `x` and `y` are shares of the silhouette as the viewer sees it: on
    /// the front the athlete's left is on the viewer's right, on the back it is on the left.
    struct Spot: Identifiable, Hashable, Sendable {
        let part: String
        let side: Side
        let face: Face
        let x: Double
        let y: Double

        var id: String { "\(face.rawValue)-\(part)-\(side.rawValue)" }
    }

    /// `x` is the spot on the viewer's left; the other side is drawn mirrored.
    private static func pair(_ part: String, _ face: Face, x: Double, y: Double) -> [Spot] {
        let viewerLeft: Side = face == .front ? .right : .left
        let viewerRight: Side = face == .front ? .left : .right
        return [
            Spot(part: part, side: viewerLeft, face: face, x: x, y: y),
            Spot(part: part, side: viewerRight, face: face, x: 1 - x, y: y),
        ]
    }

    private static func single(_ part: String, _ face: Face, y: Double) -> Spot {
        Spot(part: part, side: .none, face: face, x: 0.5, y: y)
    }

    static let spots: [Spot] = {
        var spots: [Spot] = []
        // Face: what is felt from the front.
        spots.append(single("Cou", .front, y: 0.135))
        spots += pair("Épaule", .front, x: 0.29, y: 0.2)
        spots += pair("Pectoraux", .front, x: 0.41, y: 0.23)
        spots += pair("Bras", .front, x: 0.272, y: 0.29)
        spots += pair("Poignet", .front, x: 0.19, y: 0.5)
        spots.append(single("Abdominaux", .front, y: 0.34))
        spots += pair("Hanche", .front, x: 0.36, y: 0.47)
        spots += pair("Psoas", .front, x: 0.44, y: 0.45)
        spots.append(single("Bassin", .front, y: 0.515))
        spots += pair("Adducteurs", .front, x: 0.455, y: 0.575)
        spots += pair("Quadriceps", .front, x: 0.415, y: 0.635)
        // The onboarding's word for the same place: drawn on the zones page, never offered.
        spots += pair("Cuisse", .front, x: 0.415, y: 0.635)
        spots += pair("Genou", .front, x: 0.425, y: 0.725)
        spots += pair("Tibia", .front, x: 0.425, y: 0.81)
        spots += pair("Cheville", .front, x: 0.43, y: 0.905)
        spots += pair("Pied", .front, x: 0.41, y: 0.95)
        // Dos: the back of the body.
        spots.append(single("Cou", .back, y: 0.135))
        spots += pair("Trapèzes", .back, x: 0.44, y: 0.19)
        spots += pair("Épaule", .back, x: 0.29, y: 0.2)
        spots.append(single("Dos", .back, y: 0.23))
        spots += pair("Coude", .back, x: 0.262, y: 0.33)
        spots.append(single("Lombaires", .back, y: 0.4))
        spots += pair("Fessier", .back, x: 0.42, y: 0.49)
        spots += pair("Ischio", .back, x: 0.425, y: 0.62)
        spots += pair("Mollet", .back, x: 0.425, y: 0.8)
        spots += pair("Tendon d'Achille", .back, x: 0.43, y: 0.91)
        return spots
    }()

    static let mappedParts: Set<String> = Set(spots.map(\.part))

    static func isPaired(_ part: String) -> Bool {
        spots.contains { $0.part == part && $0.side != .none }
    }

    /// The parts French makes feminine, so the right one reads « Épaule droite ».
    private static let feminineParts: Set<String> = ["Cheville", "Cuisse", "Hanche", "Épaule"]

    /// « Genou gauche », « Épaule droite », « Genou · des deux côtés », « Lombaires ».
    static func caption(part: String?, side: String) -> String? {
        guard let part else { return nil }
        switch side {
        case "LEFT": return String(localized: "\(part) gauche")
        case "RIGHT": return feminineParts.contains(part) ? String(localized: "\(part) droite") : String(localized: "\(part) droit")
        case "BILATERAL": return String(localized: "\(part) · des deux côtés")
        default: return part
        }
    }
}
