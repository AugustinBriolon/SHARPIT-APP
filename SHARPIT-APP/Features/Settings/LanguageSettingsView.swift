import SwiftUI

extension AppLanguage {
    /// Each language under its own name, as iOS lists them; the device's in the app's language.
    var displayName: String {
        switch self {
        case .system: String(localized: "Langue de l'appareil")
        case .french: "Français"
        case .english: "English"
        }
    }

    /// The pick as this launch read it, before any change on the page.
    static let chosenAtLaunch = AppLanguage.chosen

    /// Launch side: tells the profile which language the app shows, when it does not know yet.
    static func syncToProfile(client: any AthleteProfileServing, tokenProvider: () async throws -> String) async {
        publishToExtensions()
        guard let token = try? await tokenProvider(),
              let profile = try? await client.athleteProfile(token: token),
              profile.locale != current.rawValue else { return }
        var patch = AthleteProfilePatch()
        patch.set(.locale, string: current.rawValue)
        _ = try? await client.patchAthleteProfile(patch, token: token)
    }
}
