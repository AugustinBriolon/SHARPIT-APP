import Foundation

/// What the sheet that links a source says. A promise is only made where it holds: Garmin, Apple Santé and
/// the calendars are written in too, so « lecture seule » is said of Strava and Withings alone.
@MainActor
enum SteelLinkWords {
    struct Promise: Hashable {
        let symbol: String
        let text: String
    }

    static func title(_ source: ManagedSource, _ stage: SteelLinkStage) -> String {
        switch stage {
        case .ready: String(localized: "Relier \(source.name)")
        case .opening, .authorizing, .checking: String(localized: "Je relie \(source.name)")
        case .linked: String(localized: "\(source.name) est relié")
        case .failed: String(localized: "\(source.name) n’est pas relié")
        }
    }

    /// `hasHistory`: another source already brings the past Garmin does not send.
    static func note(_ source: ManagedSource, _ stage: SteelLinkStage, hasHistory: Bool) -> String? {
        switch stage {
        case .ready: source.purpose
        case .opening, .authorizing, .checking: nil
        case .linked: next(source, hasHistory: hasHistory)
        case .failed(let message): message
        }
    }

    /// The step under way: what is waited on, and by whom.
    static func step(_ source: ManagedSource, _ stage: SteelLinkStage) -> (title: String, detail: String)? {
        switch stage {
        case .opening: (String(localized: "J’ouvre la page de \(owner(source))"), String(localized: "Connexion sécurisée"))
        case .authorizing where source.oauth == nil: (String(localized: "À toi, sur l’appareil"), String(localized: "Autorise SharpIt dans la fenêtre d’iOS"))
        case .authorizing: (String(localized: "À toi, chez \(owner(source))"), String(localized: "Autorise SharpIt sur sa page"))
        case .checking: (String(localized: "Je vérifie la connexion"), String(localized: "Presque fini"))
        case .ready, .linked, .failed: nil
        }
    }

    static func promises(_ source: ManagedSource) -> [Promise] {
        let access = switch source {
        case .garmin: Promise(symbol: "arrow.left.arrow.right", text: String(localized: "Je lis tes séances et ta santé, et je peux envoyer tes séances à ta montre"))
        case .strava: Promise(symbol: "eye", text: String(localized: "Lecture seule : je ne publie rien sur Strava"))
        case .withings: Promise(symbol: "eye", text: String(localized: "Lecture seule : je ne change rien chez Withings"))
        case .google: Promise(symbol: "arrow.left.arrow.right", text: String(localized: "Je lis tes créneaux pris et j’écris tes séances"))
        case .appleHealth: Promise(symbol: "arrow.left.arrow.right", text: String(localized: "Je peux y écrire tes repas, ton poids et ta musculation"))
        case .appleCalendar: Promise(symbol: "clock", text: String(localized: "Je lis les heures prises, jamais les titres, et j’écris tes séances"))
        }
        let control = source.oauth == nil
            ? Promise(symbol: "lock", text: String(localized: "Tu choisis dans iOS ce que tu autorises"))
            : Promise(symbol: "lock", text: String(localized: "Ton mot de passe reste chez \(owner(source))"))
        return [control, access, Promise(symbol: "arrow.uturn.backward", text: String(localized: "Tu arrêtes quand tu veux, dans « Tes sources »"))]
    }

    /// Apple asks that the button before its own window only says to go on (HIG, Privacy).
    static func action(_ source: ManagedSource) -> String {
        source.oauth == nil ? String(localized: "Continuer") : String(localized: "Continuer avec \(owner(source))")
    }

    private static func owner(_ source: ManagedSource) -> String { source == .google ? "Google" : source.name }

    /// What comes now, and nothing the source will not send.
    private static func next(_ source: ManagedSource, hasHistory: Bool) -> String {
        switch source {
        case .garmin where hasHistory: String(localized: "Tes prochaines séances et tes nuits arriveront seules.")
        case .garmin: String(localized: "Tes prochaines séances et tes nuits arriveront seules. Garmin n’envoie pas le passé : pour lui, relie aussi Strava ou Apple Santé.")
        case .strava: String(localized: "Je vais chercher tes sorties. Les prochaines arriveront seules.")
        case .withings: String(localized: "Je vais chercher tes pesées. Les prochaines arriveront seules.")
        case .appleHealth: String(localized: "Je lis ton historique. La suite arrivera seule.")
        case .google, .appleCalendar: String(localized: "Je place tes séances autour de tes créneaux pris.")
        }
    }
}
