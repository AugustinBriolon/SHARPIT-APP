import SwiftUI

/// The next-morning check (web ADR-181): a zone that hurt after yesterday's session, asked again
/// once the night has passed. The push carries what the sheet shows — the zone, yesterday's
/// session, last evening's reading — so a tap opens it at once, without a read.
nonisolated struct MorningZoneCheck: Codable, Equatable, Sendable, Identifiable {
    let noteId: String
    /// Yesterday's last session: the answer is filed under it, as a post-session one.
    let activityId: String
    let zoneTitle: String
    /// « ta course seuil », as the pushes name it.
    let sessionName: String
    /// Last evening's reading, 0–10: the morning is read against it.
    let eveningSeverity: Int

    var id: String { "\(noteId)/\(activityId)" }

    /// The check a push carries, if any.
    static func from(userInfo: [AnyHashable: Any]) -> MorningZoneCheck? {
        guard let raw = userInfo["morningCheck"],
              JSONSerialization.isValidJSONObject(raw),
              let data = try? JSONSerialization.data(withJSONObject: raw)
        else { return nil }
        return try? JSONDecoder().decode(MorningZoneCheck.self, from: data)
    }
}

/// What the morning answer says about the night, as the server read the last two readings.
nonisolated enum MorningZoneOutcome: Equatable, Sendable {
    /// Not above last evening's, 5/10 at most: the zone is loaded progressively.
    case settled
    /// Two points or more above last evening's: the zone is protected today.
    case rose
    /// Neither: noted, nothing changes.
    case noted

    init(overnight: String?) {
        switch overnight {
        case "settled": self = .settled
        case "rose": self = .rose
        default: self = .noted
        }
    }

    var sentence: String {
        switch self {
        case .settled:
            String(localized: "La douleur est retombée pendant la nuit. Ta séance du jour reste prévue, chargée en douceur.")
        case .rose:
            String(localized: "La douleur a monté pendant la nuit. On protège la zone aujourd’hui : rien qui la charge directement.")
        case .noted:
            String(localized: "Noté. Ce point rejoint le suivi de la zone.")
        }
    }
}

/// The words of the sheet, kept out of the view so they are tested.
enum MorningZoneReadout {
    static func title(_ check: MorningZoneCheck) -> String {
        String(localized: "\(check.zoneTitle), ce matin")
    }

    static func subtitle(_ check: MorningZoneCheck) -> String {
        String(localized: "Après \(check.sessionName) d’hier")
    }

    /// Opposite the scale's name: last evening's reading before an answer, then how the morning
    /// moved from it — « Hier soir : 4 », « ↓ 1 depuis hier soir », « Comme hier soir ».
    static func overnight(evening: Int, morning: Int?) -> String {
        guard let morning else { return String(localized: "Hier soir : \(evening)") }
        let change = morning - evening
        if change == 0 { return String(localized: "Comme hier soir") }
        return change < 0
            ? String(localized: "↓ \(-change) depuis hier soir")
            : String(localized: "↑ \(change) depuis hier soir")
    }
}
