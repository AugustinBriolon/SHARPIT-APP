import Foundation
import Testing
@testable import Sharpit

@Suite("Steel programmes")
@MainActor
struct SteelProgrammeTests {
    private func read(_ json: String) throws -> V1Programme { try JSONDecoder().decode(V1Programme.self, from: Data(json.utf8)) }

    @Test("A programme is read whole, and its phase becomes a session with its cues")
    func followed() throws {
        let programme = try read(SteelProgrammeDemo.followed)
        #expect(programme.mustSee == nil)
        #expect(programme.phase?.key == "calm")
        let session = try #require(SteelProgrammeWords.session(programme))
        #expect(session.title == programme.name)
        #expect(session.exerciseGroups.map(\.name) == programme.phase?.exercises.map(\.name))
        #expect(session.targets.first?.notes == programme.phase?.exercises.first?.cue)
    }

    @Test("A suspected fracture gives someone to see and no session")
    func referral() throws {
        let programme = try read(SteelProgrammeDemo.referral)
        #expect(programme.mustSee == .referral)
        #expect(programme.phases.isEmpty)
        #expect(SteelProgrammeWords.session(programme) == nil)
        #expect(!programme.urgent.isEmpty)
    }

    @Test("A quiet pain opens the next phase, and the athlete's yes is what the web is sent")
    func confirming() async throws {
        let programme = try read(SteelProgrammeDemo.confirming())
        #expect(programme.toConfirm == .init(key: "rebuild", title: "Reconstruire"))
        #expect(programme.phase?.key == "calm")
        #expect(try read(SteelProgrammeDemo.followed).toConfirm == nil)

        let client = ConfirmingClient()
        let store = SensitiveZonesStore(client: client, tokenProvider: { "token" })
        let zone = try JSONDecoder().decode(V1SensitiveZone.self, from: Data(#"{"id":"z","title":"Genou","category":"PAIN","categoryLabel":"","status":"ACTIVE","statusLabel":"","startDate":"2026-12-01T00:00:00.000Z","strategyLabel":"","strategyDetail":""}"#.utf8))
        await store.confirm(try #require(programme.toConfirm), for: zone)
        #expect(await client.said == ["z rebuild"])
    }

    /// The movements the web sends without a picture (`rehab-programmes.json`), less those that now have
    /// their own (docs/adr/0114): the Nordic curl, the cat and cow, the wall sit, the chest in a doorway.
    @Test("A movement without a picture borrows none from a near name")
    func neighbours() {
        let names = ["Glissement du nerf sciatique", "Bras et jambe opposés", "Marche-course", "Coquillage avec élastique", "Pont tenu, talons éloignés", "Glissés de talons", "Accélérations progressives", "Descente de marche contrôlée", "Petits sauts sur place", "Bascule du bassin sur une marche", "Petits sauts sur un pied", "Chaise avec sangle derrière les genoux", "Tenir sur la pointe des pieds", "Équilibre sur un pied", "Étirement de la plante du pied", "Pied court", "Montée sur pointe, serviette sous les orteils", "Genou au mur", "Pied vers l'extérieur avec élastique", "Serrer un ballon entre les genoux", "Pousser le genou contre la main", "Genou vers le haut, contre élastique", "Pousser contre un élastique, debout", "Pousser la main contre un mur", "Glissés de bras au mur", "Rotation du cou", "Rentrer le menton", "Livre ouvert", "Pousser la tête contre la main", "Extension du haut du dos sur un rouleau", "Glissement du nerf de l'avant-bras", "Écarter les doigts avec un élastique", "Devant de hanche, à genoux", "Pied vers l'intérieur avec élastique", "Genoux d'un côté à l'autre, assis", "Marche pieds alignés sur les genoux", "Étirement du mollet, genou plié", "Bras passé sous le corps"]
        let borrowed = names.filter { ExerciseMediaCatalog.resolveCatalogId(name: $0) != nil }
        #expect(borrowed.isEmpty)
    }

    @Test("A zone from a server that knows no programme still reads")
    func older() throws {
        let zone = try JSONDecoder().decode(V1SensitiveZone.self, from: Data(#"""
        {"id":"z","title":"Genou","category":"PAIN","categoryLabel":"Douleur","status":"ACTIVE","statusLabel":"Active",
         "startDate":"2026-12-01T00:00:00.000Z","strategyLabel":"","strategyDetail":""}
        """#.utf8))
        #expect(zone.programme == nil && zone.proposals.isEmpty)
    }

    @Test("Stopping a programme says so to the web, and what it cannot read comes back in its words")
    func store() async throws {
        let store = SensitiveZonesStore(client: PickyClient(), tokenProvider: { "token" })
        #expect(await store.declare(.newReport()) == false)
        #expect(store.saveError == "Je n’ai pas reconnu.")
    }

    @Test("The dictionary puts a word right, and leaves a right sentence alone")
    func spelling() {
        #expect(SteelSpelling.checked("genou droit", language: "fr") == nil)
        #expect(SteelSpelling.checked("genou droit doulourreux", language: "fr") == "genou droit douloureux")
    }

    @Test("A correction may move letters, never say something else")
    func sameSentence() {
        #expect(SteelSpelling.isSameSentence("genou droit douloureux", as: "genuo droit douloureu"))
        #expect(!SteelSpelling.isSameSentence("Voici le texte : genou droit", as: "genou droi"))
        #expect(!SteelSpelling.isSameSentence("épaule droite", as: "genou droit"))
    }
}

private actor ConfirmingClient: SensitiveZoneServing {
    private(set) var said: [String] = []
    func confirmPhase(_ phaseKey: String, noteId: String, token _: String) async throws { said.append("\(noteId) \(phaseKey)") }
    func sensitiveZonesData(token _: String) async throws -> Data { Data(#"{"bodyParts":[],"recentSessions":[],"zones":[]}"#.utf8) }
    func createNote(_: CreatePhysicalNoteInput, token _: String) async throws {}
    func updateNote(id _: String, patch _: PhysicalNotePatch, token _: String) async throws {}
    func addCheckin(noteId _: String, input _: PhysicalCheckinInput, token _: String) async throws {}
    func deleteNote(id _: String, token _: String) async throws {}
}

private struct PickyClient: SensitiveZoneServing {
    func sensitiveZonesData(token _: String) async throws -> Data { Data("{}".utf8) }
    func createNote(_: CreatePhysicalNoteInput, token _: String) async throws { throw SharpitAPIError.message("Je n’ai pas reconnu.") }
    func updateNote(id _: String, patch _: PhysicalNotePatch, token _: String) async throws {}
    func addCheckin(noteId _: String, input _: PhysicalCheckinInput, token _: String) async throws {}
    func deleteNote(id _: String, token _: String) async throws {}
}
