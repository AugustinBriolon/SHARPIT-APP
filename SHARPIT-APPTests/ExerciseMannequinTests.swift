import Foundation
import simd
import UIKit
import Testing
@testable import Sharpit

@Test func everyBundledMotionIsWellFormed() {
    let file = ExerciseMotionLibrary.file
    #expect(file.motions.count >= 20)
    // « lift » raises the shoulders (a shrug), « twist » turns them; everything else is a segment's direction.
    let known = Set(Mannequin.segments.flatMap { [$0, $0 + "R"] }).union(["lift", "twist"])
    for (name, motion) in file.motions {
        let times = motion.keys.map(\.t)
        #expect(times.first == 0, "\(name) starts at 0")
        #expect(times.last == 1, "\(name) ends at 1")
        #expect(times == times.sorted(), "\(name) keys rise")
        #expect(motion.duration > 0.5, "\(name) lasts")
        for key in motion.keys {
            #expect(key.p.count == 3, "\(name) pelvis is a point")
            for (segment, direction) in key.d {
                #expect(known.contains(segment), "\(name) names \(segment)")
                #expect(direction.count == 3, "\(name) \(segment) is a vector")
            }
        }
    }
    for (id, key) in ExerciseMotionLibrary.index.catalog {
        #expect(file.motions[key] != nil, "catalog \(id) points to a motion")
    }
}

@Test func limbsKeepTheirLengthThroughARepetition() throws {
    let motion = try #require(ExerciseMotionLibrary.file.motions["back-squat"])
    for step in 0...20 {
        // The hand is a point at the wrist unless a motion bends it (`aBentWristCarriesWhatTheHandHolds`).
        for bone in Mannequin.bones(motion, at: Double(step) / 20) where bone.segment != "hand" {
            let expected = try #require(Mannequin.length[bone.segment])
            #expect(abs(simd_length(bone.to - bone.from) - expected) < 0.001, "\(bone.name) keeps \(expected) m")
        }
    }
}

@Test func nothingGoesUnderTheFloorAndPlantedFeetStayPut() throws {
    for (name, motion) in ExerciseMotionLibrary.file.motions {
        for step in 0...24 {
            for bone in Mannequin.bones(motion, at: Double(step) / 24) {
                #expect(min(bone.from.y, bone.to.y) > -0.05, "\(name): \(bone.name) under the floor")
            }
        }
    }
    let squat = try #require(ExerciseMotionLibrary.file.motions["back-squat"])
    let start = try #require(Mannequin.bones(squat, at: 0).first { $0.name == "shinL" }?.to)
    for step in 0...24 {
        let ankle = try #require(Mannequin.bones(squat, at: Double(step) / 24).first { $0.name == "shinL" }?.to)
        #expect(simd_distance(ankle, start) < 0.03, "the squat's ankle stays planted")
    }
}

@Test func theRightSideMirrorsTheLeftUnlessWrittenOnItsOwn() throws {
    let squat = try #require(ExerciseMotionLibrary.file.motions["bodyweight-squat"])
    let bones = Mannequin.bones(squat, at: 0.5)
    let left = try #require(bones.first { $0.name == "upperArmL" })
    let right = try #require(bones.first { $0.name == "upperArmR" })
    #expect(abs((left.to - left.from).z + (right.to - right.from).z) < 0.001)
    #expect(abs((left.to - left.from).x - (right.to - right.from).x) < 0.001)

    let lunge = try #require(ExerciseMotionLibrary.file.motions["split-squat"])
    let legs = Mannequin.bones(lunge, at: 0.5)
    let front = try #require(legs.first { $0.name == "thighL" })
    let back = try #require(legs.first { $0.name == "thighR" })
    #expect(front.to.x > back.to.x + 0.2, "a lunge's legs differ")
}

