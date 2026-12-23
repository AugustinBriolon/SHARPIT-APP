import RealityKit
import SwiftUI

/// A place on the steel figure, by the server's own name for it, on the athlete's own side.
nonisolated struct SteelBodySpot: Equatable, Sendable {
    /// « LEFT », « RIGHT », or « NA » where the body has one.
    var part: String
    var side: String

    /// How the metal is marked there: round a joint, round a limb, in one face, or the whole of the hips.
    enum Shape: Sendable { case joint, band, face, hips }

    private struct Seat {
        /// The limb it is on, nil on the trunk.
        var limb: String?
        /// Along the limb, or up the trunk from the hips, in metres.
        var at: Float
        /// Away from the middle of the trunk, in metres.
        var aside: Float = 0
        /// 1 in front, −1 behind, 0 all round.
        var facing: Float = 0
        var shape = Shape.joint
    }

    private static let seats: [String: Seat] = [
        "Cou": .init(at: 0.6, shape: .band),
        "Épaule": .init(limb: "upperArm", at: 0.12),
        "Pectoraux": .init(at: 0.38, aside: 0.1, facing: 1, shape: .face),
        "Trapèzes": .init(at: 0.46, aside: 0.09, facing: -1, shape: .face),
        "Dos": .init(at: 0.33, facing: -1, shape: .face),
        "Abdominaux": .init(at: 0.2, facing: 1, shape: .face),
        "Lombaires": .init(at: 0.1, facing: -1, shape: .face),
        "Bras": .init(limb: "upperArm", at: 0.5, shape: .band),
        "Coude": .init(limb: "upperArm", at: 1),
        "Poignet": .init(limb: "forearm", at: 0.94),
        "Bassin": .init(at: 0, shape: .hips),
        "Psoas": .init(at: 0.06, aside: 0.08, facing: 1, shape: .face),
        "Hanche": .init(at: 0, aside: 0.18),
        "Fessier": .init(at: -0.03, aside: 0.09, facing: -1, shape: .face),
        "Adducteurs": .init(limb: "thigh", at: 0.3, shape: .band),
        "Quadriceps": .init(limb: "thigh", at: 0.55, facing: 1, shape: .face),
        "Cuisse": .init(limb: "thigh", at: 0.5, shape: .band),
        "Ischio": .init(limb: "thigh", at: 0.6, facing: -1, shape: .face),
        "Genou": .init(limb: "thigh", at: 1),
        "Tibia": .init(limb: "shin", at: 0.45, facing: 1, shape: .face),
        "Mollet": .init(limb: "shin", at: 0.35, facing: -1, shape: .face),
        "Tendon d'Achille": .init(limb: "shin", at: 0.78, facing: -1, shape: .face),
        "Cheville": .init(limb: "shin", at: 0.84, shape: .band),
        "Pied": .init(limb: "shin", at: 1),
    ]

    private static let singles: Set<String> = ["Cou", "Dos", "Abdominaux", "Lombaires", "Bassin"]
    /// The two the figure cannot tell apart from their neighbours: the sentence's word gives them.
    private static let unsaid: Set<String> = ["Cuisse"]

    /// Every place a finger can mean among those the server offers.
    static func all(offered: [String]) -> [SteelBodySpot] {
        offered.filter { seats[$0] != nil && !unsaid.contains($0) }.flatMap { part in
            (singles.contains(part) ? ["NA"] : ["LEFT", "RIGHT"]).map { SteelBodySpot(part: part, side: $0) }
        }
    }

    /// The marks of a zone, on both sides when it is on both; none for a place the figure does not have.
    static func marks(part: String?, side: String, level: Double) -> [SteelBodyMark] {
        guard let part, seats[part] != nil else { return [] }
        let sides = singles.contains(part) ? ["NA"] : side == "BILATERAL" || side == "NA" ? ["LEFT", "RIGHT"] : [side]
        return sides.map { SteelBodyMark(spot: SteelBodySpot(part: part, side: $0), level: level) }
    }

    private var seat: Seat { Self.seats[part] ?? Seat(at: 0) }
    var shape: Shape { seat.shape }

    var isOnTrunk: Bool { seat.limb == nil }

    /// Which way it looks, zero for what is seen from all round.
    var facing: SIMD3<Float> { [seat.facing, 0, 0] }

    /// The figure looks along x: its left hand is on the side its rig calls right.
    private var isRigRight: Bool { side == "LEFT" }

    private func bone(on motion: ExerciseMotion) -> Mannequin.Bone? {
        seat.limb.flatMap { limb in Mannequin.bones(motion, at: 0).first { $0.name == limb + (isRigRight ? "R" : "L") } }
    }

    func position(on motion: ExerciseMotion) -> SIMD3<Float> {
        if let bone = bone(on: motion) {
            let along: SIMD3<Float> = (bone.to - bone.from) * seat.at
            let out: SIMD3<Float> = facing * 0.045
            return bone.from + along + out
        }
        let hips = Mannequin.bones(motion, at: 0).first { $0.segment == "torso" }?.from ?? [0, 0.92, 0]
        let depth: Float = Mannequin.torsoDepth / 2 - 0.02
        let ahead: Float = seat.facing * depth
        let hand: Float = side == "NA" ? 0 : isRigRight ? -1 : 1
        let aside: Float = seat.aside * hand
        return hips + SIMD3<Float>(ahead, seat.at, aside)
    }

    /// Along what a band turns.
    func axis(on motion: ExerciseMotion) -> SIMD3<Float> {
        bone(on: motion).map { simd_normalize($0.to - $0.from) } ?? [0, 1, 0]
    }

    /// The place a finger means: the nearest one on the side shown, within its reach.
    static func nearest(to touch: CGPoint, among spots: [SteelBodySpot], lens: SteelFigureLens, motion: ExerciseMotion, turned: Float, size: CGSize) -> SteelBodySpot? {
        var best: (spot: SteelBodySpot, away: CGFloat)?
        for spot in spots where spot.seat.facing == 0 || lens.faces(spot.facing, turned: turned) {
            let place = lens.place(spot.position(on: motion), turned: turned, in: size)
            let away = hypot(place.x - touch.x, place.y - touch.y)
            if away < best?.away ?? 44 { best = (spot, away) }
        }
        return best?.spot
    }
}

