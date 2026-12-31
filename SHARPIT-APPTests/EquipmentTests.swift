import Foundation
import Testing
import UIKit
@testable import Sharpit

@Test func equipmentPatchCarriesExpectedJsonShape() throws {
    var patch = AthleteProfilePatch()
    let eq = V1AthleteEquipment(
        version: 1,
        strengthVenue: "home",
        owned: ["run_track", "bike_home_trainer"]
    )
    patch.setEquipment(eq)

    #expect(patch.fields.keys.contains("equipment"))
    guard case .object(let dict) = patch.fields["equipment"] else {
        Issue.record("Expected object in equipment patch")
        return
    }
    #expect(dict["version"] == .number(1))
    #expect(dict["strengthVenue"] == .string("home"))
    #expect(dict["owned"] == .array([.string("run_track"), .string("bike_home_trainer")]))
}

@Test func theHeaviestDumbbellIsSentOnlyOnceSaid() throws {
    func sent(_ equipment: V1AthleteEquipment) -> [String: JSONValue] {
        var patch = AthleteProfilePatch()
        patch.setEquipment(equipment)
        guard case .object(let fields) = patch.fields["equipment"] else { return [:] }
        return fields
    }
    #expect(sent(.init(strengthVenue: "home", owned: ["strength_dumbbells"], maxDumbbellKg: 21))["maxDumbbellKg"] == .number(21))
    #expect(sent(.init(strengthVenue: "home", owned: ["strength_dumbbells"])).keys.contains("maxDumbbellKg") == false)
    // A profile read before the server knew it still reads.
    let old = try JSONDecoder().decode(V1AthleteEquipment.self, from: Data(#"{"version":1,"strengthVenue":"home","owned":[]}"#.utf8))
    #expect(old.maxDumbbellKg == nil)
}

@Test func practicedSportsPatchCarriesExpectedJsonShape() throws {
    var patch = AthleteProfilePatch()
    let sports = V1AthletePracticedSports(
        version: 1,
        sports: ["run", "bike", "strength"]
    )
    patch.setPracticedSports(sports)

    #expect(patch.fields.keys.contains("practicedSports"))
    guard case .object(let dict) = patch.fields["practicedSports"] else {
        Issue.record("Expected object in practicedSports patch")
        return
    }
    #expect(dict["version"] == .number(1))
    #expect(dict["sports"] == .array([.string("run"), .string("bike"), .string("strength")]))
}

@Test func equipmentCatalogFiltersHomeItemsBasedOnVenue() {
    let homeItemsWithGym = EquipmentCatalog.items(for: .strength, venue: .gym)
    let homeItemsWithHome = EquipmentCatalog.items(for: .strength, venue: .home)
    let homeItemsWithBoth = EquipmentCatalog.items(for: .strength, venue: .both)
    let homeItemsWithBodyweight = EquipmentCatalog.items(for: .strength, venue: .bodyweight)

    // Gym or bodyweight alone excludes items requiring home equipment (like dumbbells, barbell, bench)
    #expect(!homeItemsWithGym.contains(where: { $0.id == "strength_dumbbells" }))
    #expect(!homeItemsWithBodyweight.contains(where: { $0.id == "strength_dumbbells" }))

    // Home and Both include dumbbells
    #expect(homeItemsWithHome.contains(where: { $0.id == "strength_dumbbells" }))
    #expect(homeItemsWithBoth.contains(where: { $0.id == "strength_dumbbells" }))

    // Weighted vest does not require home setup, so it is present everywhere
    #expect(homeItemsWithGym.contains(where: { $0.id == "strength_weighted_vest" }))
    #expect(homeItemsWithBodyweight.contains(where: { $0.id == "strength_weighted_vest" }))
}

@Test func whereTheAthleteLiftsIsTwoSwitchesAndBodyweightIsWhatIsLeft() {
    typealias Venue = V1AthleteEquipment.StrengthVenue
    #expect(Venue.training(inGym: true, atHome: false) == .gym)
    #expect(Venue.training(inGym: false, atHome: true) == .home)
    #expect(Venue.training(inGym: true, atHome: true) == .both)
    // Neither place: nothing to lift with, so bodyweight — never a third switch.
    #expect(Venue.training(inGym: false, atHome: false) == .bodyweight)
    for venue in Venue.allCases {
        #expect(Venue.training(inGym: venue.hasGym, atHome: venue.hasHome) == venue)
    }
}

@Test func equipmentAndPracticedSportsDecodesFromProfileJson() throws {
    let json = """
    {
        "displayMode": "essential",
        "equipment": {
            "version": 1,
            "strengthVenue": "both",
            "owned": ["bike_power_meter", "swim_fins"]
        },
        "practicedSports": {
            "version": 1,
            "sports": ["run", "bike", "swim", "triathlon", "strength"]
        }
    }
    """
    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: Data(json.utf8))
    #expect(profile.equipment != nil)
    #expect(profile.equipment?.strengthVenue == "both")
    #expect(profile.equipment?.owned == ["bike_power_meter", "swim_fins"])
    #expect(profile.practicedSports != nil)
    #expect(profile.practicedSports?.sports == ["run", "bike", "swim", "triathlon", "strength"])
}

@Test func everyPieceOfEquipmentIsDrawn() {
    let undrawn = EquipmentCatalog.all.filter { UIImage(named: $0.imageName) == nil }
    #expect(undrawn.map(\.id) == [])
}
