import Foundation
import Testing
@testable import Sharpit

private actor StubHealth: HealthGroundServing {
    private(set) var sent: [[HealthGroundInput]] = []
    private let fails: Bool
    init(fails: Bool = false) { self.fails = fails }
    func healthGrounds(token _: String) async throws -> [HealthGroundInput] { [HealthGroundInput(key: "cardiovascular", stage: "cleared")] }
    func replaceHealthGrounds(_ grounds: [HealthGroundInput], token _: String) async throws {
        if fails { throw SharpitAPIError.message("non") }
        sent.append(grounds)
    }
}

/// The conditions declared: corrected after the first questions, and asked about after a session.
@Suite("Steel: declared health")
@MainActor
struct SteelHealthTests {
    @Test("Only the condition answered for again is sent as such")
    func onlyTheAnswerGivenAgainIsRenewed() async {
        let client = StubHealth(), store = SteelHealthStore(client: client, tokenProvider: { "t" })
        store.save(HealthGroundInput(key: "asthma", stage: "controlled"))
        #expect(store.grounds.isEmpty, "nothing is written over a list never read")
        await store.load()
        store.save(HealthGroundInput(key: "cardiovascular", stage: "cleared", renewed: true))
        await store.settle()
        store.save(HealthGroundInput(key: "asthma", stage: "controlled", renewed: true))
        await store.settle()
        let sent = await client.sent
        #expect(sent.count == 2)
        #expect(sent.first?.first?.renewed == true)
        #expect(sent.last?.first { $0.key == "cardiovascular" }?.renewed == nil)
        #expect(sent.last?.first { $0.key == "asthma" }?.renewed == true)
    }

    @Test("A change that could not be sent is taken back")
    func aRefusalIsTakenBack() async {
        let store = SteelHealthStore(client: StubHealth(fails: true), tokenProvider: { "t" })
        await store.load()
        store.remove("cardiovascular")
        #expect(store.grounds.isEmpty)
        await store.settle()
        #expect(store.grounds.map(\.key) == ["cardiovascular"])
    }

    @Test("The question reads beside a status with none, and one from an older server")
    func theStatusReads() throws {
        let status = try JSONDecoder().decode(V1PostSessionStatus.self, from: Data(#"""
        { "apiVersion": 1, "checkIn": null, "adaptFocus": null, "health": { "key": "asthma", "question": "Ton souffle ?", "answered": "short", "advice": null,
          "answers": [{ "id": "normal", "label": "Normal", "detail": null }, { "id": "short", "label": "Un peu court", "detail": null }] } }
        """#.utf8))
        #expect(status.health?.said?.label == "Un peu court")
        #expect(try JSONDecoder().decode(V1PostSessionStatus.self, from: Data(#"{ "checkIn": null, "adaptFocus": null }"#.utf8)).health == nil)
    }
}
