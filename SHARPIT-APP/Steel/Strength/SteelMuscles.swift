import Foundation

/// What a movement works.
enum SteelMuscles {
    /// The two ranks the catalog knows: what the movement is for, and what it also calls on.
    struct Work: Equatable {
        var target: Muscle?
        var others: [Muscle] = []

        var isKnown: Bool { target != nil }
    }

    static func work(ofMotion key: String) -> Work {
        let base = ExerciseHowToLibrary.baseMotion(key)
        let target = own[key] ?? own[base] ?? [key, base].lazy.compactMap(catalogTarget).first
        return Work(target: target, others: (MuscleSecondary.byMotion[base] ?? []).filter { $0 != target })
    }

    static func work(name: String, catalogId: String? = nil) -> Work {
        if let work = ExerciseMotionLibrary.key(catalogId: catalogId, name: name).map(work(ofMotion:)), work.isKnown { return work }
        return Work(target: ExerciseMediaCatalog.details(catalogId: catalogId, name: name)?.target)
    }

    /// How much each muscle was asked for, 1 for the one asked the most.
    static func shares(of works: [(work: Work, sets: Int)]) -> [Muscle: Double] {
        var effort: [Muscle: Double] = [:]
        for (work, sets) in works {
            if let target = work.target { effort[target, default: 0] += Double(sets) }
            for other in work.others { effort[other, default: 0] += Double(sets) * 0.4 }
        }
        guard let most = effort.values.max(), most > 0 else { return [:] }
        return effort.mapValues { $0 / most }
    }

    /// The same for a sport, by what a point of its load costs each muscle: the server's own table
    /// (`ENDURANCE_SETS_PER_TSS`), so a session promises what the freshness will say.
    static func shares(of sport: V1ActivityType) -> [Muscle: Double] { shares(of: [(sport: sport, load: 1)]) }

    /// Several sports done one after the other, each for its own load.
    static func shares(of legs: [(sport: V1ActivityType, load: Double)]) -> [Muscle: Double] {
        let cost = legs.reduce(into: [Muscle: Double]()) { sum, leg in sum.merge(cost(of: leg.sport).mapValues { $0 * leg.load }, uniquingKeysWith: +) }
        guard let most = cost.values.max(), most > 0 else { return [:] }
        return cost.mapValues { $0 / most }
    }

    private static func cost(of sport: V1ActivityType) -> [Muscle: Double] {
        switch sport {
        case .run: run
        case .bike: bike
        case .swim: swim
        case .hike: [.quads: 1 / 50, .calves: 1 / 60, .glutes: 1 / 60]
        case .triathlon: run.merging(bike, uniquingKeysWith: +).merging(swim, uniquingKeysWith: +)
        case .strength, .other: [:]
        }
    }

    private static let run: [Muscle: Double] = [.quads: 1 / 14, .calves: 1 / 12, .hamstrings: 1 / 20, .glutes: 1 / 24]
    private static let bike: [Muscle: Double] = [.quads: 1 / 35, .glutes: 1 / 50, .hamstrings: 1 / 80, .calves: 1 / 100]
    private static let swim: [Muscle: Double] = [.lats: 1 / 40, .delts: 1 / 40, .triceps: 1 / 60, .upperBack: 1 / 60]

    /// « tes mollets », inside a sentence.
    static func said(_ muscle: Muscle) -> String { Zone(muscle).said }

    private enum Zone {
        case back, chest, shoulders, arms, belly, glutes, thighs, calves

        init(_ muscle: Muscle) {
            self = switch muscle {
            case .lats, .upperBack, .spine, .traps, .levator: .back
            case .pectorals, .serratus: .chest
            case .delts: .shoulders
            case .biceps, .triceps, .forearms: .arms
            case .abs: .belly
            case .glutes, .abductors: .glutes
            case .quads, .hamstrings, .adductors: .thighs
            case .calves: .calves
            }
        }

