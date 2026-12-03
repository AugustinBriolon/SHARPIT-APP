import Foundation
import UserNotifications

/// The evening reminder to start winding down, the night before a planned session.
struct WindDownReminder: Equatable {
    let id: String
    let fireDate: Date
    let title: String
    let body: String
}

/// When tonight's reminder rings — pure, so the rules are tested.
///
/// Local, like the session reminders: the server says tonight's bedtime (moved earlier for an
/// early session tomorrow, `/api/v1/sleep`'s `tonight`); the phone rings at the wind-down minute
/// without a server schedule (Vercel Hobby runs a cron once a day).
enum WindDownReminderPlanner {
    static let identifierPrefix = "wind-down-"
    /// Only an evening wind-down rings: a bedtime past midnight or before the evening is left
    /// to the sleep page rather than ringing at an odd hour.
    static let earliestMinute = 19 * 60
    static let latestMinute = 23 * 60 + 45

    static func reminder(
        tonight: V1SleepTonight?,
        now: Date,
        calendar: Calendar = .current
    ) -> WindDownReminder? {
        guard let tonight, let tomorrow = tonight.tomorrow else { return nil }
        let minute = Int(tonight.windDownStartMin.rounded())
        guard (earliestMinute...latestMinute).contains(minute),
              let fire = calendar.date(
                  bySettingHour: minute / 60, minute: minute % 60, second: 0, of: calendar.startOfDay(for: now)
              ),
              fire > now
        else { return nil }
        let bedtime = SleepReadout.clock(tonight.bedtimeMin)
        let title = tomorrow.startTime.map { String(localized: "🌙 Demain : \(tomorrow.sportLabel) à \($0)") }
            ?? String(localized: "🌙 Demain : \(tomorrow.sportLabel)")
        return WindDownReminder(
            id: identifierPrefix + TrainingDayId.today(in: calendar, now: now),
            fireDate: fire,
            title: title,
            body: String(localized: "Commence à décompresser : au lit vers \(bedtime), et tu arrives en forme.")
        )
    }
}

/// Keeps tonight's wind-down reminder equal to the server's bedtime: every refresh replaces it, so
/// a session moved or a switch turned off never rings.
@MainActor
final class WindDownReminderScheduler {
    static let shared = WindDownReminderScheduler()

    private let center = UNUserNotificationCenter.current()

    /// Reads the athlete's switch and tonight's bedtime, then reschedules. A failed read keeps
    /// what is scheduled.
    func refresh(
        isEnabledOnPhone: Bool,
        profiles: any AthleteProfileServing,
        sleep: any SleepServing = SharpitClient(),
        tokenProvider: () async throws -> String,
        now: Date = .now
    ) async {
        guard isEnabledOnPhone else {
            await clear()
            return
        }
        do {
            let token = try await tokenProvider()
            let wanted = try await profiles.athleteProfile(token: token).notificationPrefs?.windDown ?? true
            guard wanted else {
                await clear()
                return
            }
            let tonight = try await sleep.sleep(trainingDayId: TrainingDayId.today(now: now), token: token).tonight
            await schedule(WindDownReminderPlanner.reminder(tonight: tonight, now: now))
        } catch {
            // Offline or signed out: leave tonight's reminder as it is.
        }
    }

    func clear() async {
        center.removePendingNotificationRequests(withIdentifiers: await pendingIdentifiers())
    }

    private func schedule(_ reminder: WindDownReminder?) async {
        await clear()
        guard let reminder else { return }
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.threadIdentifier = "wind-down"
        // Sommeil holds tonight's bedtime, which is what the reminder speaks of.
        content.userInfo = ["url": "/sleep"]
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
    }

    private func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(WindDownReminderPlanner.identifierPrefix) }
    }
}
