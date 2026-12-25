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

    /// « Tu as fait travailler ton dos, tes fessiers et tes cuisses. », hardest first.
    static func said(_ works: [(work: Work, sets: Int)]) -> String? {
        var effort: [Zone: Double] = [:]
        for (work, sets) in works {
            for (rank, muscles) in [(1, [work.target].compactMap(\.self)), (0.4, work.others)] as [(Double, [Muscle])] {
                for zone in Set(muscles.map(Zone.init)) { effort[zone, default: 0] += Double(sets) * rank }
            }
        }
        guard let most = effort.values.max(), most > 0 else { return nil }
        let said = Zone.allCases.filter { effort[$0, default: 0] >= most * 0.4 }.sorted { effort[$0, default: 0] > effort[$1, default: 0] }.prefix(3).map(\.said)
        return String(localized: "Tu as fait travailler \(said.formatted(.list(type: .and).locale(AppLanguage.locale))).")
    }

    /// « tes mollets », inside a sentence.
    static func said(_ muscle: Muscle) -> String { Zone(muscle).said }

    private enum Zone: CaseIterable {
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
        "upright-row": .delts, "upright-row-dumbbell": .delts, "wall-march": .quads, "wall-sit": .quads,
    ]
}