@Test func anExerciseFindsItsMotionByCatalogIdOrFrenchName() {
    #expect(ExerciseMotionLibrary.motion(catalogId: "0025") != nil)
    #expect(ExerciseMotionLibrary.motion(name: "Développé couché") != nil)
    #expect(ExerciseMotionLibrary.motion(name: "Tractions lestées") != nil)
    #expect(ExerciseMotionLibrary.motion(name: "Squat bulgare") != nil)
    #expect(ExerciseMotionLibrary.motion(catalogId: "9999") == nil)
    // Names the catalog's aliases do not spell are found by the motions' own.
    #expect(ExerciseMotionLibrary.motion(name: "Développé militaire") != nil)
    #expect(ExerciseMotionLibrary.motion(name: "Soulevé de terre roumain") != nil)
    // The app read in English: the names an athlete types there keep their mannequin.
    for name in ["Bench press", "Overhead press", "Cable fly", "Hip flexor stretch"] {
        #expect(ExerciseMotionLibrary.motion(name: name) != nil, "\(name) has a motion")
    }
    for (alias, key) in ExerciseMotionLibrary.index.aliases ?? [:] {
        #expect(ExerciseMotionLibrary.file.motions[key] != nil, "alias \(alias) points to a motion")
        #expect(ExerciseMediaCatalog.normalize(alias) == alias, "alias \(alias) is written folded")
    }
}

@Test func everyMotionHasItsBundledPicture() {
    // Rendered ahead by scripts/exercise-thumbs.sh: a motion added without it would fall back to
    // the catalog's drawing in lists.
    for key in ExerciseMotionLibrary.file.motions.keys {
        for dark in [false, true] {
            let name = ExerciseMotionLibrary.thumbName(key, dark: dark)
            let url = Bundle.allBundles.lazy.compactMap { $0.url(forResource: name, withExtension: "heic") }.first
            #expect(url != nil, "no \(dark ? "dark " : "")picture for \(key)")
        }
    }
}

@Test func mostOfTheCatalogIsDrawnByTheMannequin() {
    // scripts/exercise_coverage.py files each catalog exercise under a motion; machines, cables and
    // free weights alike. What it leaves out (cardio machines, balls, gymnastics holds) keeps the glyph.
    #expect(ExerciseMotionLibrary.index.catalog.count == ExerciseMediaCatalog.browse.count || ExerciseMotionLibrary.index.catalog.count >= 1300)
    #expect(ExerciseMotionLibrary.key(catalogId: "0198") == "lat-pulldown")
    #expect(ExerciseMotionLibrary.key(catalogId: "0739") == "leg-press")
    #expect(ExerciseMotionLibrary.key(catalogId: "0047") == "incline-bench-press")
}

@Test func aShrugRaisesTheShouldersAlongTheTrunk() throws {
    let shrug = try #require(ExerciseMotionLibrary.file.motions["shrug"])
    let low = try #require(Mannequin.bones(shrug, at: 0).first { $0.name == "upperArmL" }?.from)
    let high = try #require(Mannequin.bones(shrug, at: 0.5).first { $0.name == "upperArmL" }?.from)
    #expect(high.y - low.y > 0.06)
}

@Test func machinePropsDecodeWithTheirTiltAndCable() throws {
    let json = #"[{"kind":"bench","at":[0,0.5,0],"size":[0.7,0.07,0.3],"angle":-35},{"kind":"cable","at":[0.1,2.3,0],"grip":"bar"},{"kind":"footplate","at":[0,0,0]},{"kind":"block"}]"#
    let props = try JSONDecoder().decode([ExerciseProp].self, from: Data(json.utf8))
    #expect(props.map(\.kind) == [.bench, .cable, .footplate, .block])
    let raised = props[0].tilt.act(SIMD3<Float>(1, 0, 0))
    #expect(raised.y < -0.5, "a negative angle lowers the bench's front end")
}

@Test func everyMotionSaysHowItIsDoneInBothLanguages() {
    for motion in ExerciseMotionLibrary.file.motions.keys {
        let key = ExerciseHowToLibrary.guideKey(motion)
        #expect(key != nil, "\(motion) has a guide")
        guard let key else { continue }
        for language in ["fr", "en"] {
            let howTo = ExerciseHowToLibrary.file[key]?[language]
            #expect(howTo != nil, "\(key) has its \(language) guide")
            guard let howTo else { continue }
            #expect((3...4).contains(howTo.steps.count), "\(key) \(language): 3 or 4 steps")
            #expect(howTo.mistakes.count == 2, "\(key) \(language): two mistakes")
            #expect(!howTo.setup.isEmpty && !howTo.breathing.isEmpty, "\(key) \(language): setup and breathing")
        }
    }
}

