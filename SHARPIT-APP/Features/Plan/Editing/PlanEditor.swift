import Foundation
import Observation

/// The athlete's own changes to the plan: add a session, edit it, move it, delete it.
///
/// Owned by `PlanView`, so a write outlives the drawer or the form that started it. An edit,
/// a move and a deletion show on the tap and go out behind through `SharpitRetry`; a creation
/// waits for the server, since the plan needs its id. Every write ends in `onChanged`, which
/// bumps the calendar revision: Plan reads the week again, Résumé, the reminders and the
/// iPhone calendar follow. That reload is also what puts a refused change back.
///
/// The change is on screen already, so the pages are read again once the athlete has stopped for
/// `quiet`: read after each one, six deletions asked the server for two hundred pages.
@MainActor
@Observable
final class PlanEditor {
    private let mutator: any PlannedSessionMutating
    private let tokenProvider: () async throws -> String
    private let plan: PlanStore
    /// Set by `PlanView` once the router is in its environment.
    @ObservationIgnored var onChanged: () -> Void = {}
    /// The write under way, and how many wait with it: a session moved then put back must reach the
    /// server in that order, and the plan is read again once, after the last.
    @ObservationIgnored private var last: Task<Void, Never>?
    @ObservationIgnored private var waiting = 0
    @ObservationIgnored private var pause: Task<Void, Never>?
    private let quiet: Duration

    init(
        mutator: any PlannedSessionMutating,
        tokenProvider: @escaping () async throws -> String,
        plan: PlanStore,
        quiet: Duration = .zero
    ) {
        self.quiet = quiet
        self.mutator = mutator
        self.tokenProvider = tokenProvider
        self.plan = plan
    }

    /// Adds the session and shows it once the server has it.
    /// - Returns: the session created, or throws with the server's reason.
    @discardableResult
    func create(_ draft: PlannedSessionDraft) async throws -> V1PlannedSessionItem {
        let fields = draft.creation()
        let created = try await SharpitRetry.run {
            try await mutator.createSession(fields, token: try await tokenProvider())
        }
        plan.show(created)
        onChanged()
        return created
    }

    /// Writes what changed in `draft` since `original`, shown at once.
    /// - Returns: the session as it now reads on screen, to show in its drawer.
    @discardableResult
    func save(_ draft: PlannedSessionDraft, from original: PlannedSessionDraft, of session: V1PlannedSessionItem) -> V1PlannedSessionItem {
        let fields = draft.changes(from: original)
        guard !fields.isEmpty else { return session }
        let edited = session.applying(draft)
        plan.show(edited)
        write(of: session.id, failure: Self.saveFailure) { mutator, token in
            _ = try await mutator.updateSession(id: session.id, fields: fields, token: token)
        }
        return edited
    }

    /// Moves the session to `day`, keeping everything else.
    /// - Returns: the session as it now reads on screen.
    @discardableResult
    func move(_ session: V1PlannedSessionItem, to day: Date) -> V1PlannedSessionItem {
        var draft = PlannedSessionDraft(session: session)
        let original = draft
        draft.day = Calendar.current.startOfDay(for: day)
        return save(draft, from: original, of: session)
    }

    /// Records what the athlete did with a routine. The panel shows the pick itself; the
    /// plan read again brings it back in the breakdown.
    func markRoutine(_ part: V1RoutinePart, of session: V1PlannedSessionItem, as status: V1RoutineStatus?) {
        var patch = PlannedSessionFields()
        patch.setRoutineStatus(status, for: part)
        let fields = patch
        write(of: session.id, failure: Self.saveFailure) { mutator, token in
            _ = try await mutator.updateSession(id: session.id, fields: fields, token: token)
        }
    }

    func delete(_ session: V1PlannedSessionItem) {
        plan.showRemoved(sessionId: session.id)
        write(of: session.id, failure: Self.deleteFailure) { mutator, token in
            try await mutator.deleteSession(id: session.id, token: token)
        }
    }

    /// Sends a write behind the screen: retried while the network is the problem, said in
    /// the toast if it fails for good. Either way the plan is read again.
    /// What the network stops is kept in order, and the plan stays as shown until it is sent.
    private func write(
        of sessionId: String,
        failure: String,
        _ operation: @escaping @Sendable (any PlannedSessionMutating, String) async throws -> Void
    ) {
        waiting += 1
        pause?.cancel()
        last = Task { [previous = last] in
            await previous?.value
            defer { waiting -= 1 }
            do {
                try await SharpitRetry.run(keptAs: .change("session:\(sessionId)")) {
                    try await operation(mutator, try await tokenProvider())
                }
            } catch is SharpitOutbox.Kept {
                return
            } catch let SharpitAPIError.message(reason) {
                SharpitWriteFailures.shared.report(reason)
                return onChanged()
            } catch {
                SharpitWriteFailures.shared.report(failure)
                return onChanged()
            }
            if waiting == 1 { onceQuiet() }
        }
    }

    private func onceQuiet() {
        guard quiet > .zero else { return onChanged() }
        pause = Task {
            try? await Task.sleep(for: quiet)
            if !Task.isCancelled { flush() }
        }
    }

    /// Reads the plan again now, if a change still waits for it: the app is being left.
    func flush() {
        guard pause != nil else { return }
        pause?.cancel()
        pause = nil
        onChanged()
    }

    static let saveFailure = String(localized: "La séance n’a pas pu être modifiée. Réessaie dans un instant.")
    static let deleteFailure = String(localized: "La séance n’a pas pu être supprimée. Réessaie dans un instant.")
}

extension V1PlannedSessionItem {
    /// The session as `draft` says it now reads — what Plan and the drawer show until the
    /// server's copy comes back. The breakdown is the server's to resolve, so it stays as it
    /// was, and goes when the sport changes: steps written for one sport say nothing of another.
    func applying(_ draft: PlannedSessionDraft) -> V1PlannedSessionItem {
        let sportChanged = draft.sport.rawValue != type?.uppercased()
        // Compared as written: a draft read again gets new step ids.
        let stepsChanged = draft.steps?.json != PlannedSessionDraft(session: self).steps?.json
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
        return V1PlannedSessionItem(
            id: id,
            date: draft.day,
            startTime: draft.startTime.map(PlannedSessionClock.string),
            title: title.isEmpty ? nil : title,
            type: draft.sport.rawValue,
            durationMin: draft.durationMin,
            intensity: draft.intensity?.rawValue,
            load: load,
            notes: notes,
            description: description.isEmpty ? nil : description,
            strengthPrescription: draft.isStrength ? StrengthExerciseDraft.prescription(draft.exercises) : nil,
            endurancePrescription: draft.isStrength ? nil : draft.steps.map { $0.json } ?? (sportChanged ? nil : endurancePrescription),
            goalId: goalId,
            completed: completed,
            activityId: activityId,
            activity: activity,
            // Steps the page rewrote read as the page wrote them; the server resolves the targets again.
            breakdown: stepsChanged ? draft.steps.map(\.breakdown) : sportChanged ? nil : breakdown,
            brickGroupId: brickGroupId,
            brickOrder: brickOrder,
            isKey: draft.isKey,
            // The watch keeps what was sent: a new day reads as moved until it is sent again.
            garminWorkoutId: garminWorkoutId,
            garminWorkoutScheduledDate: garminWorkoutScheduledDate,
            // A forecast holds for one day and one sport: the server reads it again after the write.
            conditions: sportChanged || !Calendar.current.isDate(draft.day, inSameDayAs: date) ? nil : conditions,
            change: change
        )
    }
}
