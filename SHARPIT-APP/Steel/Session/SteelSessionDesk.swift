import Foundation
import Observation

/// What the session pages read and write with, over the clients the shipped screens use.
@Observable
final class SteelSessionDesk {
    let editor: PlanEditor
    let sessions: any SteelPlanServing
    let activities: any ActivityServing
    let recordings: SteelRecordings
    let tokenProvider: () async throws -> String
    /// Whether a Garmin watch can take a session; read once.
    private(set) var hasGarmin = false
    /// What was sent to the watch since the page opened, by session.
    private(set) var sent: [String: String] = [:]
    private(set) var sending: String?

    private let watch: any GarminWorkoutPushing
    private let status: () async throws -> Bool

    init(
        editor: PlanEditor, sessions: any SteelPlanServing, activities: any ActivityServing,
        tokenProvider: @escaping () async throws -> String,
        watch: any GarminWorkoutPushing = GarminWorkoutClient(), hasGarmin: @escaping () async throws -> Bool
    ) {
        self.editor = editor
        self.sessions = sessions
        self.activities = activities
        self.tokenProvider = tokenProvider
        self.watch = watch
        status = hasGarmin
        recordings = SteelRecordings(activities: activities, tokenProvider: tokenProvider)
    }

    func readWatch() async {
        if let linked = try? await status() { hasGarmin = linked }
    }

    func watchState(of item: V1PlannedSessionItem) -> WatchPushState? {
        guard hasGarmin, item.completed != true, WatchPushState.canSend(type: item.type) else { return nil }
        return WatchPushState.of(
            garminWorkoutId: sent[item.id] == nil ? item.garminWorkoutId : "sent",
            scheduledDate: sent[item.id] ?? item.garminWorkoutScheduledDate, sessionDate: item.date
        )
    }

    /// What to say of it, nil when the session reached the watch and the page already says so.
    func send(_ item: V1PlannedSessionItem) async -> (message: String?, needsPro: Bool) {
        guard sending == nil else { return (nil, false) }
        sending = item.id
        defer { sending = nil }
        do {
            let receipt = try await watch.sendToWatch(
                plannedSessionId: item.id, replace: watchState(of: item) != .notSent, token: try await tokenProvider()
            )
            sent[item.id] = receipt.scheduledDate
            return (receipt.warnings.first, false)
        } catch SharpitAPIError.proRequired {
            return (nil, true)
        } catch {
            return (SessionWatchContext.failureMessage(for: error), false)
        }
    }

    /// The last session done under the same name, three months back at most.
    func last(like name: String, sport: V1ActivityType, before date: Date) async -> V1ActivityListItem? {
        guard let token = try? await tokenProvider(),
              let from = Calendar.current.date(byAdding: .day, value: -90, to: date),
              let done = try? await activities.activities(from: from, to: date, token: token) else { return nil }
        return Self.last(like: name, sport: sport, before: date, in: done)
    }

    static func last(like name: String, sport: V1ActivityType, before date: Date, in done: [V1ActivityListItem]) -> V1ActivityListItem? {
        done.filter { item in
            guard item.type == sport, item.date < date, (item.duration ?? 0) > 0, sport == .strength || (item.distanceM ?? 0) > 0 else { return false }
            let title = SteelSessionReading.titled(item.plannedSession?.title ?? item.title, sport: sport).name
            return title.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        .max { $0.date < $1.date }
    }
}
