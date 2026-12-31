import Foundation

/// The exercises the coach and the plan write (SHARPIT-WEBAPP ADR-252), by their one French name: the
/// server's own list, copied here when it changes. The list of exercises finds them first, where the
/// catalog under them only speaks English.
nonisolated struct ExerciseLibrary: Decodable, Sendable {
    let name: String
    let catalogId: String?
    var needs: [[String]]?
    var gymOnly: Bool?
    var aliases: [String]?

    static let all: [ExerciseLibrary] = {
        let url = Bundle.main.url(forResource: "exercise-library", withExtension: "json")
            ?? Bundle.allBundles.lazy.compactMap { $0.url(forResource: "exercise-library", withExtension: "json") }.first
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ExerciseLibrary].self, from: data)) ?? []
    }()

    var spellings: [String] { ([name] + (aliases ?? [])).map(ExerciseMediaCatalog.normalize) }
}
