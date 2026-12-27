#if DEBUG
import SwiftUI

/// The first opening on made-up services: each page alone, or walked through from its first question.
enum SteelStartDemo {
    static func page(_ state: SteelDemo) -> AnyView? {
        switch state {
        case .welcome: AnyView(SteelWelcomeDemo())
        case .signin: AnyView(SteelSignInPage(reason: String(localized: "Un compte, et elle te suit partout.")))
        case .coded: AnyView(SteelSignInPage(flow: {
            let flow = SteelSignInFlow(step: .code(email: "toi@exemple.fr"))
            flow.code = "407"
            return flow
        }()))
        case .secret: AnyView(SteelSignInPage(flow: SteelSignInFlow(step: .password(email: "toi@exemple.fr"))))
        case .asking: AnyView(SteelFirstDemo(step: .sports))
        case .level: AnyView(SteelFirstDemo(step: .practice))
        case .aim: AnyView(SteelFirstDemo(step: .goal))
        case .you: AnyView(SteelFirstDemo(step: .identity))
        case .days: AnyView(SteelFirstDemo(step: .week))
        case .spared: AnyView(SteelFirstDemo(step: .injuries))
        case .agreed: AnyView(SteelFirstDemo(step: .privacy))
        case .linked: AnyView(SteelFirstDemo(step: .sources))
        case .written: AnyView(SteelFirstDemo(step: .firstWeek))
        case .consent: AnyView(SteelConsentPage(reason: .documents, initial: nil, client: PrivacyConsentClient(), tokenProvider: { throw SharpitAPIError.unauthorized }) { _ in })
        case .stopped: AnyView(SteelStopPage(
            title: String(localized: "Je n’arrive pas à ouvrir ton compte."), note: SharpitErrorGuidance.offline, action: String(localized: "Réessayer"), act: {},
            other: (String(localized: "Se déconnecter"), {})
        ))
        case .offer: AnyView(SteelProPage(store: ProStore(tokenProvider: { throw SharpitAPIError.unauthorized }), pretend: [
            .monthly(price: "12,99 €", first: "6,49 €"), .yearly(price: "99,99 €", perMonth: "8,33 €"),
        ]).environment(\.steelRacePlace, "Lacanau"))
        case .standing: AnyView(SteelStandingPage(store: ProStore(tokenProvider: { throw SharpitAPIError.unauthorized })))
        default: nil
        }
    }
}

private struct SteelFirstDemo: View {
    let step: OnboardingStep
    @State private var store = OnboardingDemoHost.store()

    var body: some View {
        SteelFirstPage(store: store, appleHealth: AppleHealthSource(reader: HealthKitReader(), client: SharpitClient()), tokenProvider: { "demo" }) {}
            .task {
                guard step != .sports else { return }
                store.sports = ["run", "bike", "swim", "strength"]
                store.practice = [
                    "run": OnboardingPractice(span: .overThreeYears, sessionsPerWeek: 2, continuousMin: 60),
                    "bike": OnboardingPractice(span: .underOneYear, sessionsPerWeek: 1, continuousMin: 180),
                ]
                (store.intention.discipline, store.intention.formatKey, store.intention.raceLocation) = (.triathlon, "TRI_L", "Lacanau")
                store.intention.isRaceDateSaid = true
                if step.rawValue > OnboardingStep.identity.rawValue { (store.identity.sex, store.identity.birthDate, store.identity.heightCm, store.identity.weightKg) = (.male, SteelAge.birth(atAge: 25), 185, 82) }
                if step == .injuries {
                    var knee = OnboardingInjuryDraft(bodyPart: "Genou", side: .left)
                    (knee.kind, knee.pain, knee.onset) = (.pain, 4, .weeks)
                    store.saveInjury(knee)
                }
                store.showForDemo(step)
            }
    }
}

/// The welcome with the sheet its second button opens.
private struct SteelWelcomeDemo: View {
    @State private var isSigningIn = false
    var body: some View { SteelWelcomePage(start: {}, signIn: { isSigningIn = true }).sheet(isPresented: $isSigningIn) { SteelSignInPage() } }
}
#endif
