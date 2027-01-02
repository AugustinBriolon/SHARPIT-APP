import Foundation
import Testing
@testable import Sharpit

// MARK: - Patch semantics

/// The documented data-loss bug: a one-field save must not mention the other fields.
@Test func aPatchCarriesOnlyTheFieldsItWasGiven() throws {
    var patch = AthleteProfilePatch()
    patch.set(.ftpW, int: 215)

    #expect(patch.fields.keys.sorted() == ["ftpW"])
    #expect(patch.fields["ftpW"] == .number(215))
}

@Test func anEmptyPatchIsRecognisedAsEmpty() {
    #expect(AthleteProfilePatch().isEmpty)
}

@Test func clearingAFieldSendsAnExplicitNull() {
    var patch = AthleteProfilePatch()
    patch.set(.targetWeightKg, double: nil)

    #expect(patch.fields["targetWeightKg"] == .null)
}

@Test func anUnchangedFieldIsNotSent() {
    var patch = AthleteProfilePatch()
    patch.setIfChanged(.maxHr, int: 190, was: 190)
    patch.setIfChanged(.lthr, int: 168, was: 165)

    #expect(patch.fields.keys.sorted() == ["lthr"])
}

/// Clearing a field the athlete emptied is a change, so it still has to reach the server.
@Test func emptyingAFieldThatHeldAValueIsSentAsNull() {
    var patch = AthleteProfilePatch()
    patch.setIfChanged(.ftpW, int: nil, was: 240)

    #expect(patch.fields["ftpW"] == .null)
}

@Test func aBlankStringClearsRatherThanWritingAnEmptyValue() {
    var patch = AthleteProfilePatch()
    patch.set(.birthDate, string: "   ")

    #expect(patch.fields["birthDate"] == .null)
}

@Test func theBodySerialisesToJSONWithTheNullKept() throws {
    var patch = AthleteProfilePatch()
    patch.set(.ftpW, int: 215)
    patch.set(.lthr, int: nil)

    let data = try JSONSerialization.data(withJSONObject: patch.body)
    let decoded = try JSONDecoder().decode([String: JSONValue].self, from: data)

    #expect(decoded == ["ftpW": .number(215), "lthr": .null])
}

/// The web's patch validator has no `vo2max*` key, so the app must not be able to name one.
@Test func thePatchableFieldsMatchTheWebValidator() {
    let keys = Set(AthleteProfileField.allCases.map(\.rawValue))

    #expect(keys == [
        "displayMode", "locale", "heightCm", "birthDate", "targetWeightKg",
        "sleepTargetMinutes", "sleepBedtimeTargetMin",
        "ftpW", "maxHr", "lthr",
        "runThresholdPaceSecPerKm", "runEasyPaceSecPerKm", "swimCssSecPer100m", "defaultPoolLengthM", "hrZoneMethod",
        "equipment", "practicedSports", "trainingAvailability", "trainingBackground",
        "sex", "notificationPrefs",
    ])
}

// MARK: - Decoding

@Test func theProfileDecodesTheFieldsTheAppRenders() throws {
    let json = Data("""
    {
      "displayMode": "expert",
      "tier": "PRO",
      "heightCm": 178,
      "birthDate": "1990-04-12T00:00:00.000Z",
      "targetWeightKg": 71.5,
      "sleepTargetMinutes": 480,
      "sleepBedtimeTargetMin": 1350,
      "ftpW": 245,
      "maxHr": 190,
      "lthr": 168,
      "runThresholdPaceSecPerKm": 255,
      "swimCssSecPer100m": 98,
      "defaultPoolLengthM": 25,
      "vo2maxRunning": 54,
      "thresholdsSyncedAt": "2026-09-18T06:12:04.512Z"
    }
    """.utf8)

    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: json)

    #expect(profile.isExpertReading)
    #expect(profile.isPro)
    #expect(profile.heightCm == 178)
    #expect(profile.birthDate != nil)
    #expect(profile.sleepBedtimeTargetMin == 1350)
    #expect(profile.runThresholdPaceSecPerKm == 255)
    #expect(profile.vo2maxRunning == 54)
    #expect(profile.thresholdsSyncedAt != nil)
}

