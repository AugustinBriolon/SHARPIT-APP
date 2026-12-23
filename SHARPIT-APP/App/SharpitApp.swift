import CoreSpotlight
import ClerkKit
import ClerkKitUI
import SwiftData
import SwiftUI

@main
struct SharpitApp: App {
    @UIApplicationDelegateAdaptor(SharpitAppDelegate.self) private var appDelegate
    /// Nil only when both on-disk and in-memory containers failed — the app then shows a
    /// cannot-start screen instead of crashing via `try!`.
    private let modelContainer: ModelContainer?
    @State private var linkInbox: IncomingLinkInbox
    /// One per process: a return from the background never shows the splash again.
    @State private var launchCurtain = LaunchCurtain { lift in
        // Critically damped: it settles without a bounce, quick enough not to hold Résumé back.
        SharpitMotion.run(.spring(response: 0.35, dampingFraction: 1), lift)
    }

    init() {
        // First, so a crash anywhere in launch is reported.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            CrashReporting.start()
            CrashReporting.note("app.init", category: "lifecycle")
            Task { await AppDistribution.prepare() }
        }
        Clerk.configure(publishableKey: ClerkConfiguration.publishableKey)
        SharpitTips.configure()
        modelContainer = Self.makeModelContainer()
        // One inbox for every way a page is asked for: a link, a search result, a Siri shortcut,
        // a Control Center button (`SharpitPageOpener`).
        let inbox = IncomingLinkInbox()
        _linkInbox = State(initialValue: inbox)
        SharpitPageOpener.register { inbox.receive($0) }
    }

    private static func makeModelContainer() -> ModelContainer? {
        do {
            return try SharpitPersistence.makeContainer()
        } catch {
            // Disk failure: fall back to an in-memory store so the athlete can still open the app.
            do {
                return try SharpitPersistence.makeContainer(inMemory: true)
            } catch {
                return nil
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let modelContainer {
                    launchedApp
                        .modelContainer(modelContainer)
                } else {
                    PersistenceCannotStartView()
                }
            }
            .fontDesign(.rounded)
            .toggleStyle(.sharpitSwitch) // at the root: the wizard before the account draws switches too
            .background(SharpitCanvasBackground())
            .environment(Clerk.shared)
            .environment(\.clerkTheme, .sharpit)
        }
    }

    @ViewBuilder
    private var launchedApp: some View {
        #if DEBUG
        if OnboardingDemo.isRequested {
            OnboardingDemoHost()
                .sharpitAppearance()
        } else if WeeklyReviewDemo.isRequested {
            WeeklyReviewDemoHost()
                .sharpitAppearance()
        } else if CoachDemo.isRequested {
            CoachDemoHost()
                .sharpitAppearance()
        } else if let screen = ScreenDemo.requested {
            ScreenDemoHost(screen: screen)
                .sharpitAppearance()
        } else if SteelDemo.requested == .stills {
            SteelStillsBench()
        } else if SteelDemo.requested == .figures {
            SteelFiguresBench()
        } else if let state = SteelDemo.requested {
            SteelDemoHost(state: state)
                .sharpitAppearance()
        } else if SteelGalleryDemo.isRequested {
            SteelGallery()
                .sharpitAppearance()
        } else if CliniqueGalleryDemo.isRequested {
            CliniqueGalleryHost()
                .sharpitAppearance()
        } else if DesignGalleryDemo.isRequested {
            DesignGalleryHost()
                .sharpitAppearance()
        } else {
            app
        }
        #else
        app
        #endif
    }

    private var app: some View {
        ZStack {
            SharpitCanvasBackground()
            AuthGate {
                // The legal wall, then the web's onboarding, before a new account sees the tabs.
                AccountGate {
                    RootView()
                }
            }
            SharpitLaunchSplash(curtain: launchCurtain)
                .zIndex(1)
        }
        .environment(launchCurtain)
        .task {
            // Without motion there is nothing to see through, so no floor on the wait.
            await launchCurtain.run(minimum: SharpitMotion.reduceMotion ? .zero : LaunchCurtain.minimum)
        }
        .environment(Clerk.shared)
        .environment(linkInbox)
        .environment(\.clerkTheme, .sharpit)
        // Per iPhone, never synced (Paramètres → Apparence).
        .sharpitAppearance()
        // A result tapped in the iPhone's search carries the link it was indexed under.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let link = SpotlightLink.url(from: activity.userInfo) { linkInbox.receive(link) }
        }
        .onOpenURL { url in
            linkInbox.receive(url)
            Task {
                try? await Clerk.shared.handle(url)
            }
        }
        #if DEBUG
        // Universal links do not reach a simulator build, so a scripted run names its screen
        // at launch: SHARPIT_DEBUG_OPEN_URL=https://sharpit.app/plan.
        .task {
            if let link = ProcessInfo.processInfo.environment["SHARPIT_DEBUG_OPEN_URL"].flatMap(URL.init(string:)) {
                linkInbox.receive(link)
            }
        }
        #endif
    }
}

/// Shown when SwiftData cannot open any store — prefer a clear stop over a launch crash.
private struct PersistenceCannotStartView: View {
    var body: some View {
        VStack(spacing: SharpitSpacing.md) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(SharpitColor.signalRisk)
            Text("SharpIt ne peut pas démarrer")
                .font(SharpitTypography.pageTitle)
                .foregroundStyle(SharpitColor.foreground)
            Text("Le stockage local est indisponible. Relance l’app, ou libère de l’espace sur cet appareil.")
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .multilineTextAlignment(.center)
        }
        .padding(SharpitSpacing.pageInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SharpitCanvasBackground())
        .sharpitAppearance()
    }
}
