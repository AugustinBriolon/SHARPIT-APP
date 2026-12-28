import Foundation

/// What the athlete answered before having an account (SHARPIT ADR-097): the profile steps,
/// identity to injuries. Once an account exists the wizard replays it through the writes each
/// step would have made, then deletes it.
nonisolated struct OnboardingDraft: Codable, Equatable, Sendable {
    /// The step reached, so a relaunch before sign-up reopens it.
    var step: OnboardingStep = OnboardingStep.order[0]
    /// The steps left whose write the account will replay, in the path's order.
    var answered: Set<OnboardingStep> = []
    var identity = OnboardingIdentityDraft()
    var sports: [String] = []
    /// « Où tu en es », per endurance sport (ADR-218); nil in drafts written before the step.
    var practice: [String: OnboardingPractice]? = nil
    var availability = V1TrainingAvailability()
    var intention = OnboardingIntentionDraft()
    var injuries: [OnboardingInjuryDraft] = []
    /// Optional so a draft saved before health grounds still decodes.
    var healthGrounds: [HealthGroundInput]? = nil
    /// The consents chosen before sign-up, sent once the account exists. Optional for older drafts.
    var consents: OnboardingConsents? = nil
    /// What the account's writes already put on the server, kept so a wizard reopened after a
    /// quit sends nothing twice. Absent from a draft written before sign-up.
    var createdGoalId: String? = nil
    var sentIntention: OnboardingIntentionDraft? = nil
    var writtenInjuries: [OnboardingInjuryDraft]? = nil
    /// The server's id of each, by body part: an answer corrected takes the first one away.
    var writtenNoteIds: [String: String]? = nil
    var sentHealthGrounds: Bool? = nil
    /// The guest athlete the answers were written to before sign-up (`docs/adr/0061`); the
    /// gate hands it to the account, then removes it from here.
    var guestToken: String? = nil
    /// True once the account took the guest's profile: what is noted as sent above is on it.
    var guestClaimed: Bool? = nil
    /// The week the coach wrote for the guest and the athlete chose to keep: added to the plan
    /// once the account exists.
    var keptWeek: OnboardingKeptWeek? = nil
    /// The week the coach wrote for these answers, not yet left: a relaunch shows it again
    /// instead of asking the coach a second time.
    var generatedWeek: OnboardingKeptWeek? = nil
    /// True once the week's page was left before sign-up, kept or not: it is not asked twice.
    var weekDecided: Bool? = nil

    /// The account could not take the guest: nothing noted as sent is on this account, so the
    /// answers are replayed whole. The week stays — it was written from these same answers, and
    /// the athlete has seen it — with what was decided about it.
    mutating func forgetGuest() {
        guestToken = nil
        guestClaimed = nil
        createdGoalId = nil
        sentIntention = nil
        writtenInjuries = nil
        writtenNoteIds = nil
        sentHealthGrounds = nil
    }
}

nonisolated struct OnboardingKeptWeek: Codable, Equatable, Sendable {
    var summary: String
    var sessions: [V1GeneratedSession]
    /// What the safety check rejected, said again with the week. Absent from older drafts.
    var setAside: [OnboardingSetAsideSession]? = nil
}

nonisolated struct OnboardingSetAsideSession: Codable, Equatable, Sendable {
    var session: V1GeneratedSession
    var reason: String?
}

/// The draft on disk: Application Support, protected until first unlock and out of device
/// backups (`docs/adr/0017`) — the injuries are health data. `shared` is the one written before
/// sign-up, when there is no account to key it by; `account(_:)` is an account's own, kept until
/// its wizard is finished, so a quit mid-way loses no answer and another account never reads it.
nonisolated struct OnboardingDraftFile: Sendable {
    let fileURL: URL

    static let shared = OnboardingDraftFile(
        fileURL: (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appending(path: "OnboardingDraft.json")
    )

    static func account(_ userId: String) -> OnboardingDraftFile {
        OnboardingDraftFile(
            fileURL: shared.fileURL.deletingLastPathComponent().appending(path: "OnboardingDraft-\(userId).json")
        )
    }

    /// Every account's draft, gone with the rest of the account's data on this iPhone.
    static func eraseAccountDrafts() {
        let folder = shared.fileURL.deletingLastPathComponent()
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("OnboardingDraft-") {
            try? FileManager.default.removeItem(at: file)
        }
    }

    func load() -> OnboardingDraft? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(OnboardingDraft.self, from: data)
    }

    func save(_ draft: OnboardingDraft) {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(draft).write(
                to: fileURL,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
            // An atomic write replaces the file and drops the flag.
            BackupExclusion.exclude(fileURL)
        } catch {
            // A convenience: a failed write only means a relaunch starts the wizard over.
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}