/// An athlete with no profile row still gets a density and a tier, and nothing else.
@Test func aProfileWithOnlyADensityDecodes() throws {
    let json = Data(#"{"id":"a1","displayMode":"essential","tier":"FREE"}"#.utf8)

    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: json)

    #expect(profile.isExpertReading == false)
    #expect(profile.isPro == false)
    #expect(profile.ftpW == nil)
}

/// A date the app cannot read must not take the whole profile down with it.
@Test func anUnreadableDateIsDroppedRatherThanFailingTheProfile() throws {
    let json = Data(#"{"heightCm":178,"birthDate":"12/04/1990"}"#.utf8)

    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: json)

    #expect(profile.heightCm == 178)
    #expect(profile.birthDate == nil)
}

@Test func aWeighInDecodesAndNamesItsScale() throws {
    let json = Data("""
    [
      {
        "id": "m2",
        "measuredAt": "2026-09-20T06:40:00.000Z",
        "source": "WITHINGS",
        "weightKg": 72.4,
        "bodyFatPct": 14.2,
        "musclePct": 42.1,
        "waterPct": 58.3,
        "boneKg": 3.1,
        "bmi": 22.4,
        "vascularAgeYears": 31
      }
    ]
    """.utf8)

    let measurements = try JSONDecoder().decode([V1BodyMeasurement].self, from: json)

    #expect(measurements.count == 1)
    #expect(measurements[0].weightKg == 72.4)
    #expect(measurements[0].source == "WITHINGS")
    #expect(measurements[0].bmi == 22.4)
}

@Test func aThresholdSnapshotNamesWhoSetIt() throws {
    let json = Data("""
    [
      { "id": "s1", "createdAt": "2026-09-18T06:12:04.512Z", "source": "garmin", "ftpW": 245 },
      { "id": "s2", "createdAt": "2026-08-01T09:00:00.000Z", "source": "estimated", "lthr": 165 },
      { "id": "s3", "createdAt": "2026-07-01T09:00:00.000Z", "source": "manual", "ftpW": 230 }
    ]
    """.utf8)

    let snapshots = try JSONDecoder().decode([V1ThresholdSnapshot].self, from: json)

    #expect(snapshots.map(\.sourceLabel) == ["Importé de ta montre", "Estimé", "Saisi à la main"])
}

// MARK: - Field formats

@Test func aPaceRoundTripsBetweenSecondsAndTheTypedValue() {
    #expect(ProfileFieldFormat.pace(255) == "4:15")
    // A swim CSS is the same format, per 100 m.
    #expect(ProfileFieldFormat.pace(98) == "1:38")
}

@Test func anUnsetThresholdReadsAsAnEmptyField() {
    #expect(ProfileFieldFormat.pace(nil).isEmpty)
    #expect(ProfileFieldFormat.pace(0).isEmpty)
    #expect(ProfileFieldFormat.decimal(nil).isEmpty)
}

@Test func aWeightIsWrittenAndReadWithTheFrenchComma() {
    #expect(ProfileFieldFormat.decimal(71.5) == "71,5")
    #expect(ProfileFieldFormat.parseDecimal("71,5") == 71.5)
    #expect(ProfileFieldFormat.parseDecimal("71.5") == 71.5)
    #expect(ProfileFieldFormat.parseDecimal("abc") == nil)
}

// MARK: - Body composition

@Test func anUnknownScaleIsNotNamed() {
    #expect(BodyCompositionReadout.scaleLabel("WITHINGS") == "Withings")
    #expect(BodyCompositionReadout.scaleLabel("garmin") == "Ta balance")
    #expect(BodyCompositionReadout.scaleLabel("some-new-provider") == nil)
    #expect(BodyCompositionReadout.scaleLabel(nil) == nil)
}

// MARK: - Reading density