@Test func anExerciseReadsItsGuideInTheAppsLanguage() throws {
    let french = try #require(ExerciseHowToLibrary.howTo(catalogId: "0025", language: .french))
    let english = try #require(ExerciseHowToLibrary.howTo(catalogId: "0025", language: .english))
    #expect(french != english)
    #expect(ExerciseHowToLibrary.howTo(name: "Développé couché", language: .french) == french)
    #expect(ExerciseHowToLibrary.howTo(name: "Exercice inventé sans mouvement") == nil)
}

@Test func aVariantReadsItsMovementsGuide() {
    #expect(ExerciseHowToLibrary.baseMotion("dumbbell-curl-alternating-band") == "dumbbell-curl")
    #expect(ExerciseHowToLibrary.baseMotion("bench-press") == "bench-press")
}

@Test func aDumbbellTurnsWithTheForearmThatHoldsIt() {
    let lateral = SIMD3<Float>(0, 0, 1)
    // Arm hanging, hammer grip: the handle points forward; curled up, still across the forearm.
    let hanging = Mannequin.handleAxis(forearm: [0, -1, 0], lateral: lateral, neutral: true)
    #expect(abs(hanging.x) > 0.99)
    let curled = Mannequin.handleAxis(forearm: [0.6, 0.8, 0], lateral: lateral, neutral: true)
    #expect(abs(simd_dot(curled, simd_normalize(SIMD3<Float>(0.6, 0.8, 0)))) < 0.01)
    #expect(abs(curled.y) > 0.5, "the handle tilts as the forearm rises")
}

@Test func aSegmentSweepsAnArcBetweenTwoKeys() {
    let mid = Mannequin.arc([0, -1, 0], [1, 0, 0], 0.5)
    #expect(abs(simd_length(mid) - 1) < 0.001, "an arc keeps the segment's length")
}

@Test func everyCatalogExerciseHasAMotion() {
    // The athlete's call (2026-11-28): no exercise left on the glyph. The last ones are drawn by the
    // muscle the catalog says they work (scripts/exercise_coverage.py, FALLBACK).
    #expect(ExerciseMotionLibrary.index.catalog.count >= 1324)
    #expect(ExerciseMotionLibrary.key(catalogId: "0126") == "wrist-curl")
    #expect(ExerciseMotionLibrary.key(catalogId: "0648") == "power-clean")
    #expect(ExerciseMotionLibrary.key(catalogId: "0271") == "ball-crunch")
}

@Test func aBentWristCarriesWhatTheHandHolds() throws {
    let curl = try #require(ExerciseMotionLibrary.file.motions["wrist-curl"])
    let low = try #require(Mannequin.bones(curl, at: 0).first { $0.name == "handL" })
    let high = try #require(Mannequin.bones(curl, at: 0.5).first { $0.name == "handL" })
    #expect(simd_length(low.to - low.from) > 0.08, "the hand is a segment when the wrist is written")
    #expect(high.to.y - low.to.y > 0.1, "the hand curls up")
}