        var said: String {
            switch self {
            case .back: String(localized: "ton dos")
            case .chest: String(localized: "ta poitrine")
            case .shoulders: String(localized: "tes épaules")
            case .arms: String(localized: "tes bras")
            case .belly: String(localized: "ton ventre")
            case .glutes: String(localized: "tes fessiers")
            case .thighs: String(localized: "tes cuisses")
            case .calves: String(localized: "tes mollets")
            }
        }
    }

    private static func catalogTarget(_ key: String) -> Muscle? {
        let id = ExerciseMotionLibrary.index.exercises?[key] ?? catalogIds[key]
        return id.flatMap { ExerciseMediaCatalog.details(catalogId: $0)?.target }
    }

    private static let catalogIds: [String: String] = Dictionary(
        ExerciseMotionLibrary.index.catalog.sorted { $0.key < $1.key }.map { ($0.value, $0.key) }, uniquingKeysWith: { first, _ in first }
    )

    /// The app's own movements, which no exercise of the catalog stands for, and those the catalog files
    /// under a muscle that only helps: it reads a squat as the glutes' exercise, a triceps pushdown as the back's.
    private static let own: [String: Muscle] = [
        "back-squat": .quads, "ball-back-extension": .spine, "ball-dumbbell-press": .pectorals, "ball-leg-curl": .hamstrings,
        "band-pull-apart": .upperBack, "barbell-lunge": .quads, "bear-crawl": .abs, "bird-dog": .abs, "bodyweight-squat": .quads, "burpee": .quads,
        "cable-crossover": .pectorals, "cat-cow": .spine, "chest-stretch-wall": .pectorals, "child-pose": .spine, "clamshell": .glutes,
        "dumbbell-lunge": .quads, "dumbbell-pullover": .pectorals, "external-rotation": .delts, "face-pull": .delts, "farmers-walk": .forearms,
        "flutter-kicks": .abs, "front-lever": .lats, "glute-bridge": .glutes, "goblet-squat": .quads, "handstand": .delts,
        "handstand-push-up": .delts, "hip-flexor-stretch": .quads, "hip-internal-rotation": .abductors, "hollow-body": .abs, "hyperextension": .spine,
        "jump-rope": .calves, "jump-squat": .quads, "jumping-jack": .calves, "kettlebell-swing": .glutes, "knees-to-chest": .spine,
        "landmine-180": .abs, "lateral-lunge": .quads, "lateral-lunge-dumbbell": .quads, "leg-press": .quads, "lying-twist": .spine,
        "mountain-climber": .abs, "overhead-lunge-dumbbell": .quads, "pallof-press": .abs, "pistol-squat": .quads, "planche": .delts,
        "power-clean": .glutes, "power-clean-dumbbell": .glutes, "push-jerk": .delts, "push-jerk-dumbbell": .delts,
        "quadruped-hip-extension": .glutes, "reverse-fly": .delts, "ring-dip": .pectorals, "romanian-deadlift": .hamstrings,
        "romanian-deadlift-dumbbell": .hamstrings, "rope-climb": .lats, "run": .quads, "seated-hamstring-stretch": .hamstrings,
        "shoulder-dislocate": .delts, "skater": .quads, "ski-erg": .lats, "snatch": .glutes, "snatch-dumbbell": .glutes, "stationary-bike": .quads,
        "step-up": .quads, "sumo-squat": .quads, "thoracic-rotation": .upperBack, "thruster-dumbbell": .quads, "triceps-pushdown": .triceps,
        "ankle-hops": .calves, "copenhagen-plank": .adductors, "hip-circles": .glutes, "knee-push-up": .pectorals, "leg-swings": .hamstrings,
        "nordic-hamstring": .hamstrings, "pike-push-up": .delts, "seated-calf-raise-dumbbell": .calves, "shoulder-circles": .delts,
        "single-leg-calf-raise": .calves, "single-leg-calf-raise-dumbbell": .calves, "sliding-leg-curl": .hamstrings,
        "upright-row": .delts, "upright-row-dumbbell": .delts, "wall-march": .quads, "wall-sit": .quads,
    ]
}
