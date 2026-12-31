import Foundation

/// The equipment an exercise's name says it is done with — « aux anneaux », « avec élastique »,
/// « aux haltères » — which a catalog match must share (the athlete's audit, 2026-11-30): before,
/// « Tirage horizontal aux anneaux (Rowing) » opened the barbell row and « Good morning avec
/// élastique » the barbell good morning.
enum ExerciseGear: String, Equatable, Sendable {
    case rings, straps, cable, kettlebell, dumbbell, barbell, band, bodyweight

    /// The gear a name states, read on its folded form (`ExerciseMediaCatalog.normalize`); nil when it
    /// names none, or offers a choice (« Dips (poids du corps ou lestés) »).
    static func stated(in folded: String) -> ExerciseGear? {
        let padded = " \(folded) "
        let words = Set(folded.split(separator: " "))
        guard !words.contains("ou") else { return nil }
        if words.contains("anneau") || words.contains("anneaux") || words.contains("rings") || words.contains("ring")
            || padded.contains(" en suspension ") { return .rings }
        if words.contains("trx") || words.contains("sangle") || words.contains("sangles") { return .straps }
        if words.contains("poulie") || words.contains("cable") || words.contains("cables") { return .cable }
        if words.contains("kettlebell") || words.contains("kettlebells") { return .kettlebell }
        if words.contains("haltere") || words.contains("halteres") || words.contains("dumbbell") || words.contains("dumbbells") { return .dumbbell }
        // « barre » alone is a barbell; a pull-up bar, a low bar or parallel bars are not.
        if words.contains("barbell")
            || (words.contains("barre") && !["barre de traction", "barre fixe", "barre basse"].contains { padded.contains(" \($0) ") }) {
            return .barbell
        }
        if words.contains("elastique") || words.contains("elastiques") || words.contains("bande") || words.contains("band") { return .band }
        if padded.contains(" poids du corps ") || padded.contains(" sans charge ") || words.contains("bodyweight") { return .bodyweight }
        return nil
    }

    /// Whether a catalog exercise is done with this gear, from its equipment (the dataset's words) or,
    /// for rings — filed under body weight — its name.
    func fits(_ catalogId: String) -> Bool {
        guard let equipment = ExerciseMediaCatalog.equipment(catalogId) else { return false }
        let name = ExerciseMediaCatalog.englishName(catalogId) ?? ""
        switch self {
        case .rings, .straps: return name.contains("ring") || name.contains("suspen")
        case .cable: return equipment.contains("cable")
        case .kettlebell: return equipment.contains("kettlebell")
        case .dumbbell: return equipment.contains("dumbbell")
        case .barbell: return ["barbell", "smith", "trap bar"].contains { equipment.contains($0) }
        case .band: return equipment.contains("band")
        case .bodyweight: return equipment == "body weight" || equipment == "assisted"
        }
    }
}
