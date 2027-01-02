import SwiftUI
import simd

/// A place on the body, by the server's own name for it, on the athlete's own side.
nonisolated struct SteelBodySpot: Equatable, Sendable {
    /// « LEFT », « RIGHT », or « NA » where the body has one.
    var part: String
    var side: String

    /// The body's points at its middle, on the left and on the right, and how far it goes, in metres.
    private static let seats: [String: (left: Int, right: Int, reach: Float)] = [
        "Cou": (28_254, 28_254, 0.075), "Épaule": (47_512, 7_338, 0.1), "Pectoraux": (38_987, 15_838, 0.09), "Trapèzes": (38_914, 16_577, 0.085),
        "Dos": (28_629, 28_629, 0.13), "Abdominaux": (25_888, 25_888, 0.13), "Lombaires": (28_588, 28_588, 0.11), "Bras": (49_031, 6_323, 0.085),
        "Coude": (50_054, 5_075, 0.075), "Poignet": (51_503, 3_335, 0.065), "Bassin": (27_891, 27_891, 0.12), "Psoas": (37_727, 16_765, 0.075),
        "Hanche": (45_706, 9_219, 0.085), "Fessier": (38_916, 16_200, 0.1), "Adducteurs": (32_364, 22_223, 0.08), "Quadriceps": (39_435, 15_061, 0.1),
        "Cuisse": (39_435, 15_061, 0.1), "Ischio": (39_239, 16_122, 0.1), "Genou": (37_771, 16_782, 0.075), "Tibia": (37_830, 16_856, 0.08),
        "Mollet": (38_509, 16_566, 0.085), "Tendon d'Achille": (37_390, 17_569, 0.065), "Cheville": (37_185, 17_953, 0.06), "Pied": (39_899, 15_054, 0.08),
    ]

    private static let singles: Set<String> = ["Cou", "Dos", "Abdominaux", "Lombaires", "Bassin"]
    /// The one the figure cannot tell apart from its neighbours: the sentence's word gives it.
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

    var point: Int { Self.seats[part].map { side == "RIGHT" ? $0.right : $0.left } ?? 0 }
    var reach: Float { Self.seats[part]?.reach ?? 0 }

    func place(on mesh: SteelHumanMesh) -> SIMD3<Float> { mesh.place(point) }

    /// Seen from behind only.
    func isBehind(on mesh: SteelHumanMesh) -> Bool { place(on: mesh).z < SteelZoneLight.behind }

    /// The place a finger means: the nearest one to what it touched on the body.
    static func nearest(to touched: SIMD3<Float>, among spots: [SteelBodySpot], on mesh: SteelHumanMesh) -> SteelBodySpot? {
        let near = spots.map { (spot: $0, away: simd_distance($0.place(on: mesh), touched)) }.min { $0.away < $1.away }
        return near.flatMap { $0.away < 0.16 ? $0.spot : nil }
    }
}

/// A place on the figure and how much it hurts, on the colours of an effort.
nonisolated struct SteelBodyMark: Equatable, Sendable {
    var spot: SteelBodySpot
    var level: Double

    /// A pain from 0 to 10.
    static func level(ofPain severity: Int?) -> Double { 0.46 + 0.054 * Double(severity ?? 0) }

    func drawn(isDark: Bool) -> SteelHumanMark {
        let tint = SteelColor.rgb(max(0.68, level), isDark: isDark)
        return SteelHumanMark(point: spot.point, reach: spot.reach, tint: [tint.x, tint.y, tint.z])
    }
}

/// The body of the muscles page at rest, some of its places or its muscles in colour, turned by a finger.
struct SteelBodyFigure: View {
    var marks: [SteelBodyMark] = []
    var muscles: [Muscle: Double] = [:]
    var touched: ((SteelBodySpot) -> Void)?
    var offered: [String] = []

    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
    @State private var turntable = SteelTurntable()
    @State private var size = CGSize.zero
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let mesh = SteelHumanMesh.of(shape), isDark = colorScheme == .dark
        SteelHumanSurface(mesh: mesh, look: SteelHumanLook(muscles: muscles, marks: marks.map { $0.drawn(isDark: isDark) }, isDark: isDark), turntable: turntable)
            .contentShape(.rect)
            // Across only: a finger going down is reading the page.
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged(turntable.pull).onEnded(turntable.release))
            .simultaneousGesture(SpatialTapGesture().onEnded { touch in
                guard let mesh, let point = mesh.point(at: touch.location, in: size, turned: turntable.angle),
                      let spot = SteelBodySpot.nearest(to: mesh.place(point), among: SteelBodySpot.all(offered: offered), on: mesh) else { return }
                touched?(spot)
            }, including: touched == nil ? .none : .all)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            // A sore back is not seen from the front.
            .onChange(of: marks.map(\.spot), initial: true) { _, spots in
                guard let mesh, let last = spots.last else { return }
                let isBehind = last.isBehind(on: mesh)
                if spots.count == 1 || spots.allSatisfy({ $0.isBehind(on: mesh) == isBehind }), isBehind != (cos(turntable.angle) < 0) { turntable.face(isBehind ? .pi : 0) }
            }
            .accessibilityElement()
            .accessibilityLabel("Ton corps")
            .accessibilityHint("Fais glisser pour tourner autour")
    }
}