/// A place on the figure and how hot its metal is, 0.4 to 1.
nonisolated struct SteelBodyMark: Equatable, Sendable {
    var spot: SteelBodySpot
    var level: Double

    /// A pain from 0 to 10, on the heat of steel.
    static func level(ofPain severity: Int?) -> Double { 0.46 + 0.054 * Double(severity ?? 0) }

    @MainActor
    func entity(on motion: ExerciseMotion) -> Entity {
        let metal = SteelMill.hot(level)
        let limb = Mannequin.limbRadius
        let mark = switch spot.shape {
        case .joint: ModelEntity(mesh: .generateSphere(radius: limb + (spot.part == "Épaule" ? 0.022 : 0.011)), materials: [metal])
        case .band: ModelEntity(mesh: .generateCylinder(height: 0.1, radius: limb + 0.008), materials: [metal])
        // An inlay, level with the metal round it: a ball there stuck out of the body.
        case .face: ModelEntity(mesh: .generateSphere(radius: 0.066), materials: [metal])
        case .hips: ModelEntity(mesh: .generateBox(size: [Mannequin.torsoDepth + 0.016, 0.246, Mannequin.torsoWidth - 0.034], cornerRadius: 0.092), materials: [metal])
        }
        if spot.shape == .face { mark.scale = [spot.isOnTrunk ? 0.42 : 0.62, 1, spot.isOnTrunk ? 1 : 0.8] }
        mark.position = spot.position(on: motion)
        if spot.shape == .band { mark.orientation = simd_quatf(from: [0, 1, 0], to: spot.axis(on: motion)) }
        return mark
    }
}

/// The body at rest on the steel, marked or warm where something is said, turned by a finger.
struct SteelBodyFigure: View {
    var heat: SteelMill.Heat = .levels([:])
    var touched: ((SteelBodySpot) -> Void)?
    var offered: [String] = []
    var turned: (() -> Void)?

    static let view = SIMD3<Float>(1.6, 0.14, 0.42)

    static func lens(_ size: CGSize) -> SteelFigureLens {
        SteelFigureLens(SteelExerciseFigure.standing, still: 0, wide: Float(size.width / max(1, size.height)), from: view)
    }

    var body: some View {
        SteelExerciseFigure(
            key: SteelExerciseFigure.standingKey, heat: heat, hold: 0, from: Self.view,
            touched: touched.map { touched in { point, angle, size in
                let spots = SteelBodySpot.all(offered: offered)
                if let spot = SteelBodySpot.nearest(to: point, among: spots, lens: Self.lens(size), motion: SteelExerciseFigure.standing, turned: angle, size: size) { touched(spot) }
            } },
            turned: turned
        )
        // Its shadow is wider than the picture: it fades out rather than show the edge.
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 26)
            }
        }
    }
}

extension SteelMuscles {
    /// Heat where muscles still have to recover; what is fresh stays bare metal.
    nonisolated static func heat(of muscles: [V1MuscleFreshnessEntry]) -> [Part: Double] {
        muscles.filter { $0.state == .fatigued || $0.state == .exhausted }.reduce(into: [:]) { heat, entry in
            guard let muscle = Muscle(rawValue: entry.muscle) else { return }
            let level = 0.42 + 0.58 * Double(100 - entry.freshnessPct) / 100
            for part in parts(of: muscle) { heat[part] = max(heat[part] ?? 0, level) }
        }
    }
}
