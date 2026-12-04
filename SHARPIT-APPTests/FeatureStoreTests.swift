import Foundation
import Testing
@testable import Sharpit

private actor FeatureProfileClient: AthleteProfileServing {
    var stored = V1FeaturePrefs()
    var failsPatch = false

    func setFailsPatch(_ fails: Bool) { failsPatch = fails }
    func setStored(_ prefs: V1FeaturePrefs) { stored = prefs }

    func athleteProfile(token: String) async throws -> V1AthleteProfile {
        V1AthleteProfile(featurePrefs: stored)
    }

    func patchAthleteProfile(_ patch: AthleteProfilePatch, token: String) async throws -> V1AthleteProfile {
        // A refusal: a transient failure would be tried again for seconds first.
        if failsPatch { throw SharpitAPIError.badRequest }
        if case .object(let object)? = patch.fields["featurePrefs"] {
            for feature in SharpitFeature.allCases {
                if case .bool(let on)? = object[feature.rawValue] { stored.set(feature, on) }
            }
        }
        return V1AthleteProfile(featurePrefs: stored)
    }

    func thresholdHistory(token: String) async throws -> [V1ThresholdSnapshot] { [] }
}

private func tempDirectory() -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Test func aMissingFeatureKeyIsOn() throws {
    let prefs = try JSONDecoder().decode(V1FeaturePrefs.self, from: Data(#"{ "version": 1, "nutrition": false }"#.utf8))

    #expect(!prefs.nutrition)
    #expect(prefs.journal && prefs.health && prefs.regularity)
}

@MainActor
@Test func turningAFeatureOffSavesItAndTellsTheWidgets() async {
    let directory = tempDirectory()
    let client = FeatureProfileClient()
    let store = FeatureStore(client: client, snapshotDirectory: directory)

    await store.set(.nutrition, on: false, tokenProvider: { "t" })

    #expect(!store.isOn(.nutrition))
    #expect(store.isOn(.journal))
    #expect(await client.stored.nutrition == false)
    #expect(WidgetSnapshotStore.read(from: directory)?.features?.nutrition == false)
    // The next launch opens with the same choice, before the network answers.
    #expect(!FeatureStore(client: client, snapshotDirectory: directory).isOn(.nutrition))
}

@MainActor
@Test func aSaveThatFailsPutsTheSwitchBack() async {
    let client = FeatureProfileClient()
    await client.setFailsPatch(true)
    let store = FeatureStore(client: client, snapshotDirectory: tempDirectory())

    await store.set(.health, on: false, tokenProvider: { "t" })

    #expect(store.isOn(.health))
}

/// The app reads the choice again on each return to the foreground: a page hidden on the web
/// while away is hidden on the iPhone without a relaunch.
@MainActor
@Test func aReadAfterAChangeElsewhereAdoptsIt() async {
    let client = FeatureProfileClient()
    let store = FeatureStore(client: client, snapshotDirectory: tempDirectory())
    await store.load(tokenProvider: { "t" })
    #expect(store.isOn(.journal))

    var hiddenOnTheWeb = V1FeaturePrefs()
    hiddenOnTheWeb.set(.journal, false)
    await client.setStored(hiddenOnTheWeb)
    await store.load(tokenProvider: { "t" })

    #expect(!store.isOn(.journal))
}

@Test func everyFeaturePageSaysWhyAndWhere() {
    for feature in SharpitFeature.allCases {
        #expect(!feature.why.isEmpty)
        #expect(!feature.places.isEmpty)
    }
    // A widget's place is named only for the features that have one.
    #expect(SharpitFeature.journal.places.allSatisfy { !$0.contains("widget") })
    #expect(SharpitFeature.nutrition.places.contains { $0.contains("widget") })
}
