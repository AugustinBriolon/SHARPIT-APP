import Foundation

/// Draft of the Résumé « Ressenti du jour » check-in.
///
/// Stored in Application Support with
/// `FileProtectionType.completeUntilFirstUserAuthentication`, excluded from backups — never
/// UserDefaults.
/// Cleared after a successful save and on sign-out (`LocalAccountData.erase`).
nonisolated struct WellnessCheckInLocalStore: Sendable {
    struct Draft: Codable, Equatable, Sendable {
        var feeling: Int?
        var energy: Int?
        var soreness: Int?
        var stress: Int?
        var notes: String?
        var detailsExpanded: Bool?
    }

    struct Payload: Codable, Equatable, Sendable {
        var athleteId: String
        var draft: Draft?
        var draftTrainingDayId: String?
    }

    let fileURL: URL

    static let shared = WellnessCheckInLocalStore(
        fileURL: (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory)
            .appending(path: "WellnessCheckInLocal.json")
    )

    func load() -> Payload? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(Payload.self, from: data)
    }

    func draft(athleteId: String, localDate: String) -> Draft? {
        guard let payload = load(),
              payload.athleteId == athleteId,
              payload.draftTrainingDayId == localDate
        else { return nil }
        return payload.draft
    }

    func saveDraft(_ draft: Draft, athleteId: String, localDate: String) {
        var payload = load().flatMap { $0.athleteId == athleteId ? $0 : nil }
            ?? Payload(athleteId: athleteId)
        payload.draft = draft
        payload.draftTrainingDayId = localDate
        write(payload)
    }

    /// After a successful save — drop the draft.
    func clearDraft(athleteId: String) {
        guard var payload = load(), payload.athleteId == athleteId else { return }
        payload.draft = nil
        payload.draftTrainingDayId = nil
        write(payload)
    }

    /// Sign-out / account switch — wipe everything.
    func erase() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func write(_ payload: Payload) {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(payload)
            try data.write(
                to: fileURL,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
            BackupExclusion.exclude(fileURL)
        } catch {
            // Local convenience only — a failed write must never block the sheet.
        }
    }
}
