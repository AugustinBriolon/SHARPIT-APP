import Foundation
import Testing
@testable import Sharpit

/// A session read in any window opens whole offline (`docs/adr/0075`).
@Test func eachSessionOfAListIsKeptWholeUnderItsId() throws {
    let disk = ActivityDiskCache(directory: FileManager.default.temporaryDirectory.appending(path: "plan-\(UUID().uuidString)"))
    let week = Data(#"""
    [{"id":"s1","date":"2026-12-18T00:00:00.000Z","type":"RUN","title":"Seuil",
      "breakdown":{"steps":[{"key":"0-0","label":"Échauffement","detail":"15 min","repeat":1,"kind":"warmup","seconds":900}],"derived":false,"warnings":[]}},
     {"id":"s2","date":"2026-12-19T00:00:00.000Z","type":"BIKE"}]
    """#.utf8)

    PlannedSessionClient.keepEach(week, in: disk)

    let client = PlannedSessionClient(disk: disk)
    let kept = try #require(client.storedPlannedSession(id: "s1"))
    #expect(kept.title == "Seuil")
    #expect(kept.breakdown?.steps.first?.label == "Échauffement")
    #expect(client.storedPlannedSession(id: "s2")?.type == "BIKE")
    #expect(client.storedPlannedSession(id: "missing") == nil)
    // What the server did not send as a list is not kept.
    PlannedSessionClient.keepEach(Data("{}".utf8), in: disk)
}
