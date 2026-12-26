import Foundation

/// The foods named in a sentence still being written, read on the iPhone at every letter: their pictures come with
/// the words, where the server's read took a pause and a trip. Only a first look: what is counted is the server's.
nonisolated enum SteelMealGlimpse {
    /// What separates two foods. « à » and « au » do not: « pâtes au beurre » is one dish.
    private static let breaks = [" et ", " avec ", " puis ", " plus ", " ensuite ", " suivi de ", " suivie de ", " suivis de ", " accompagné de ", " accompagnée de ", " and ", " with ", " then "]
    /// Said around a food, never part of its name.
    private static let around: Set<String> = [
        "j’ai", "j'ai", "mangé", "pris", "bu", "en", "au", "comme", "dessert", "entrée", "plat", "midi", "soir", "matin", "ce", "cette", "hier", "à", "goûter", "encore", "aussi", "d’abord", "d'abord",
        "du", "de", "des", "la", "le", "les", "un", "une", "deux", "trois", "quatre", "cinq", "six", "demi", "demie", "quelques", "peu", "beaucoup", "petit", "petite", "petits", "petites", "gros", "grosse", "grand", "grande", "bon", "bonne",
        "bout", "morceau", "morceaux", "tranche", "tranches", "part", "parts", "verre", "bol", "assiette", "portion", "poignée", "cuillère", "cuillères", "carré", "carrés", "g", "gr", "grammes", "kg", "ml", "cl",
        "i", "had", "ate", "a", "an", "some", "of", "the", "for", "slice", "slices", "piece", "glass", "bowl", "cup",
    ]

    /// The names, in the order they are told, said once each.
    static func names(in words: String) -> [String] {
        var text = " " + words.replacingOccurrences(of: "\n", with: ", ") + " "
        for separator in breaks { text = text.replacingOccurrences(of: separator, with: " , ", options: [.caseInsensitive]) }
        var names: [String] = []
        for part in text.split(whereSeparator: { ",.;:!?+()".contains($0) }) {
            let name = bare(String(part))
            if name.count >= 3, !names.contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) { names.append(name) }
        }
        return names
    }

    /// « 120 g de riz » is « riz », « d’une pomme » is « pomme ».
    private static func bare(_ part: String) -> String {
        var tokens = part.split(separator: " ").map(String.init)
        while let first = tokens.first {
            let word = first.lowercased()
            if around.contains(word) || word.first?.isNumber == true { tokens.removeFirst() } else if let cut = ["d’", "d'", "l’", "l'"].first(where: word.hasPrefix) {
                tokens[0] = String(first.dropFirst(cut.count))
                if tokens[0].isEmpty { tokens.removeFirst() }
            } else { break }
        }
        return tokens.joined(separator: " ")
    }
}