private actor StubProfileClient: AthleteProfileServing {
    private let profile: V1AthleteProfile
    private let fails: Bool
    private let refusesPatch: Bool
    private(set) var patches: [AthleteProfilePatch] = []

    init(_ profile: V1AthleteProfile, fails: Bool = false, refusesPatch: Bool = false) {
        self.profile = profile
        self.fails = fails
        self.refusesPatch = refusesPatch
    }

    func athleteProfile(token _: String) async throws -> V1AthleteProfile {
        if fails { throw SharpitAPIError.server }
        return profile
    }

    func patchAthleteProfile(
        _ patch: AthleteProfilePatch,
        token _: String
    ) async throws -> V1AthleteProfile {
        patches.append(patch)
        if refusesPatch { throw SharpitAPIError.badRequest }
        var saved = profile
        if case .string(let mode) = patch.fields["displayMode"] {
            saved.displayMode = mode
        }
        return saved
    }

    func thresholdHistory(token _: String) async throws -> [V1ThresholdSnapshot] { [] }

    func recordedPatches() -> [AthleteProfilePatch] { patches }
}

@MainActor
@Test func theDensityIsEssentialUntilTheProfileAnswers() {
    let store = DisplayModeStore(client: StubProfileClient(V1AthleteProfile(displayMode: "expert")))

    #expect(store.isExpert == false)
    #expect(store.isResolved == false)
}

@MainActor
@Test func theDensityIsAdoptedFromTheProfile() async {
    let store = DisplayModeStore(client: StubProfileClient(V1AthleteProfile(displayMode: "expert")))

    await store.load(tokenProvider: { "t" })

    #expect(store.isExpert)
    #expect(store.isResolved)
}

/// A screen that cannot learn the density renders the essential reading rather than failing.
@MainActor
@Test func aFailedDensityReadStaysEssential() async {
    let store = DisplayModeStore(client: StubProfileClient(V1AthleteProfile(), fails: true))

    await store.load(tokenProvider: { "t" })

    #expect(store.isExpert == false)
    #expect(store.isResolved == false)
}

@MainActor
@Test func switchingToExpertSavesOnlyTheDensity() async {
    let client = StubProfileClient(V1AthleteProfile(displayMode: "essential", ftpW: 245))
    let store = AthleteProfileStore(client: client, tokenProvider: { "t" })

    await store.load()
    store.setExpertReading(true)
    // Shown on the tap, before the server has answered.
    #expect(store.isExpertReading)
    await store.settle()

    #expect(store.isExpertReading)
    // A one-field save must not mention the thresholds beside it.
    #expect(await client.recordedPatches().map(\.fields) == [["displayMode": .string("expert")]])
}

@MainActor
@Test func aRefusedSaveIsSaidAndTheProfileReadBack() async {
    let client = StubProfileClient(V1AthleteProfile(displayMode: "essential"), refusesPatch: true)
    let failures = SharpitWriteFailures()
    let store = AthleteProfileStore(client: client, tokenProvider: { "t" }, failures: failures)
    await store.load()

    store.setExpertReading(true)
    #expect(store.isExpertReading)
    await store.settle()

    // Refused, so not tried again, and what shows is what the server holds.
    #expect(await client.recordedPatches().count == 1)
    #expect(!store.isExpertReading)
    #expect(failures.latest?.message == "Profil non enregistré. Réessaie plus tard.")
}

@Test func aPatchAppliesToTheProfileAsTheServerWill() {
    let profile = V1AthleteProfile(
        heightCm: 180,
        ftpW: 245,
        notificationPrefs: V1NotificationPrefs(),
        featurePrefs: V1FeaturePrefs()
    )
    var patch = AthleteProfilePatch()
    patch.set(.heightCm, int: 182)
    patch.set(.ftpW, int: nil)
    patch.setFeature(.nutrition, on: false)

    let applied = profile.applying(patch)

    #expect(applied.heightCm == 182)
    #expect(applied.ftpW == nil)
    // A blob the server merges keeps the keys the patch did not name.
    #expect(applied.featurePrefs?.isOn(.nutrition) == false)
    #expect(applied.featurePrefs?.isOn(.journal) == true)
    #expect(applied.notificationPrefs == profile.notificationPrefs)
}