@Test func aListsPictureNeedsOnlyTheSmallCatalogFile() throws {
    // The performance pass (2026-11-28): which motion draws an exercise is a small file read at
    // once; the poses (over 800 KB) are decoded apart, off the main thread. Budgets, not habits.
    let bundle = try #require(Bundle.allBundles.first { $0.url(forResource: "exercise-catalog", withExtension: "json") != nil })
    let catalog = try Data(contentsOf: try #require(bundle.url(forResource: "exercise-catalog", withExtension: "json")))
    #expect(catalog.count < 100_000, "the catalog file stays small")
    let poses = try Data(contentsOf: try #require(bundle.url(forResource: "exercise-motions", withExtension: "json")))
    #expect((try JSONSerialization.jsonObject(with: poses) as? [String: Any])?.keys.sorted() == ["motions"], "the poses file carries no catalog")
    let thumbs = (bundle.urls(forResourcesWithExtension: "heic", subdirectory: nil) ?? []).filter { $0.lastPathComponent.hasPrefix("exercise-thumb-") }
    let weight = try thumbs.reduce(0) { $0 + (try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) }
    #expect(weight < 1_500_000, "the bundled pictures, light and dark, stay under 1.5 MB (\(weight) bytes)")
    #expect((bundle.urls(forResourcesWithExtension: "png", subdirectory: nil) ?? []).allSatisfy { !$0.lastPathComponent.hasPrefix("exercise-thumb-") })
}

@Test func anExercisePictureIsDecodedOnceOffTheMainThread() async {
    let first = await ExerciseThumbCache.shared.image("bench-press")
    #expect(first != nil)
    #expect(ExerciseThumbCache.shared.ready("bench-press") === first, "kept ready to draw")
}

/// The coach's own names, read from the athlete's sessions (2026-11-29): a bracket that named the
/// tempo or the English name pulled the match to another exercise, « tirage face » was unknown, and
/// what is done at a wall had no wall.
@Test func theCoachsNamesFindTheirMovement() {
    let expected: [String: String] = [
        "Gobelet Squat (Tempo lent 3-0-3)": "goblet-squat",
        "Oiseau avec élastique (Band Pull-Apart)": "band-pull-apart",
        "Oiseau avec élastique": "band-pull-apart",
        "Tirage face à la poulie (Face Pull)": "face-pull",
        "Tirage face avec élastique (Face Pull)": "face-pull-band",
        "Tirage face avec rotation externe": "face-pull",
        "Chaise contre un mur": "wall-sit",
        "Marche contre un mur": "wall-march",
        "Étirement pectoraux au mur (ou cadre de porte)": "chest-stretch-wall",
        "Étirement du mollet debout avec appui mur": "calf-stretch",
    ]
    for (name, key) in expected {
        #expect(ExerciseMotionLibrary.key(name: name) == key, "\(name)")
    }
    for key in ["chest-stretch-wall", "wall-push-up", "wall-march", "calf-stretch", "wall-sit"] {
        #expect(ExerciseMotionLibrary.file.motions[key]?.props.contains { $0.kind == .block } == true, "\(key) draws its wall")
    }
}

@Test func aNameIsReadOutsideItsBracketsFirst() {
    #expect(ExerciseMediaCatalog.nameCandidates("Oiseau avec élastique (Band Pull-Apart)")
        == ["Oiseau avec élastique", "Band Pull-Apart", "Oiseau avec élastique (Band Pull-Apart)"])
    #expect(ExerciseMediaCatalog.nameCandidates("Face pull") == ["Face pull"])
}

// The athlete's audit (2026-11-30): names from their own sessions drew another exercise or other
// equipment — the ring row a barbell row, the psoas stretch a reverse crunch.
@Test func theAthletesOwnNamesDrawTheirMovementWithTheirEquipment() {
    let expected: [String: String] = [
        "Tirage horizontal aux anneaux (Rowing)": "ring-row",
        "Tractions horizontales aux anneaux": "ring-row",
        "Dips en suspension (anneaux ou barres)": "ring-dip",
        "Squat": "bodyweight-squat",
        "Squat au poids du corps (focus alignement genou)": "bodyweight-squat",
        "Squat gobelet avec haltère": "goblet-squat-dumbbell",
        "Good morning avec élastique": "good-morning-bodyweight",
        "Fente bulgare haltères": "bulgarian-split-squat-dumbbell",
        "Fente latérale avec haltère": "lateral-lunge-dumbbell",
        "Fente marchée avec haltère au-dessus de la tête": "overhead-lunge-dumbbell",
        "Étirement des fléchisseurs de la hanche (Psoas)": "hip-flexor-stretch",
        "Étirement des quadriceps debout": "quad-stretch",
        "Rotation interne de hanche avec élastique (assis)": "hip-internal-rotation-band",
        "Circumduction des épaules avec élastique léger": "shoulder-dislocate-band",
        "Rotation thoracique à genoux": "thoracic-rotation",
        "Pont fessier à une jambe": "single-leg-glute-bridge",
        "Bras et jambe opposés en équilibre (Bird-dog)": "bird-dog",
        "Planche latérale": "side-plank",
        "Exercice de mollet debout": "calf-raise-bodyweight",
        "L-sit": "l-sit",
        "Équerre au sol": "l-sit",
        "Hollow body": "hollow-body",
        "Pont fessier avec élastique": "glute-bridge-band",
        "Squat avec élastique": "bodyweight-squat-band",
        "Abduction de hanche assis avec élastique": "seated-hip-abduction-band",
    ]
    for (name, motion) in expected {
        #expect(ExerciseMotionLibrary.key(name: name) == motion, "\(name)")
    }
}

@Test func aNameThatStatesItsEquipmentOpensAnExerciseDoneWithIt() throws {
    #expect(ExerciseGear.stated(in: "tirage horizontal aux anneaux rowing") == .rings)
    #expect(ExerciseGear.stated(in: "good morning avec elastique") == .band)
    #expect(ExerciseGear.stated(in: "squat bulgare avec barre a disques") == .barbell)
    #expect(ExerciseGear.stated(in: "suspension passive a la barre de traction") == nil)
    #expect(ExerciseGear.stated(in: "dips poids du corps ou lestes") == nil)
    // The sheet names what the picture shows.
    let ringRow = try #require(ExerciseMediaCatalog.resolveCatalogId(name: "Tirage horizontal aux anneaux (Rowing)"))
    #expect(ExerciseMotionLibrary.index.catalog[ringRow] == "ring-row")
    #expect(ExerciseMediaCatalog.details(name: "Tirage face à la poulie (Face Pull)")?.equipment == ExerciseAnatomy.equipment("cable"))
    // Without a stated equipment the catalog's own alias still answers.
    #expect(ExerciseMediaCatalog.resolveCatalogId(name: "Rowing") == "0027")
}

@Test func catalogExercisesAreDrawnWithTheirOwnEquipment() {
    // scripts/exercise-motions.py gives each exercise its equipment's variant and fails on any exercise
    // still drawn otherwise (`equipment_mismatches`; the last 43 fixed on 2026-11-30).
    let held: [(String, [ExerciseProp.Kind])] = [
        ("cable", [.cable]), ("kettlebell", [.kettlebell]), ("dumbbell", [.dumbbells]),
        ("barbell", [.barbell, .barbellOnBack, .barbellOnHips]), ("smith", [.barbell, .barbellOnBack, .barbellOnHips]),
    ]
    var mismatches: [String] = []
    for (id, key) in ExerciseMotionLibrary.index.catalog {
        guard let equipment = ExerciseMediaCatalog.equipment(id), let motion = ExerciseMotionLibrary.file.motions[key],
              let wanted = held.first(where: { equipment.contains($0.0) })?.1 else { continue }
        let kinds = Set(motion.props.map(\.kind))
        let drawsALoad = !kinds.isDisjoint(with: [.cable, .kettlebell, .dumbbells, .barbell, .barbellOnBack, .barbellOnHips])
        if drawsALoad && kinds.isDisjoint(with: wanted) { mismatches.append("\(id) \(equipment) → \(key)") }
    }
    #expect(mismatches.isEmpty, "\(mismatches.sorted().joined(separator: "\n"))")
}

// The audit's leftovers (2026-11-30): a band looped above the knees, a torso that turns under a bar.
@Test func aKneeBandLoopsTheThighsAndATwistTurnsTheShoulders() throws {
    for key in ["glute-bridge-band", "bodyweight-squat-band", "seated-hip-abduction-band"] {
        let motion = try #require(ExerciseMotionLibrary.file.motions[key])
        #expect(motion.props.contains { $0.kind == .band && $0.grip == "knees" }, "\(key) draws its loop")
        #expect(MannequinRig.bandStrands(try #require(motion.props.first { $0.kind == .band })) == 1)
    }
    let twist = try #require(ExerciseMotionLibrary.file.motions["barbell-twist"])
    func shoulders(_ phase: Double) throws -> SIMD3<Float> {
        let bones = Mannequin.bones(twist, at: phase)
        let left = try #require(bones.first { $0.name == "upperArmL" }?.from)
        let right = try #require(bones.first { $0.name == "upperArmR" }?.from)
        return left - right
    }
    let start = try shoulders(0), turned = try shoulders(0.5)
    #expect(start.x * turned.x < 0, "the shoulders turn from one side to the other")
    // Square, wherever the pelvis stands: the weight sits over the middle of the feet, ahead of the ankles.
    let hips = Mannequin.bones(twist, at: 0.5)
    let left = try #require(hips.first { $0.name == "thighL" }?.from), right = try #require(hips.first { $0.name == "thighR" }?.from)
    #expect(abs(left.x - right.x) < 0.01, "the hips stay square")
}

// The biomechanics pass (docs/adr/0088): `scripts/exercise_biomechanics.py` reviews every motion; these
// hold what the app itself computes from the file for the ones that broke it most.
@Test func aFastMotionNeverJoltsBetweenTwoFrames() throws {
    for key in ["burpee", "run", "skater", "jump-rope", "jumping-jack", "mountain-climber", "snatch", "power-clean", "wall-march"] {
        let motion = try #require(ExerciseMotionLibrary.file.motions[key])
        let steps = MannequinLoop.steps(duration: motion.duration)
        let frame = Float(motion.duration) / Float(steps)
        let poses = (0..<steps).map { Mannequin.bones(motion, at: Double($0) / Double(steps)).filter { $0.segment != "hand" && $0.segment != "foot" } }
        for index in poses.indices {
            // The loop closes: the last frame is followed by the first.
            let before = poses[(index + steps - 1) % steps], after = poses[(index + 1) % steps]
            for (here, (past, next)) in zip(poses[index], zip(before, after)) {
                let gained = simd_length(next.to - 2 * here.to + past.to) / frame
                #expect(gained < 0.7, "\(key): \(here.name) gains \(gained) m/s in one frame at \(index)/\(steps)")
            }
        }
    }
}

// Seen on the rendered figure, not in the ranges: a knee left soft by an ankle raised onto the floor reads as a crouch.
@Test func aStandingLegAndAPlankAreStraight() throws {
    let held: [(String, Double)] = [("barbell-curl", 0), ("lateral-raise", 0.5), ("neck-stretch", 0), ("overhead-press", 0.5), ("deadlift", 0.5), ("burpee", 0.36)]
    for (key, phase) in held {
        let bones = Mannequin.bones(try #require(ExerciseMotionLibrary.file.motions[key]), at: phase)
        for side in ["L", "R"] {
            let thigh = try #require(bones.first { $0.name == "thigh" + side }), shin = try #require(bones.first { $0.name == "shin" + side })
            // Along the same line within 15 degrees.
            #expect(simd_dot(simd_normalize(thigh.to - thigh.from), simd_normalize(shin.to - shin.from)) > 0.966, "\(key): the \(side) knee is bent")
        }
    }
}

@Test func aMedicineBallIsHeldAndAWallSitStaysDown() throws {
    for key in ["medicine-ball-slam", "medicine-ball-chest-pass"] {
        let motion = try #require(ExerciseMotionLibrary.file.motions[key])
        for step in 0...24 {
            let bones = Mannequin.bones(motion, at: Double(step) / 24)
            let left = try #require(bones.first { $0.name == "handL" }?.to), right = try #require(bones.first { $0.name == "handR" }?.to)
            // The ball is 0.24 m across: the hands lie on its sides, not wider.
            #expect(simd_distance(left, right) < 0.36, "\(key): the hands let go of the ball at \(step)/24")
        }
    }
    let hold = try #require(ExerciseMotionLibrary.file.motions["wall-sit"])
    for step in 0...24 {
        for shin in Mannequin.bones(hold, at: Double(step) / 24) where shin.segment == "shin" {
            #expect(shin.to.y < 0.1, "a wall sit is held on both feet")
        }
    }
}

@Test func aRunningRepetitionIsCutIntoSixtyPosesASecond() {
    #expect(MannequinLoop.steps(duration: 2) == 120)
    #expect(MannequinLoop.step(elapsed: 0, duration: 2) == 0)
    // Two frames of a 120 Hz screen fall on one pose: the second costs nothing.
    #expect(MannequinLoop.step(elapsed: 1.0 / 120, duration: 2) == 0)
    #expect(MannequinLoop.step(elapsed: 1.5 / 60, duration: 2) == 1)
    // The next repetition reads the poses of the first again, and never runs past the last.
    #expect(MannequinLoop.step(elapsed: 2 + 1.5 / 60, duration: 2) == 1)
    #expect(MannequinLoop.step(elapsed: 1.9999, duration: 2) == 119)
    #expect(MannequinLoop.step(elapsed: 5, duration: 0) == 0)
}
