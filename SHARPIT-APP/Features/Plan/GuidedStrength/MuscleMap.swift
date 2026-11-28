import SwiftUI

/// The muscles the catalog names (its `target` words) and the body map that shows them.
nonisolated enum Muscle: String, CaseIterable, Sendable {
    case abs, pectorals, biceps, glutes, delts, triceps, lats, calves, quads, forearms, hamstrings
    case spine, traps, adductors, abductors
    case upperBack = "upper back"
    case serratus = "serratus anterior"
    case levator = "levator scapulae"
}

/// What a movement works besides its target: the second rank of red on the map. Keyed by the
/// motion's base name (`ExerciseHowToLibrary.baseMotion`), so every variant shares it.
enum MuscleSecondary {
    static let byMotion: [String: [Muscle]] = [
        "back-squat": [.glutes, .hamstrings, .spine], "front-squat": [.glutes, .abs, .upperBack],
        "goblet-squat": [.glutes, .abs], "bodyweight-squat": [.glutes, .hamstrings], "sumo-squat": [.adductors, .glutes],
        "jump-squat": [.glutes, .calves], "split-squat": [.glutes, .hamstrings], "barbell-lunge": [.glutes, .hamstrings],
        "dumbbell-lunge": [.glutes, .hamstrings], "bulgarian-split-squat": [.glutes, .hamstrings], "lateral-lunge": [.adductors, .glutes],
        "step-up": [.glutes, .hamstrings], "leg-press": [.glutes, .hamstrings], "leg-extension": [], "leg-curl": [.calves],
        "deadlift": [.glutes, .hamstrings, .traps, .forearms], "romanian-deadlift": [.glutes, .spine],
        "romanian-deadlift-dumbbell": [.glutes, .spine], "good-morning": [.glutes, .spine], "kettlebell-swing": [.hamstrings, .spine, .delts],
        "hip-thrust": [.hamstrings, .quads], "glute-bridge": [.hamstrings, .abs], "hyperextension": [.glutes, .hamstrings],
        "standing-hip-extension": [.hamstrings], "hip-abduction-machine": [.glutes], "side-leg-raise": [.glutes], "clamshell": [.glutes],
        "calf-raise": [], "bench-press": [.triceps, .delts], "bench-press-dumbbell": [.triceps, .delts],
        "incline-bench-press": [.delts, .triceps], "incline-bench-press-dumbbell": [.delts, .triceps],
        "chest-press-machine": [.triceps, .delts], "dumbbell-fly": [.delts], "cable-crossover": [.delts],
        "push-up": [.triceps, .delts, .abs], "dip": [.triceps, .delts], "ring-dip": [.triceps, .delts], "bench-dip": [.pectorals, .delts],
        "dumbbell-pullover": [.lats, .triceps], "overhead-press": [.triceps, .traps, .abs], "overhead-press-dumbbell": [.triceps, .traps],
        "shoulder-press-machine": [.triceps], "lateral-raise": [.traps], "cable-lateral-raise": [.traps], "front-raise": [.pectorals],
        "front-raise-barbell": [.pectorals], "reverse-fly": [.upperBack, .traps], "face-pull": [.upperBack, .traps],
        "upright-row": [.traps, .biceps], "upright-row-dumbbell": [.traps, .biceps], "shrug": [.forearms],
        "pull-up": [.biceps, .upperBack, .forearms], "lat-pulldown": [.biceps, .upperBack], "inverted-row": [.biceps, .delts],
        "ring-row": [.biceps, .delts], "barbell-row": [.biceps, .delts, .spine], "dumbbell-row": [.biceps, .delts],
        "seated-cable-row": [.biceps, .lats], "barbell-curl": [.forearms], "dumbbell-curl": [.forearms], "cable-curl": [.forearms],
        "preacher-curl": [.forearms], "concentration-curl": [.forearms], "skull-crusher": [], "overhead-triceps-extension": [],
        "triceps-kickback": [.delts], "triceps-pushdown": [.forearms], "plank": [.delts, .glutes], "side-plank": [.abs, .glutes],
        "crunch": [], "sit-up": [], "cable-crunch": [], "bicycle-crunch": [], "reverse-crunch": [], "v-up": [.quads],
        "leg-raise": [.quads], "flutter-kicks": [.quads], "hanging-leg-raise": [.forearms, .quads], "dead-bug": [],
        "russian-twist": [], "side-bend": [], "mountain-climber": [.delts, .quads], "burpee": [.quads, .pectorals, .delts],
        "jumping-jack": [.calves, .delts], "cobra": [.abs], "cat-cow": [.abs], "child-pose": [.lats], "hamstring-stretch": [.spine],
        "quad-stretch": [], "calf-stretch": [], "ninety-ninety": [.adductors], "standing-side-stretch": [.abs],
        "wrist-curl": [], "wrist-curl-dumbbell": [], "ball-seated-curl": [.forearms], "ball-dumbbell-press": [.triceps, .delts, .glutes],
        "ball-dumbbell-fly": [.delts, .glutes], "ball-pullover": [.lats, .triceps], "ball-crunch": [], "ball-back-extension": [.glutes, .hamstrings],
        "ball-pull-in": [.delts, .quads], "ball-leg-curl": [.glutes, .calves], "push-up-on-ball": [.triceps, .delts, .abs],
        "medicine-ball-slam": [.lats, .delts, .glutes], "medicine-ball-chest-pass": [.triceps, .delts], "ab-wheel-rollout": [.lats, .delts],
        "power-clean": [.glutes, .hamstrings, .quads, .traps], "push-jerk": [.triceps, .quads], "push-jerk-dumbbell": [.triceps, .quads],
        "thruster": [.quads, .glutes, .triceps], "thruster-dumbbell": [.quads, .glutes, .triceps], "snatch": [.glutes, .hamstrings, .traps, .delts],
        "handstand": [.triceps, .traps, .abs], "handstand-push-up": [.triceps, .traps], "planche": [.pectorals, .abs, .biceps],
        "front-lever": [.abs, .upperBack], "muscle-up": [.triceps, .pectorals, .biceps], "human-flag": [.delts, .abs, .lats],
        "rope-climb": [.biceps, .forearms], "run": [.quads, .hamstrings, .calves], "skater": [.glutes, .adductors], "jump-rope": [.calves],
        "stationary-bike": [.quads, .hamstrings, .calves], "battling-ropes": [.delts, .abs], "ski-erg": [.triceps, .abs],
        "sledgehammer": [.abs, .lats], "bear-crawl": [.delts, .quads, .abs], "farmers-walk": [.traps, .abs],
        "external-rotation": [.upperBack], "woodchop": [.delts, .glutes], "pallof-press": [.delts, .glutes], "windmill": [.delts, .glutes],
        "neck-stretch": [], "chest-stretch": [.delts], "triceps-stretch": [.lats], "cross-body-stretch": [.upperBack], "lying-twist": [.glutes],
        "knees-to-chest": [.glutes], "butterfly-stretch": [], "wall-sit": [.glutes], "pistol-squat": [.glutes, .hamstrings],
        "shadow-boxing": [.abs, .triceps], "reverse-plank": [.hamstrings, .triceps],
    ]
}

