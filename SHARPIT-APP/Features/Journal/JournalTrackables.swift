import Foundation
import SwiftUI

/// The drawer's filter chips, in the web's order.
nonisolated enum JournalCategory: String, CaseIterable, Identifiable, Sendable {
    case automatique
    case bienEtre = "bien_etre"
    case sante
    case medicament
    case nutrition
    case complement
    case sommeil
    case styleVie = "style_vie"
    case comportement

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatique: String(localized: "Automatique")
        case .sante: String(localized: "État de santé")
        case .medicament: String(localized: "Médicament")
        case .nutrition: String(localized: "Nutrition")
        case .complement: String(localized: "Complément")
        case .sommeil: String(localized: "Sommeil")
        case .styleVie: String(localized: "Style de vie")
        case .comportement: String(localized: "Comportement")
        case .bienEtre: "Bien-être"
        }
    }

    /// The category's data hue, on the glyphs of its signals and the mark of its title.
    var hue: Color {
        switch self {
        case .sante: SharpitColor.statusAlertMark
        case .nutrition: SharpitColor.pillarNutrition
        case .complement: SharpitColor.pillarRecovery
        case .styleVie: SharpitColor.zone3
        case .bienEtre: SharpitColor.zone2
        case .medicament: SharpitColor.pillarCoach
        case .comportement: SharpitColor.statusWatchMark
        case .sommeil: SharpitColor.pillarSleep
        case .automatique: SharpitColor.slate
        }
    }

    /// Logical sort order for athlete's daily journal flow.
    var sortOrder: Int {
        switch self {
        case .sante: 0
        case .nutrition: 1
        case .complement: 2
        case .styleVie: 3
        case .bienEtre: 4
        case .medicament: 5
        case .comportement: 6
        case .sommeil: 7
        case .automatique: 8
        }
    }
}

/// When a signal happened.
///
/// Its own axis rather than a reading of `JournalCategory`: the category answers "what kind
/// of thing is this" and drives the drawer's filters, the window answers "when did it happen"
/// and drives the screen's order. They happen to coincide today — every Sommeil signal is a
/// night signal — but the web already separates them (`hydration_quality` sits in its sleep
/// group with a day window), so deriving one from the other would break on the next signal
/// the web adds.
nonisolated enum JournalDayWindow: Hashable, Sendable {
    /// The training day itself.
    case calendarDay
    /// The night that ends on this training day: the evening of J-1 through waking on J.
    case priorNight
}

/// One thing the athlete can record on a day.
///
/// `id` is the preferences key and, for a factor, also the key stored on the day. The web's
/// nutrition panel reads another endpoint: it stays out of this list and out of the app's
/// screens, but its preference survives a save — see `JournalPrefs`.
nonisolated struct JournalTrackable: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// A yes / no / unanswered signal stored in the day's factor bag.
        case factor
        case caffeine
        case mood
        case hydration
        /// Minutes behind the wheel, set by quarter hours.
        case driving
        /// Derived from the devices, never answered: the athlete turns it on in the drawer
        /// and reads it in the checklist. It carries no state on the day's entry.
        case auto
        /// A diet the athlete follows, switched on in the drawer: the coach reads the day's food
        /// against it and Nutrition names it. A standing choice, so no row on the day.
        case diet
    }

    let id: String
    let label: String
    let category: JournalCategory
    /// The line's Apple emoji (the athlete's call, 2026-11-29, `docs/adr/0044`).
    let emoji: String
    var kind: Kind = .factor
    var window: JournalDayWindow = .calendarDay
}

