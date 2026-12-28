import ClerkKit
import ClerkKitUI
import SwiftData
import SwiftUI

/// The app's authentication gate.
///
/// Signed out it shows the welcome (`SteelWelcomePage`), the pre-account wizard, or the line that a
/// session expired; signed in, the app.
struct AuthGate<SignedIn: View>: View {
    @Environment(Clerk.self) private var clerk
    @Environment(\.modelContext) private var modelContext
    @State private var authIsPresented = false
    /// Why the sign-up is asked for, when the wizard asks for it.
    @State private var authHeadline: String?
    @State private var authSession = AuthSession.shared
    /// The wizard before an account (SHARPIT ADR-097): the profile steps and the consents, kept on the phone.
    @State private var preAccountWizard: OnboardingStore?
    /// Before sign-up the switch is the guest athlete's (`AppleHealthSource.guestUserId`).
    @State private var appleHealth = AppleHealthSource(reader: HealthKitReader(), client: SharpitClient())
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?
    var signedIn: () -> SignedIn

    var body: some View {
        Group {
            if clerk.user != nil {
                signedIn()
            } else if authSession.expiredNotice {
                SteelStopPage(
                    title: String(localized: "Ta session a expiré."), note: String(localized: "Reconnecte-toi, tout est resté en place."),
                    action: String(localized: "Se connecter"), act: { signIn() }
                )
            } else if let preAccountWizard {
                SteelFirstPage(store: preAccountWizard, appleHealth: appleHealth, tokenProvider: { throw SharpitAPIError.unauthorized }, finished: {})
            } else {
                SteelWelcomePage(start: { startWizard() }, signIn: { signIn() })
            }
        }
        .transition(.opacity)
        .sheet(isPresented: $authIsPresented) {
            SteelSignInPage(reason: authHeadline)
        }
        .task {
            // Signed out: the welcome screen is drawn at once, and plays its own entrance.
            if clerk.user == nil { launchCurtain?.markReady() }
            // A week already written and not yet kept: straight back to it, not to the welcome.
            if clerk.user == nil, preAccountWizard == nil, OnboardingDraftFile.shared.load()?.generatedWeek != nil {
                startWizard()
            }
            AuthSession.shared.bind(context: modelContext)
            if let userId = clerk.user?.id {
                AuthSession.shared.clearExpiredNotice()
                LocalAccountData.claim(userId: userId, context: modelContext)
                CrashReporting.identify(userId: userId)
            }
        }
        .onChange(of: clerk.user?.id) { previous, current in
            if let userId = current {
                // The account's own wizard takes over, from the draft.
                preAccountWizard = nil
                AuthSession.shared.clearExpiredNotice()
                LocalAccountData.claim(userId: userId, context: modelContext)
                CrashReporting.identify(userId: userId)
            } else if previous != nil {
                // Became nil — purge local data (manual sign-out or hard 401 expiry).
                LocalAccountData.erase(context: modelContext)
                CrashReporting.identify(userId: nil)
            }
        }
    }

    private func signIn() {
        authHeadline = nil
        authIsPresented = true
    }

    /// « Commencer »: the profile steps first, the account once they are answered — reopened
    /// where it was when a draft is on the phone.
    private func startWizard() {
        // The switch belongs to the guest the draft holds: a new run starts with it off.
        if OnboardingDraftFile.shared.load()?.guestToken == nil { AppleHealthSource.forgetGuestSwitch() }
        appleHealth.bind(userId: AppleHealthSource.guestUserId)
        let store = OnboardingStore(
            services: AccountGate<EmptyView>.liveOnboardingServices,
            consentsOwed: true,
            hasAccount: false,
            draftFile: .shared,
            onAccountNeeded: {
                authHeadline = String(localized: "Crée ton compte pour garder ta semaine et brancher tes appareils.")
                authIsPresented = true
            },
            onExit: { leaveWizard() },
            tokenProvider: { throw SharpitAPIError.unauthorized }
        )
        Task { @MainActor in
            await Task.yield()
            SharpitMotion.run {
                preAccountWizard = store
            }
        }
    }

    private func leaveWizard() {
        Task { @MainActor in
            await Task.yield()
            SharpitMotion.run {
                preAccountWizard = nil
            }
        }
    }
}