/// A front and a back view of the body, the target muscle in red, the ones it recruits in a paler
/// red, the rest the sheet's grey (the athlete's request, 2026-11-28). Drawn from our own outlines.
struct MuscleMap: View {
    let primary: Set<Muscle>
    let secondary: Set<Muscle>

    var body: some View {
        HStack(spacing: SharpitSpacing.lg) {
            view(front: true)
            view(front: false)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Schéma des muscles travaillés"))
    }

    private func view(front: Bool) -> some View {
        VStack(spacing: SharpitSpacing.xs) {
            MuscleFigure(front: front) { muscle, _ in
                primary.contains(muscle) ? Self.red : secondary.contains(muscle) ? Self.red.opacity(0.4) : nil
            }
            .frame(height: 230)
            Text(front ? String(localized: "Face") : String(localized: "Dos"))
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
        }
        .frame(maxWidth: .infinity)
    }

    static let red = Color(red: 0.86, green: 0.2, blue: 0.2)
}

/// One face of the body, muscle by muscle, on a 1:2 frame — the figure the exercise sheet and the
/// sensitive zones share (the athlete's call, 2026-11-28). `fill` colours a muscle on one side
/// (`viewerLeft`: the half on the viewer's left); nil leaves it the resting grey.
struct MuscleFigure: View {
    let front: Bool
    var fill: (Muscle, _ viewerLeft: Bool) -> Color? = { _, _ in nil }

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 100, size.height / 200)
            let origin = CGPoint(x: (size.width - 100 * scale) / 2, y: (size.height - 200 * scale) / 2)
            func place(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + p.x * scale, y: origin.y + p.y * scale) }
            for part in MuscleOutlines.skin(front: front) {
                context.fill(part.path(place), with: .color(SharpitColor.tile))
            }
            for (muscle, shape, viewerLeft) in MuscleOutlines.sidedMuscles(front: front) {
                context.fill(shape.path(place), with: .color(fill(muscle, viewerLeft) ?? SharpitColor.outline))
            }
        }
        .aspectRatio(0.5, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The outlines, on a 100 × 200 grid, written for the figure's left half (x < 50) and mirrored.
enum MuscleOutlines {
    struct Shape {
        let points: [CGPoint]
        let ellipse: Bool

        /// A closed curve through the points (Catmull-Rom), or the ellipse two points bound.
        func path(_ place: (CGPoint) -> CGPoint) -> Path {
            let p = points.map(place)
            if ellipse { return Path(ellipseIn: CGRect(x: p[0].x, y: p[0].y, width: p[1].x - p[0].x, height: p[1].y - p[0].y)) }
            var path = Path()
            guard p.count > 2 else { return path }
            path.move(to: p[0])
            for i in 0..<p.count {
                let p0 = p[(i - 1 + p.count) % p.count], p1 = p[i], p2 = p[(i + 1) % p.count], p3 = p[(i + 2) % p.count]
                let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
                let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
                path.addCurve(to: p2, control1: c1, control2: c2)
            }
            path.closeSubpath()
            return path
        }

        var mirrored: Shape {
            ellipse ? Shape(points: [CGPoint(x: 100 - points[1].x, y: points[0].y), CGPoint(x: 100 - points[0].x, y: points[1].y)], ellipse: true)
                : Shape(points: points.map { CGPoint(x: 100 - $0.x, y: $0.y) }, ellipse: false)
        }
    }

    private static func poly(_ xy: [(CGFloat, CGFloat)]) -> Shape { Shape(points: xy.map { CGPoint(x: $0.0, y: $0.1) }, ellipse: false) }
    private static func oval(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> Shape {
        Shape(points: [CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y1)], ellipse: true)
    }
    private static func both(_ shape: Shape) -> [Shape] { [shape, shape.mirrored] }

    /// What is not a muscle drawn: head, neck, hands, knees, shins, feet.
    static func skin(front: Bool) -> [Shape] {
        [oval(41, 3, 59, 24), poly([(45, 22), (55, 22), (56, 31), (44, 31)])]
            + both(oval(13, 98, 21, 112)) + both(oval(37, 141, 46, 152))
            + both(poly([(37, 150), (46, 150), (45, 186), (39, 186)])) + both(oval(35, 184, 46, 194))
            + both(poly([(36, 84), (49, 86), (49, 96), (38, 98)]))
            // The pelvis between the legs, under the muscles drawn over it.
            + [poly([(44, 86), (56, 86), (55, 104), (50, 110), (45, 104)])]
    }

    static func muscles(front: Bool) -> [(Muscle, Shape)] {
        let left: [(Muscle, Shape)] = front ? [
            (.traps, poly([(46, 27), (40, 31), (34, 34), (42, 35), (47, 32)])),
            (.levator, poly([(46, 24), (44, 28), (46, 30), (48, 27)])),
            (.delts, poly([(34, 34), (28, 37), (24, 45), (25, 54), (29, 51), (32, 44), (37, 38)])),
            (.pectorals, poly([(49, 37), (39, 36), (33, 41), (32, 48), (37, 54), (44, 56), (49, 53)])),
            (.biceps, poly([(25, 55), (22, 63), (21, 73), (24, 77), (28, 71), (29, 61)])),
            (.forearms, poly([(21, 78), (17, 87), (15, 97), (19, 99), (23, 91), (26, 80)])),
            (.serratus, poly([(33, 53), (32, 59), (35, 63), (37, 57)])),
            (.abs, poly([(51, 56), (43, 57), (42, 67), (42, 78), (44, 87), (51, 90)])),
            (.abs, poly([(41, 58), (36, 61), (35, 72), (37, 83), (42, 86), (41, 72)])),
            (.abductors, poly([(36, 86), (33, 94), (34, 104), (37, 98)])),
            (.adductors, poly([(48, 97), (44, 101), (44, 118), (47, 124), (49, 110)])),
            (.quads, poly([(37, 95), (34, 108), (35, 127), (38, 140), (44, 141), (46, 128), (44, 103)])),
            (.calves, poly([(37, 152), (35, 163), (37, 178), (40, 180), (42, 166), (41, 153)])),
        ] : [
            (.traps, poly([(51, 24), (44, 27), (34, 33), (42, 37), (46, 46), (51, 53)])),
            (.levator, poly([(47, 24), (44, 27), (46, 29), (48, 27)])),
            (.delts, poly([(34, 33), (27, 37), (24, 45), (26, 53), (30, 47), (35, 40)])),
            (.upperBack, poly([(48, 39), (42, 39), (36, 43), (37, 50), (44, 51), (48, 47)])),
            (.triceps, poly([(25, 54), (22, 63), (22, 73), (25, 77), (29, 69), (29, 58)])),
            (.forearms, poly([(21, 78), (17, 87), (15, 97), (19, 99), (23, 91), (26, 80)])),
            (.lats, poly([(38, 52), (33, 59), (35, 70), (42, 80), (47, 74), (46, 60)])),
            (.spine, poly([(51, 60), (46, 63), (45, 78), (46, 86), (51, 88)])),
            (.abductors, poly([(36, 86), (33, 93), (36, 98), (40, 91)])),
            (.glutes, poly([(49, 89), (42, 89), (36, 96), (37, 107), (43, 111), (49, 107)])),
            (.hamstrings, poly([(37, 112), (35, 125), (38, 140), (43, 142), (46, 129), (45, 114)])),
            (.adductors, poly([(48, 112), (46, 115), (46, 131), (48, 133)])),
            (.calves, poly([(37, 151), (35, 162), (37, 176), (41, 178), (44, 164), (42, 151)])),
        ]
        return left.flatMap { [($0.0, $0.1), ($0.0, $0.1.mirrored)] }
    }

    /// The same, each shape with its side: the written half is the viewer's left.
    static func sidedMuscles(front: Bool) -> [(Muscle, Shape, Bool)] {
        muscles(front: front).enumerated().map { ($0.element.0, $0.element.1, $0.offset % 2 == 0) }
    }
}
