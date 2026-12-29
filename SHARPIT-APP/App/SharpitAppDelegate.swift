import ClerkKit
import UIKit
import UserNotifications

/// Application delegate handling APNs registration callbacks and foreground notification presentation.
final class SharpitAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // Before a push can show: its buttons are drawn from the categories known when it lands.
        UNUserNotificationCenter.current().setNotificationCategories(PostSessionCheckInNotification.categories().union(MorningProposalNotification.categories()))
        // Before anything else returns: a background launch by HealthKit delivers only to
        // observers registered here. UIKit calls this on main; assumeIsolated avoids an
        // async hop that would register too late for a HK wake (APPLE-IOS-2).
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            MainActor.assumeIsolated {
                HealthUploadObserver.start()
                CrashReporting.note("health.observer.started", category: "health")
                // Also before anything else: iOS wakes the app to hand over a started « Séance du
                // jour »'s token, which the server needs to end it at the session's start.
                PlanDayLiveActivityTokens.watchSessionEnds()
            }
        }
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            PushNotificationManager.shared.didRegisterForRemoteNotifications(with: deviceToken)
        }
    }

    /// A silent push after the server synced the athlete's sources: today is read again so the
    /// widgets show what just came in, app open or not, and the reminders are placed again — a
    /// session the sync counted as done no longer rings, nor a check-in already noted.
    // On the main actor: UIKit's fetch completion handler must be called on the main thread,
    // otherwise UIKit asserts "Call must be made on main thread" while snapshotting (APPLE-IOS-7).
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        guard userInfo["refresh"] as? String == "today" else {
            completionHandler(.noData)
            return
        }
        Task { @MainActor in
            let success = await WidgetSnapshotPublisher.refreshInBackground()
            await Self.refreshReminders()
            completionHandler(success ? .newData : .failed)
        }
    }

    @MainActor private static func refreshReminders() async {
        let token: () async throws -> String = {
            guard let token = try await Clerk.shared.auth.getToken() else { throw SharpitAPIError.unauthorized }
            return token
        }
        let enabled = PushNotificationManager.shared.isEnabledByAthlete
        let profiles = AthleteProfileClient()
        await SessionReminderScheduler.shared.refresh(
            isEnabledOnPhone: enabled, profiles: profiles, plan: PlannedSessionClient(), tokenProvider: token
        )
        await DayCheckInReminderScheduler.shared.refresh(
            isEnabledOnPhone: enabled, profiles: profiles, tokenProvider: token
        )
        await WindDownReminderScheduler.shared.refresh(
            isEnabledOnPhone: enabled, profiles: profiles, tokenProvider: token
        )
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        #if DEBUG
        print("[APNs] Registration failed: \(error.localizedDescription)")
        #endif
    }

    // UserNotifications calls these on its own queue, not main: a main-actor delegate method
    // traps there (`_dispatch_assert_queue_fail`), as a local reminder firing at launch did.

    // Foreground: no system banner over the app (the athlete's call, 2026-12-17) — its title is
    // said in the app's own toast instead, quietly, and the notification stays in the centre.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let title = ForegroundNotice.line(title: notification.request.content.title, body: notification.request.content.body)
        await MainActor.run { PushNotificationManager.shared.reportForeground(title) }
        return ForegroundNotice.options
    }

    // Action when user taps on the push notification banner. The destination is stored before
    // the completion handler runs — otherwise a cold launch could finish the callback before
    // RootView sees a tap. The handler is called on the main thread: UIKit takes its app snapshot
    // when it returns, and the async form of this method called it from a background thread
    // ("Call must be made on main thread", TestFlight 1.0 202610311205).
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        nonisolated(unsafe) let finish = completionHandler
        // A post-session button answers in the background; the app is not opened.
        if let answer = PostSessionCheckInNotification.answer(forAction: response.actionIdentifier),
           let checkIn = PostSessionCheckInNotification.checkIn(from: userInfo)
        {
            Task {
                await PostSessionCheckInNotification.handle(answer: answer, to: checkIn)
                await MainActor.run { finish() }
            }
            return
        }
        if let answer = MorningProposalNotification.answer(forAction: response.actionIdentifier),
           let decision = MorningProposalNotification.decision(from: userInfo)
        {
            Task {
                await MorningProposalNotification.handle(answer, to: decision)
                await MainActor.run { finish() }
            }
            return
        }
        let destination = PushNotificationManager.destination(for: userInfo)
        Task { @MainActor in
            PushNotificationManager.shared.didReceiveNotificationResponse(destination: destination)
            finish()
        }
    }
}
