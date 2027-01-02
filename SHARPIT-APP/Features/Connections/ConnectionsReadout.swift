import Foundation
import SwiftUI

/// The words Connexions uses for each data source, kept apart from the view so what a badge
/// says — and which tone it takes — is decided once and can be tested.
///
/// A badge, not a sentence: a status changing length ("Connecté" → "Connecté · synchronisé
/// il y a 12 min" → "Connecté · synchronisé il y a 3 h") used to reflow the whole section on
/// every tick. The recency itself still matters, but it belongs on the toast that shows while
/// a check is under way, not on a row that reads every minute of the athlete's life.
enum ConnectionsReadout {
    /// The sources linked: the OAuth ones the server reports, the iPhone's own from their switches.
    static func linkedSources(
        providerKeys: [String],
        appleHealthEnabled: Bool,
        appleCalendarLinked: Bool
    ) -> Set<ManagedSource> {
        var sources = Set(ManagedSource.allCases.filter { source in
            source.oauth.map { providerKeys.contains($0.statusKey) } ?? false
        })
        if appleHealthEnabled { sources.insert(.appleHealth) }
        if appleCalendarLinked { sources.insert(.appleCalendar) }
        return sources
    }

    /// A disconnection that failed for good: the cause when the server gave one, else the fix.
    static func disconnectFailure(_ source: DisconnectableSource, error: any Error) -> String {
        switch error as? SharpitAPIError {
        case .transport?:
            String(localized: "Hors ligne : \(source.name) reste relié")
        case .unauthorized?:
            String(localized: "Ta session a expiré. Reconnecte-toi, puis réessaie.")
        case .message(let text)?:
            text
        default:
            String(localized: "Déconnexion de \(source.name) impossible")
        }
    }
}
