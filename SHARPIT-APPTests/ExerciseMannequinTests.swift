import Foundation
import UIKit
import simd
import Testing
@testable import Sharpit

@Test func everyBundledMotionIsWellFormed() {
    let file = ExerciseMotionLibrary.file
    #expect(file.motions.count >= 300)
    for (name, motion) in file.motions {
        #expect(motion.duration >= 0.5, "\(name) lasts")
        #expect((motion.frames ?? 0) >= 24 && motion.at != nil, "\(name) has its loop")
        #expect(motion.hands?.count == 2 && motion.grip?.count == 2, "\(name) says how its hands are held")
        #expect((motion.hull?.count ?? 0) >= 4, "\(name) says what a picture frames")
    }
    for (id, key) in ExerciseMotionLibrary.index.catalog {
        #expect(file.motions[key] != nil, "catalog \(id) points to a motion")
    }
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
        for shape in SteelHumanShape.allCases {
            for dark in [false, true] {
                let name = ExerciseMotionLibrary.thumbName(key, dark: dark, shape: shape)
                let url = Bundle.allBundles.lazy.compactMap { $0.url(forResource: name, withExtension: "heic") }.first
                #expect(url != nil, "no \(name)")
            }
        }
    }
}

/// A list opening asks for a page of pictures at once: decoded together, they once held every thread
/// and none came.
@Test(.timeLimit(.minutes(1))) func aPageOfPicturesAskedTogetherAllCome() async {
    let keys = ExerciseMotionLibrary.file.motions.keys.sorted().suffix(24)
    let drawn = await withTaskGroup(of: Bool.self) { group in
        for key in keys { group.addTask { await ExerciseThumbCache.shared.image(key) != nil } }
        var drawn = 0
        for await came in group where came { drawn += 1 }
        return drawn
    }
    #expect(drawn == 24)
}

