import Foundation
import UserNotifications

/// Local check-in reminders (hydratation / humeur / caféine) — on-device like session reminders.
/// Callers: RootView, SettingsPages, the silent push, JournalStore. API: notificationPrefs.dayCheckIns.
struct DayCheckInReminder: Equatable {
    enum Kind: String, CaseIterable {
        case hydration, mood, caffeine
    }

    let kind: Kind
    let hour: Int
    let minute: Int
    let title: String
    let body: String

    /// Whether the day's entry already holds what this reminder asks for.
    func isLogged(in entry: V1DayJournalEntry) -> Bool {
        switch kind {
        case .hydration: (entry.hydrationMl ?? 0) > 0
        case .mood: entry.moodLabel != nil
        case .caffeine: (entry.caffeineMg ?? 0) > 0 || entry.caffeineMinute != nil
        }
    }
}

/// One reminder placed on one day.
struct ScheduledDayCheckIn: Equatable {
    let id: String
    let fireDate: Date
    let reminder: DayCheckInReminder
}

/// Which check-ins ring and when — pure, so the rules are tested. Placed day by day rather than
/// repeated blindly: today's are skipped once its entry holds the answer, and the week ahead stops
/// ringing if the app is left for a week.
enum DayCheckInReminderPlanner {
    static let identifierPrefix = "day-checkin-"
    /// Days placed ahead, today included: 21 of the 64 notifications iOS keeps pending.
    static let horizonDays = 7

    static let slots: [DayCheckInReminder] = [
        DayCheckInReminder(
            kind: .hydration,
            hour: 10, minute: 0,
            title: String(localized: "Combien d’eau ce matin ?"),
            body: String(localized: "Note-la dans ton journal, ça prend deux secondes.")
        ),
        DayCheckInReminder(
            kind: .mood,
            hour: 14, minute: 0,
            title: String(localized: "Comment tu te sens ?"),
            body: String(localized: "Un mot dans ton journal, et je lis mieux ta journée.")
        ),
        DayCheckInReminder(
            kind: .caffeine,
            hour: 16, minute: 0,
            title: String(localized: "Un café cet après-midi ?"),
            body: String(localized: "Note ta dernière caféine : elle pèse sur ta nuit.")
        ),
    ]

    static func identifier(_ kind: DayCheckInReminder.Kind, dayId: String) -> String {
        "\(identifierPrefix)\(kind.rawValue)-\(dayId)"
    }

    /// The check-ins to place from `now` on: still ahead, and on today only those its entry lacks.
    static func reminders(
        now: Date,
        today entry: V1DayJournalEntry?,
        calendar: Calendar = .current
    ) -> [ScheduledDayCheckIn] {
        let start = calendar.startOfDay(for: now)
        let todayId = TrainingDayId.today(in: calendar, now: now)
        return (0..<horizonDays).flatMap { offset -> [ScheduledDayCheckIn] in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return [] }
            let dayId = TrainingDayId.today(in: calendar, now: day)
            return slots.compactMap { slot in
                guard let fire = calendar.date(bySettingHour: slot.hour, minute: slot.minute, second: 0, of: day),
                      fire > now
                else { return nil }
                if dayId == todayId, entry?.trainingDayId == todayId, let entry, slot.isLogged(in: entry) {
                    return nil
                }
                return ScheduledDayCheckIn(id: identifier(slot.kind, dayId: dayId), fireDate: fire, reminder: slot)
            }
        }
    }
}

@MainActor
final class DayCheckInReminderScheduler {
    static let shared = DayCheckInReminderScheduler()

    private let center = UNUserNotificationCenter.current()

    /// Reads the athlete's switch and today's entry, then places the week's check-ins. A failed
    /// read keeps what is scheduled.
    func refresh(
        isEnabledOnPhone: Bool,
        profiles: any AthleteProfileServing,
        journal: any JournalServing = JournalClient(),
        tokenProvider: () async throws -> String,
        now: Date = .now
    ) async {
        guard isEnabledOnPhone else {
            await clear()
            return
        }
        do {
            let token = try await tokenProvider()
            let wanted = try await profiles.athleteProfile(token: token).notificationPrefs?.dayCheckIns ?? true
            guard wanted else {
                await clear()
                return
            }
            // Without today's entry every slot still rings: better asked twice than never.
            let today = try? await journal.dayJournal(trainingDayId: TrainingDayId.today(now: now), token: token)
            await schedule(DayCheckInReminderPlanner.reminders(now: now, today: today))
        } catch {
            // Offline: keep what is already scheduled.
        }
    }

    /// Today's check-ins the entry just answered stop ringing.
    func cancelLogged(in entry: V1DayJournalEntry) {
        let ids = DayCheckInReminderPlanner.slots
            .filter { $0.isLogged(in: entry) }
            .map { DayCheckInReminderPlanner.identifier($0.kind, dayId: entry.trainingDayId) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func clear() async {
        center.removePendingNotificationRequests(withIdentifiers: await pendingIdentifiers())
    }

    private func schedule(_ reminders: [ScheduledDayCheckIn]) async {
        await clear()
        for scheduled in reminders {
            let content = UNMutableNotificationContent()
            content.title = scheduled.reminder.title
            content.body = scheduled.reminder.body
            content.sound = .default
            content.threadIdentifier = "day-checkin"
            content.userInfo = ["url": "/journal"]
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: scheduled.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(
                UNNotificationRequest(identifier: scheduled.id, content: content, trigger: trigger)
            )
        }
    }

    private func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(DayCheckInReminderPlanner.identifierPrefix) }
    }
}
