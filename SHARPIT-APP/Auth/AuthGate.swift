import ClerkKit
import ClerkKitUI
import SwiftData
import SwiftUI

/// The app's authentication gate.
///
/// Signed out it shows the welcome (`SignInWelcome`), the pre-account wizard, or the line that a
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
    /// True when the welcome → wizard push is forward; false when the back chevron pops it.
    @State private var wizardEntryForward = true
    /// Before sign-up the switch is the guest athlete's (`AppleHealthSource.guestUserId`).
    @State private var appleHealth = AppleHealthSource(reader: HealthKitReader(), client: SharpitClient())
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?
    #if DEBUG
    @AppStorage(SteelPreview.key) private var showsSteel = SteelPreview.isOnAtFirst
    #endif
    var signedIn: () -> SignedIn

    #if DEBUG
    /// The steel pages of someone signed out; nil leaves the shipped ones.
    private var steelStart: AnyView? {
        guard showsSteel, clerk.user == nil else { return nil }
        if authSession.expiredNotice {
            return AnyView(SteelStopPage(
                title: String(localized: "Ta session a expiré."), note: String(localized: "Reconnecte-toi, tout est resté en place."),
                action: String(localized: "Se connecter"), act: { signIn() }
            ))
        }
        if let preAccountWizard {
            return AnyView(SteelFirstPage(store: preAccountWizard, appleHealth: appleHealth, tokenProvider: { throw SharpitAPIError.unauthorized }, finished: {}))
        }
        return AnyView(SteelWelcomePage(start: { startWizard() }, signIn: { signIn() }))
    }
    #endif

    @ViewBuilder
    private var drawer: some View {
        #if DEBUG
        if showsSteel { SteelSignInPage(reason: authHeadline) } else { SharpitAuthDrawer(headline: authHeadline) }
        #else
        SharpitAuthDrawer(headline: authHeadline)
        #endif
    }

    var body: some View {
        Group {
            #if DEBUG
            if let steelStart { steelStart.transition(.opacity) } else { shipped }
            #else
            shipped
            #endif
        }
        .sheet(isPresented: $authIsPresented) {
            drawer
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

    @ViewBuilder
    private var shipped: some View {
        if clerk.user != nil {
            signedIn()
        } else if authSession.expiredNotice {
            SessionExpiredSignIn(onSignIn: { signIn() })
                .sharpitRegularColumn()
        } else if let preAccountWizard {
            OnboardingView(
                store: preAccountWizard,
                appleHealth: appleHealth,
                tokenProvider: { throw SharpitAPIError.unauthorized },
                onFinished: {}
            )
            .transition(OnboardingStepSlide(direction: { wizardEntryForward }))
        } else {
            SignInWelcome(
                onStart: { startWizard() },
                onSignIn: { signIn() }
            )
            .sharpitRegularColumn()
            .transition(OnboardingStepSlide(direction: { wizardEntryForward }))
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
        wizardEntryForward = true
        Task { @MainActor in
            await Task.yield()
            SharpitMotion.run {
                preAccountWizard = store
            }
        }
    }

    private func leaveWizard() {
        // Rebind the wizard's transition to pop before removing it (same bake as step slides).
        wizardEntryForward = false
        Task { @MainActor in
            await Task.yield()
            SharpitMotion.run {
                preAccountWizard = nil
            }
        }
    }
}

/// Hard session expiry — one line, no alert, no status codes.
private struct SessionExpiredSignIn: View {
    var onSignIn: () -> Void

    var body: some View {
        VStack(spacing: SharpitSpacing.lg) {
            Spacer()
            Text("Ta session a expiré, reconnecte-toi.")
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .multilineTextAlignment(.center)
                .padding(.horizontal, SharpitSpacing.pageInset)
            Button("Se connecter", action: onSignIn)
                .buttonStyle(CliniqueButtonStyle(kind: .primary))
                .fixedSize()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SharpitColor.card.ignoresSafeArea())
    }
}

// MARK: – Welcome

/// The signed-out welcome, in Clinique and built like the paywall: one white sheet under the
/// brand's wash, the mark and the name, the landing's headline, what SharpIt does rising in a loop
/// (`ProPerkConveyor`), and the two ways in docked at the foot.
private struct SignInWelcome: View {
    var onStart: () -> Void
    var onSignIn: () -> Void

    /// The landing's promise first, then what the wizard is about to ask for.
    private let promises = [
        ProPerkLine(id: "plan", symbol: "flag.checkered", pillar: .coach, sentence: String(localized: "Un plan construit vers ta course")),
        ProPerkLine(id: "morning", symbol: "sunrise", pillar: .sleep, sentence: String(localized: "Une décision chaque matin : la séance tient ou s'allège")),
        ProPerkLine(id: "repair", symbol: "arrow.triangle.2.circlepath", pillar: .recovery, sentence: String(localized: "Une séance ratée, le plan se recale")),
        ProPerkLine(id: "reasons", symbol: "checkmark.shield", pillar: .coach, sentence: String(localized: "Des raisons, pas des ordres")),
        ProPerkLine(id: "body", symbol: "figure.stand", pillar: .nutrition, sentence: String(localized: "Une douleur ou une zone fragile : le plan en tient compte")),
        ProPerkLine(id: "sources", symbol: "applewatch", pillar: .sleep, sentence: String(localized: "Ta montre et Apple Santé, lues pour toi")),
    ]

    /// The page composes itself once: the mark, the name, then the lines.
    @State private var hasAppeared = false
    /// The wash breathes while the page waits; still under Reduce Motion.
    @State private var washIsFull = true
    /// The mark is the splash's on a cold launch: this one shows as that one lands on it.
    @State private var arrivedUnderSplash = false
    @State private var markIsShown = false
    /// It turns slowly while the page waits; still under Reduce Motion.
    @State private var markTurns = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(LaunchCurtain.self) private var launchCurtain: LaunchCurtain?

    /// The mark, the name and the landing's headline.
    private var heading: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "circle.hexagonpath.fill")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(SharpitColor.brandMarkGradient)
                .rotationEffect(.degrees(markTurns ? 360 : 0))
                .launchMarkLanding()
                .opacity(markIsShown ? 1 : 0)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "SharpIt")
                    .font(SharpitTypography.system(size: 34, weight: .semibold, relativeTo: .largeTitle))
                    .tracking(-0.7)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                Text("Ton plan adaptatif. Un empêchement, il se recale.")
                    .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                    .foregroundStyle(SharpitColor.slate)
            }
            .revealed(hasAppeared, index: 1)
        }
    }

    /// The lines take what is left between the headline and the buttons. At the accessibility
    /// sizes they are a plain list, which scrolls.
    @ViewBuilder
    private var page: some View {
        if typeSize.isAccessibilitySize {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    heading
                    ProPerkConveyor(perks: promises).revealed(hasAppeared, index: 2)
                }
                .padding(.horizontal, 24)
                .padding(.top, 48)
                .padding(.bottom, SharpitSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: 20) {
                heading
                ProPerkConveyor(perks: promises, fillsHeight: true)
                    .revealed(hasAppeared, index: 2)
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    var body: some View {
        page
            .safeAreaInset(edge: .bottom) {
                // Two words to start, no container: the welcome's actions stand on the sheet.
                SharpitBareActions {
                    Button(action: onStart) {
                        Text("Commencer").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                    Button("J'ai déjà un compte", action: onSignIn)
                        .buttonStyle(CliniqueButtonStyle(kind: .plain))
                }
                .revealed(hasAppeared, index: SharpitMotion.maxStaggeredItems)
            }
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    SharpitColor.card
                    LinearGradient(colors: [CliniqueWash.good.color, SharpitColor.card], startPoint: .top, endPoint: .bottom)
                        .frame(height: 360)
                        .opacity(washIsFull ? 1 : 0.55)
                }
                .ignoresSafeArea()
            }
            // Under the launch splash nothing would be seen: the page composes itself on the hand-over.
            .task(id: launchCurtain?.isHandedOver ?? true) {
                if launchCurtain?.isUp == true { arrivedUnderSplash = true }
                guard launchCurtain?.isHandedOver ?? true, !hasAppeared else { return }
                withAnimation(arrivedUnderSplash ? nil : SharpitMotion.arrival) { markIsShown = true }
                hasAppeared = true
                if !reduceMotion, !SharpitPower.shared.isLow {
                    withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) { washIsFull = false }
                    // One turn in 40 s: slow enough to be noticed only by someone looking at it.
                    withAnimation(.linear(duration: 40).repeatForever(autoreverses: false)) { markTurns = true }
                }
            }
    }
}
