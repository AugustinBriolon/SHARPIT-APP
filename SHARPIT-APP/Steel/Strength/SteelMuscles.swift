import Foundation

/// What a movement works, read on the parts the turned figure has: its trunk, its hips, its limbs.
enum SteelMuscles {
    enum Part: String, CaseIterable, Sendable { case torso, hips, thigh, shin, upperArm, forearm }

    /// The two ranks the catalog knows: what the movement is for, and what it also calls on.
    struct Work: Equatable {
        var target: Muscle?
        var others: [Muscle] = []

        var isKnown: Bool { target != nil }
    }

    nonisolated static func parts(of muscle: Muscle) -> [Part] {
        switch muscle {
        case .quads, .hamstrings, .adductors: [.thigh]
        case .glutes, .abductors: [.hips, .thigh]
        case .calves: [.shin]
        case .abs, .pectorals, .lats, .upperBack, .spine, .serratus, .traps, .levator: [.torso]
        case .biceps, .triceps, .delts: [.upperArm]
        case .forearms: [.forearm]
        }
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

    /// How much heat each part takes, from what a whole session asked of it.
    static func heat(of works: [(work: Work, sets: Int)]) -> [Part: Double] {
        var effort: [Part: Double] = [:]
        for (work, sets) in works {
            for part in Set(work.target.map(parts) ?? []) { effort[part, default: 0] += Double(sets) }
            for part in Set(work.others.flatMap(parts)).subtracting(work.target.map(parts) ?? []) { effort[part, default: 0] += Double(sets) * 0.4 }
        }
        guard let most = effort.values.max(), most > 0 else { return [:] }
        return effort.mapValues { 0.42 + 0.46 * $0 / most }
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
    /// under a muscle that only helps: it reads a squat as the glutes' exercise.
    private static let own: [String: Muscle] = [
        "band-pull-apart": .upperBack, "bird-dog": .abs, "burpee": .quads, "clamshell": .glutes, "external-rotation": .delts,
        "hip-flexor-stretch": .quads, "hollow-body": .abs, "jump-rope": .calves, "jumping-jack": .calves, "kettlebell-swing": .glutes,
        "lateral-lunge": .adductors, "lateral-lunge-dumbbell": .adductors, "mountain-climber": .abs, "overhead-lunge-dumbbell": .quads,
        "pallof-press": .abs, "push-jerk": .delts, "push-jerk-dumbbell": .delts, "quadruped-hip-extension": .glutes, "run": .quads,
        "seated-hamstring-stretch": .hamstrings, "shoulder-dislocate": .delts, "skater": .quads, "stationary-bike": .quads,
        "back-squat": .quads, "goblet-squat": .quads, "jump-squat": .quads, "pistol-squat": .quads, "wall-sit": .quads, "leg-press": .quads,
        "barbell-lunge": .quads, "dumbbell-lunge": .quads, "romanian-deadlift": .hamstrings, "romanian-deadlift-dumbbell": .hamstrings,
        "ball-leg-curl": .hamstrings, "glute-bridge": .glutes, "hyperextension": .spine, "ball-back-extension": .spine, "cat-cow": .spine,
        "child-pose": .spine, "knees-to-chest": .spine, "face-pull": .delts, "ring-dip": .pectorals,
        "step-up": .quads, "sumo-squat": .quads, "thoracic-rotation": .upperBack, "thruster-dumbbell": .quads, "wall-march": .quads,
    ]
}