@Test func mostOfTheCatalogIsDrawnByTheMannequin() {
    // scripts/exercise_coverage.py files each catalog exercise under a motion; machines, cables and
    // free weights alike. What it leaves out (cardio machines, balls, gymnastics holds) keeps the glyph.
    #expect(ExerciseMotionLibrary.index.catalog.count == ExerciseMediaCatalog.browse.count || ExerciseMotionLibrary.index.catalog.count >= 1300)
    #expect(ExerciseMotionLibrary.key(catalogId: "0198") == "lat-pulldown")
    #expect(ExerciseMotionLibrary.key(catalogId: "0739") == "leg-press")
    #expect(ExerciseMotionLibrary.key(catalogId: "0047") == "incline-bench-press")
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

@Test func everyCatalogExerciseHasAMotion() {
    // The athlete's call (2026-11-28): no exercise left on the glyph. The last ones are drawn by the
    // muscle the catalog says they work (scripts/exercise_coverage.py, FALLBACK).
    #expect(ExerciseMotionLibrary.index.catalog.count >= 1324)
    #expect(ExerciseMotionLibrary.key(catalogId: "0126") == "wrist-curl")
    #expect(ExerciseMotionLibrary.key(catalogId: "0648") == "power-clean")
    #expect(ExerciseMotionLibrary.key(catalogId: "0271") == "ball-crunch")
}

@Test func aListsPictureNeedsOnlyTheSmallCatalogFile() throws {
    // The performance pass (2026-11-28): which motion draws an exercise is a small file read at
    // once; the motions are decoded apart, off the main thread, and the poses are read where they lie in their file. Budgets, not habits.
    let bundle = try #require(Bundle.allBundles.first { $0.url(forResource: "exercise-catalog", withExtension: "json") != nil })
    let catalog = try Data(contentsOf: try #require(bundle.url(forResource: "exercise-catalog", withExtension: "json")))
    #expect(catalog.count < 100_000, "the catalog file stays small")
    let poses = try Data(contentsOf: try #require(bundle.url(forResource: "exercise-motions", withExtension: "json")))
    #expect((try JSONSerialization.jsonObject(with: poses) as? [String: Any])?.keys.sorted() == ["motions"], "the poses file carries no catalog")
    let thumbs = (bundle.urls(forResourcesWithExtension: "heic", subdirectory: nil) ?? []).filter { $0.lastPathComponent.hasPrefix("exercise-thumb-") }
    let weight = try thumbs.reduce(0) { $0 + (try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) }
    #expect(weight < 3_000_000, "the bundled pictures, man and woman, light and dark, stay under 3 MB (\(weight) bytes)")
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
        "Gobelet Squat (Tempo lent 3-0-3)": "goblet-squat-dumbbell",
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
        "Livre ouvert": "thoracic-rotation",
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

// The audit's leftovers (2026-11-30): a band looped above the knees.
@Test func aKneeBandLoopsTheThighs() throws {
    for key in ["glute-bridge-band", "bodyweight-squat-band", "seated-hip-abduction-band"] {
        let motion = try #require(ExerciseMotionLibrary.file.motions[key])
        #expect(motion.props.contains { $0.kind == .band && $0.grip == "knees" }, "\(key) draws its loop")
        #expect(MannequinRig.bandStrands(try #require(motion.props.first { $0.kind == .band })) == 1)
    }
}


// The coach and the plan write only these names (SHARPIT-WEBAPP ADR-252): the fixture is the server's
// `exercise-library.json`, copied when it changes.
private struct LibraryExercise: Decodable {
    let name: String
    let catalogId: String?
    let needs: [[String]]?
    let gymOnly: Bool?
}

@Test func everyExerciseTheServerWritesIsDrawnWithTheGearItTakes() throws {
    let url = try #require(Bundle.allBundles.lazy.compactMap { $0.url(forResource: "exercise-library", withExtension: "json") }.first)
    let library = try JSONDecoder().decode([LibraryExercise].self, from: Data(contentsOf: url))
    #expect(library.count > 100)
    for exercise in library {
        let key = ExerciseMotionLibrary.key(catalogId: exercise.catalogId, name: exercise.name)
        #expect(key != nil, "« \(exercise.name) » has no movement")
        #expect(ExerciseHowToLibrary.howTo(catalogId: exercise.catalogId, name: exercise.name) != nil, "« \(exercise.name) » has no text")
        let kit = ExerciseKit(name: exercise.name, catalogId: exercise.catalogId)?.items ?? []
        guard exercise.gymOnly != true else { continue }
        let shown = Set(kit.map(\.id)), needs = exercise.needs ?? []
        let owned = shown.filter { $0.hasPrefix("strength_") }
        #expect(owned.isSubset(of: Set(needs.joined())), "« \(exercise.name) » shows \(owned) for \(needs)")
        #expect(needs.allSatisfy { !shown.isDisjoint(with: $0) }, "« \(exercise.name) » hides some of \(needs)")
        #expect(shown.isDisjoint(with: ["cable", "machine", "kettlebell"]), "« \(exercise.name) » needs a gym")
    }
}

@Test func aStoredIdDoneWithOtherGearIsNotBelieved() {
    // The session of 2026-12-31: dumbbells and rings written, a barbell drawn three times.
    let session = [
        ("Squat avec haltère (Gobelet) aux haltères", "0043"), ("Tirage horizontal aux anneaux (Rowing) aux anneaux", "0027"),
        ("Soulevé de terre roumain avec haltères avec haltères", "0032"), ("Rowing haltère", "0027"),
    ]
    for (name, id) in session {
        let kinds = ExerciseMotionLibrary.motion(catalogId: id, name: name)?.props.map(\.kind) ?? []
        #expect(Set(kinds).isDisjoint(with: [.barbell, .barbellOnBack, .cable]), "\(name) draws \(kinds)")
        #expect(ExerciseKit(name: name, catalogId: id)?.items.contains { $0.id == "strength_barbell" } != true, "\(name)")
    }
}

@Test func theKitIsReadFromWhatIsDrawn() {
    func words(_ name: String) -> String? { ExerciseKit(name: name)?.words() }
    #expect(words("Squat gobelet") == "Haltères")
    #expect(words("Pompe") == nil && words("Rotation thoracique") == nil, "nothing to have, nothing to say")
    #expect(words("Développé couché avec haltères") == "Banc et haltères")
    #expect(ExerciseKit(name: "Tirage horizontal au TRX")?.items.map(\.id) == ["strength_trx"])
    #expect(words("Tirage vertical à la poulie") == "Poulie")
    #expect(words("Leg curl allongé à la machine") == "Machine de salle")
    #expect(ExerciseKit(name: "Clamshell avec élastique")?.items.map(\.id) == ["strength_bands"])
    #expect(ExerciseKit(name: "Respiration diaphragmatique") == nil)
}