nonisolated enum JournalCatalogue {
    static let all: [JournalTrackable] = [
        // Automatique — read from the devices, never answered. Their order is the web's and
        // is the order the checklist renders in, so `JournalAutoItem.ids` has to match.
        JournalTrackable(
            id: "steps_10k",
            label: String(localized: "Pas (objectif)"),
            category: .automatique,
            emoji: "👣",
            kind: .auto
        ),
        JournalTrackable(
            id: "stress_ok",
            label: String(localized: "Stress sous cible"),
            category: .automatique,
            emoji: "😌",
            kind: .auto
        ),
        JournalTrackable(
            id: "nap",
            label: String(localized: "Sieste"),
            category: .automatique,
            emoji: "💤",
            kind: .auto
        ),
        JournalTrackable(
            id: "cardio_20",
            label: String(localized: "Cardio"),
            category: .automatique,
            emoji: "❤️",
            kind: .auto
        ),
        JournalTrackable(
            id: "strength_20",
            label: String(localized: "Force"),
            category: .automatique,
            emoji: "🏋️",
            kind: .auto
        ),
        JournalTrackable(
            id: "sleep_target",
            label: String(localized: "Sommeil ≥ cible"),
            category: .automatique,
            emoji: "🛏️",
            kind: .auto
        ),
        JournalTrackable(
            id: "body_battery_ok",
            label: String(localized: "Body Battery"),
            category: .automatique,
            emoji: "🔋",
            kind: .auto
        ),
        JournalTrackable(
            id: "hydration_sync",
            label: String(localized: "Hydratation (sync)"),
            category: .automatique,
            emoji: "💧",
            kind: .auto
        ),
        // Shown although nothing feeds it yet: the web lists it too, always as "Données
        // absentes", and hiding it here would make the two clients disagree.
        JournalTrackable(
            id: "outdoor_minutes",
            label: String(localized: "Temps outdoor"),
            category: .automatique,
            emoji: "🌳",
            kind: .auto
        ),

        // Bien-être — the three day basics, which are values rather than signals.
        JournalTrackable(
            id: "metric_caffeine",
            label: String(localized: "Caféine"),
            category: .bienEtre,
            emoji: "☕️",
            kind: .caffeine
        ),
        JournalTrackable(
            id: "metric_mood",
            label: String(localized: "Humeur"),
            category: .bienEtre,
            emoji: "🙂",
            kind: .mood
        ),
        JournalTrackable(
            id: "metric_hydration",
            label: String(localized: "Hydratation"),
            category: .bienEtre,
            emoji: "💧",
            kind: .hydration
        ),
        JournalTrackable(
            id: "metric_driving",
            label: String(localized: "Conduite"),
            category: .styleVie,
            emoji: "🚗",
            kind: .driving
        ),

        // État de santé
        JournalTrackable(id: "fever", label: String(localized: "Fièvre"), category: .sante, emoji: "🤒"),
        JournalTrackable(id: "menstruation", label: String(localized: "Menstruation"), category: .sante, emoji: "🩸"),
        JournalTrackable(id: "tobacco", label: String(localized: "Tabac"), category: .sante, emoji: "🚬"),
        JournalTrackable(id: "headache", label: String(localized: "Maux de tête"), category: .sante, emoji: "🤕"),
        JournalTrackable(id: "pain", label: String(localized: "Douleur"), category: .sante, emoji: "🩹"),
        JournalTrackable(id: "allergies", label: String(localized: "Allergies"), category: .sante, emoji: "🤧"),
        JournalTrackable(id: "cold_congestion", label: "Rhume / congestion", category: .sante, emoji: "😷"),
        JournalTrackable(id: "cramps", label: String(localized: "Crampes"), category: .sante, emoji: "⚡️"),
        JournalTrackable(
            id: "abdominal_cramps",
            label: String(localized: "Crampes abdominales"),
            category: .sante,
            emoji: "😣"
        ),
        JournalTrackable(id: "pregnant", label: String(localized: "Enceinte"), category: .sante, emoji: "🤰"),
        JournalTrackable(id: "sexual_activity", label: String(localized: "Activité sexuelle"), category: .sante, emoji: "❤️‍🔥"),

        // Médicament
        JournalTrackable(id: "medication", label: String(localized: "Médicament"), category: .medicament, emoji: "💊"),
        JournalTrackable(id: "antibiotic", label: String(localized: "Antibiotique"), category: .medicament, emoji: "💉"),
        JournalTrackable(id: "contraception", label: String(localized: "Contraception"), category: .medicament, emoji: "💊"),
        JournalTrackable(id: "cbd", label: "CBD", category: .medicament, emoji: "🌿"),

        // Nutrition
        JournalTrackable(id: "added_sugar", label: String(localized: "Sucre ajouté"), category: .nutrition, emoji: "🍰"),
        JournalTrackable(id: "alcohol", label: String(localized: "Alcool"), category: .nutrition, emoji: "🍷"),
        JournalTrackable(id: "meal_out", label: String(localized: "Repas hors domicile"), category: .nutrition, emoji: "🍽️"),
        JournalTrackable(
            id: "skipped_meal",
            label: String(localized: "Repas sauté"),
            category: .nutrition,
            emoji: "🚫"
        ),
        // The web's diet trackables: its keys, labels and order.
        JournalTrackable(id: "diet_low_carb", label: String(localized: "Pauvre en glucides"), category: .nutrition, emoji: "🥕", kind: .diet),
        JournalTrackable(id: "diet_keto", label: String(localized: "Cétogène"), category: .nutrition, emoji: "🥑", kind: .diet),
        JournalTrackable(id: "diet_gluten_free", label: String(localized: "Sans gluten"), category: .nutrition, emoji: "🌾", kind: .diet),
        JournalTrackable(id: "diet_dairy_free", label: String(localized: "Sans produits laitiers"), category: .nutrition, emoji: "🥛", kind: .diet),
        JournalTrackable(id: "diet_vegetarian", label: String(localized: "Végétarien"), category: .nutrition, emoji: "🥗", kind: .diet),
        JournalTrackable(id: "diet_vegan", label: String(localized: "Végétalien"), category: .nutrition, emoji: "🌱", kind: .diet),

        // Compléments
        JournalTrackable(id: "omega3", label: "Oméga-3", category: .complement, emoji: "🐟"),
        JournalTrackable(id: "creatine", label: String(localized: "Créatine"), category: .complement, emoji: "💪"),
        JournalTrackable(id: "vitamin_d", label: String(localized: "Vitamine D"), category: .complement, emoji: "☀️"),
        JournalTrackable(id: "magnesium", label: String(localized: "Magnésium"), category: .complement, emoji: "🧲"),
        JournalTrackable(id: "ashwagandha", label: String(localized: "Ashwagandha"), category: .complement, emoji: "🌿"),
        JournalTrackable(id: "multivitamin", label: String(localized: "Multivitamines"), category: .complement, emoji: "💊"),
        JournalTrackable(id: "zinc", label: String(localized: "Zinc"), category: .complement, emoji: "🔩"),
        JournalTrackable(id: "probiotic", label: String(localized: "Probiotique"), category: .complement, emoji: "🦠"),
        JournalTrackable(id: "electrolytes", label: String(localized: "Électrolytes"), category: .complement, emoji: "🧂"),
        JournalTrackable(id: "collagen", label: String(localized: "Collagène"), category: .complement, emoji: "🦴"),
        JournalTrackable(
            id: "protein_powder",
            label: String(localized: "Protéine en poudre"),
            category: .complement,
            emoji: "🥤"
        ),
        JournalTrackable(
            id: "hydration_quality",
            label: String(localized: "Bonne hydratation (ressenti)"),
            category: .complement,
            emoji: "🚰"
        ),

        // Sommeil — the seven the web files in the prior-night window. They describe the
        // night that ends this morning, so the screen groups them apart from the day.
        JournalTrackable(
            id: "late_meal",
            label: String(localized: "Repas tardif"),
            category: .sommeil,
            emoji: "🌙",
            window: .priorNight
        ),
        JournalTrackable(
            id: "device_in_bed",
            label: String(localized: "Écran au lit"),
            category: .sommeil,
            emoji: "📱",
            window: .priorNight
        ),
        JournalTrackable(
            id: "shared_bed",
            label: String(localized: "Lit partagé"),
            category: .sommeil,
            emoji: "👥",
            window: .priorNight
        ),
        JournalTrackable(
            id: "earplugs",
            label: String(localized: "Bouchons d'oreille"),
            category: .sommeil,
            emoji: "👂",
            window: .priorNight
        ),
        JournalTrackable(
            id: "sleep_mask",
            label: String(localized: "Masque de sommeil"),
            category: .sommeil,
            emoji: "😴",
            window: .priorNight
        ),
        JournalTrackable(
            id: "pet_in_room",
            label: String(localized: "Animal dans la chambre"),
            category: .sommeil,
            emoji: "🐾",
            window: .priorNight
        ),
        JournalTrackable(
            id: "melatonin",
            label: String(localized: "Mélatonine"),
            category: .sommeil,
            emoji: "🌜",
            window: .priorNight
        ),

        // Style de vie
        JournalTrackable(
            id: "intermittent_fasting",
            label: String(localized: "Jeûne intermittent"),
            category: .styleVie,
            emoji: "⏳"
        ),
        JournalTrackable(id: "sun_exposure", label: String(localized: "Exposition au soleil"), category: .styleVie, emoji: "🌞"),
        JournalTrackable(id: "massage", label: String(localized: "Massage"), category: .styleVie, emoji: "💆"),
        JournalTrackable(
            id: "mobility",
            label: String(localized: "Étirements / mobilité"),
            category: .styleVie,
            emoji: "🤸"
        ),
        JournalTrackable(id: "meditation", label: String(localized: "Méditation"), category: .styleVie, emoji: "🧘"),
        JournalTrackable(id: "easy_walk", label: String(localized: "Marche légère"), category: .styleVie, emoji: "🚶"),
        JournalTrackable(
            id: "pneumatic_recovery",
            label: String(localized: "Récupération pneumatique"),
            category: .styleVie,
            emoji: "🦵"
        ),

        // Comportement
        JournalTrackable(id: "night_work", label: String(localized: "Travail de nuit"), category: .comportement, emoji: "🌃"),

        // Bien-être — recovery practices
        JournalTrackable(id: "sauna", label: String(localized: "Sauna"), category: .bienEtre, emoji: "🔥"),
        JournalTrackable(id: "cold_shower", label: String(localized: "Douche froide"), category: .bienEtre, emoji: "🚿"),
        JournalTrackable(id: "ice_bath", label: String(localized: "Bain de glace"), category: .bienEtre, emoji: "🧊"),
        JournalTrackable(id: "cupping", label: String(localized: "Cupping"), category: .bienEtre, emoji: "⭕️"),
        JournalTrackable(id: "chiropractor", label: String(localized: "Chiropracteur"), category: .bienEtre, emoji: "🩺"),
        JournalTrackable(id: "yoga", label: String(localized: "Yoga"), category: .bienEtre, emoji: "🧘‍♀️")
    ]

    private static let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func trackable(id: String) -> JournalTrackable? {
        byId[id]
    }

    static func inCategory(_ category: JournalCategory) -> [JournalTrackable] {
        all.filter { $0.category == category }
    }

    static func inWindow(_ window: JournalDayWindow) -> [JournalTrackable] {
        all.filter { $0.window == window }
    }

    static let customEmoji = "✨"
}

/// « 45 min », « 1 h 30 », « — min » — the web's `formatDrivingMinutes`.
nonisolated enum JournalDrivingFormat {
    static func minutes(_ value: Int?) -> String {
        guard let value else { return String(localized: "— min") }
        if value < 60 { return "\(value) min" }
        let rest = value % 60
        return rest == 0 ? "\(value / 60) h" : "\(value / 60) h \(String(format: "%02d", rest))"
    }
}
