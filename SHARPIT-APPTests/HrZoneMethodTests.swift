import Foundation
import Testing
@testable import Sharpit

// SHARPIT ADR-165: the heart-rate zone method and where a change applies.

@Test func lthrBoundsFollowTheLactateThreshold() {
    #expect(HrZoneBounds.bpm(.lthr, maxHr: 190, lthr: 170, restingHr: nil) == [138, 151, 158, 170])
    #expect(HrZoneBounds.bpm(.lthr, maxHr: 190, lthr: nil, restingHr: nil) == nil)
}

@Test func maxHrBoundsArePercentagesOfMaxHr() {
    #expect(HrZoneBounds.bpm(.maxHr, maxHr: 190, lthr: 170, restingHr: nil) == [114, 133, 152, 171])
    #expect(HrZoneBounds.bpm(.maxHr, maxHr: nil, lthr: 170, restingHr: nil) == nil)
}

@Test func reserveBoundsStartFromTheRestingHeartRate() {
    // 50 + pct × (190 − 50)
    #expect(HrZoneBounds.bpm(.hrReserve, maxHr: 190, lthr: nil, restingHr: 50) == [134, 148, 162, 176])
    #expect(HrZoneBounds.bpm(.hrReserve, maxHr: 190, lthr: nil, restingHr: nil) == nil)
}

@Test func theBoundsLineFallsBackToPercentages() {
    #expect(HrZoneBounds.line(.maxHr, maxHr: 190, lthr: nil, restingHr: nil)
        == "Z1 < 114 · Z2 114–133 · Z3 133–152 · Z4 152–171 · Z5 ≥ 171 bpm")
    #expect(HrZoneBounds.line(.hrReserve, maxHr: 190, lthr: nil, restingHr: nil)
        == "Z1 < 60 · Z2 60–70 · Z3 70–80 · Z4 80–90 · Z5 ≥ 90 % de la réserve")
}

@Test func eachMethodHasItsLabel() {
    #expect(HrZoneMethod.lthr.label == "Seuil lactique (LTHR)")
    #expect(HrZoneMethod.maxHr.label == "% FC max")
    #expect(HrZoneMethod.hrReserve.label == "% FC de réserve")
    #expect(ActivityZoneReadout.methodLine(.maxHr) == "Zones : % FC max")
    #expect(ActivityZoneReadout.methodLine(nil) == nil)
}

@Test func theSinceLineNamesTheDayAndThePreviousMethod() {
    #expect(HrZoneBounds.sinceLine(since: "2026-11-30", before: .lthr)
        == "Depuis le 30 novembre 2026 · avant : Seuil lactique (LTHR)")
    #expect(HrZoneBounds.sinceLine(since: nil, before: nil) == nil)
}

@Test func theProfileDecodesTheZoneMethod() throws {
    let json = #"{ "hrZoneMethod": "MAX_HR", "hrZoneMethodSince": "2026-11-30", "hrZoneMethodBefore": "LTHR" }"#
    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: Data(json.utf8))
    #expect(profile.hrZoneMethod == .maxHr)
    #expect(profile.hrZoneMethodSince == "2026-11-30")
    #expect(profile.hrZoneMethodBefore == .lthr)

    let older = try JSONDecoder().decode(V1AthleteProfile.self, from: Data("{}".utf8))
    #expect(older.hrZoneMethod == nil)
    #expect(older.hrZoneMethodSince == nil)
}

@Test func theCachedProfileKeepsTheZoneMethod() throws {
    var profile = V1AthleteProfile()
    profile.hrZoneMethod = .hrReserve
    profile.hrZoneMethodSince = "2026-11-30"
    profile.hrZoneMethodBefore = .maxHr
    let round = try JSONDecoder().decode(V1AthleteProfile.self, from: JSONEncoder().encode(profile))
    #expect(round == profile)
}

@Test(arguments: [(HrZoneMethodScope.history, "history"), (.fromToday, "fromToday")])
func aMethodChangeSendsItsScope(scope: HrZoneMethodScope, wire: String) {
    var patch = AthleteProfilePatch()
    patch.setHrZoneMethod(.hrReserve, scope: scope)
    #expect(patch.fields == ["hrZoneMethod": .string("HR_RESERVE"), "hrZoneMethodScope": .string(wire)])
}

@Test func theThresholdsFormNeverSendsTheMethod() {
    var profile = V1AthleteProfile(maxHr: 190, lthr: 170)
    profile.hrZoneMethod = .maxHr
    #expect(ProfileFormState(profile: profile).patch(against: profile).isEmpty)
}

@Test func theStreamsNameTheZoneMethodUsed() throws {
    let json = #"""
    { "thresholds": { "maxHr": 190, "lthr": 170, "restingHr": 48, "hrZoneMethod": "HR_RESERVE", "source": "profile" },
      "hr": { "zones": [], "hrZoneMethod": "MAX_HR" } }
    """#
    let analysis = try JSONDecoder().decode(V1ActivityAnalysis.self, from: Data(json.utf8))
    #expect(analysis.hr?.hrZoneMethod == .maxHr)
    #expect(analysis.thresholds?.restingHr == 48)
    #expect(analysis.thresholds?.hrZoneMethod == "HR_RESERVE")

    let none = try JSONDecoder().decode(V1ActivityAnalysis.self, from: Data(#"{ "hr": { "zones": [], "hrZoneMethod": null } }"#.utf8))
    #expect(none.hr?.hrZoneMethod == nil)
}

/// Each zone line names its range: open below the first, open above the last, nothing without bounds.
@Test func aZoneLineNamesItsRangeInItsUnit() {
    func zone(_ min: Double?, _ max: Double?) -> V1ActivityAnalysis.Zone {
        V1ActivityAnalysis.Zone(id: "z", label: "Zone", shortLabel: "Z", seconds: 60, percent: 10, min: min, max: max)
    }
    #expect(ActivityZoneReadout.range(zone(0, 137), isFirst: true, unit: "bpm") == "< 137 bpm")
    // The reserve's first zone starts at the resting pulse: still read as « under ».
    #expect(ActivityZoneReadout.range(zone(50, 134), isFirst: true, unit: "bpm") == "< 134 bpm")
    #expect(ActivityZoneReadout.range(zone(137, 150), isFirst: false, unit: "bpm") == "137–150 bpm")
    #expect(ActivityZoneReadout.range(zone(169, nil), isFirst: false, unit: "bpm") == "≥ 169 bpm")
    #expect(ActivityZoneReadout.range(zone(94, 128), isFirst: false, unit: "W") == "94–128 W")
    #expect(ActivityZoneReadout.range(zone(nil, nil), isFirst: true, unit: "bpm") == nil)
}
