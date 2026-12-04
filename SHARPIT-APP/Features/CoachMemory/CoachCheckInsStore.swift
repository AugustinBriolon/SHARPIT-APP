import Foundation
import Observation

/// The athlete's scheduled check-ins (SHARPIT ADR-164): read with the coach's memory, paused or
/// removed on the tap, created once the server answers.
@MainActor
@Observable
final class CoachCheckInsStore {
    private(set) var checkIns: [V1CoachCheckIn] = []
    /// Set when the server refused a creation for Pro; the form shows the Pro teaser.
    private(set) var needsPro = false

    private let client: any CoachCheckInServing
    private let tokenProvider: () async throws -> String

    init(client: any CoachCheckInServing, tokenProvider: @escaping () async throws -> String) {
        self.client = client
        self.tokenProvider = tokenProvider
    }

    func load() async {
        do {
            checkIns = try await client.checkIns(token: try await tokenProvider())
        } catch is CancellationError {
        } catch SharpitAPIError.proRequired {
            // Below Pro there is no point to read; the form says so when one is asked for.
        } catch {
            // The points already shown stay; a list left empty by a failed read is said, so it
            // is not taken for « none ».
            SharpitWriteFailures.shared.reportStaleRead(String(localized: "Tes points programmés n’ont pas pu être lus."))
        }
    }

    /// Nil when saved; the server's refusal otherwise, said under the form.
    func create(_ draft: CoachCheckInDraft) async -> String? {
        do {
            // Not tried again: the server would write a second point if the first answer was lost.
            let created = try await client.create(draft, token: try await tokenProvider())
            checkIns.append(created)
            return nil
        } catch SharpitAPIError.proRequired {
            needsPro = true
            return String(localized: "Les points de suivi font partie de SharpIt Pro.")
        } catch {
            return SharpitErrorGuidance.message(for: error, subject: String(localized: "Ce point"))
        }
    }

    func setActive(_ checkIn: V1CoachCheckIn, _ active: Bool) async {
        guard let index = checkIns.firstIndex(where: { $0.id == checkIn.id }) else { return }
        checkIns[index].active = active
        do {
            try await client.setActive(id: checkIn.id, active: active, token: try await tokenProvider())
        } catch {
            // Found again: the list may have changed while the write was tried, and the place
            // read before it would then name another point, or none.
            if let current = checkIns.firstIndex(where: { $0.id == checkIn.id }) {
                checkIns[current].active = !active
            }
            SharpitWriteFailures.shared.report(String(localized: "Ce point n’a pas pu être modifié."))
        }
    }

    func delete(_ checkIn: V1CoachCheckIn) async {
        let before = checkIns
        checkIns.removeAll { $0.id == checkIn.id }
        do {
            try await client.delete(id: checkIn.id, token: try await tokenProvider())
        } catch {
            checkIns = before
            SharpitWriteFailures.shared.report(String(localized: "Ce point n’a pas pu être supprimé."))
        }
    }
}

/// How a check-in reads: « Le vendredi · le matin », « Tous les jours · à midi ».
nonisolated enum CoachCheckInReadout {
    static let maximum = 5

    /// Questions to start from, so the first page is never a blank field.
    /// Each led by the emoji of what it is about (`docs/adr/0044`).
    static var ideas: [(emoji: String, text: String)] {
        [("🔋", String(localized: "Ai-je assez récupéré de ma dernière séance ?")),
         ("😴", String(localized: "Mon sommeil tient-il la charge ?")),
         ("🏁", String(localized: "Suis-je dans les temps pour ma course ?"))]
    }

    /// « Lu », « Ma », … in Monday-first order, for the day chips.
    static func dayInitial(_ weekday: Int) -> String {
        [String(localized: "Lu"), String(localized: "Ma"),
         String(localized: "Me"), String(localized: "Je"),
         String(localized: "Ve"), String(localized: "Sa"),
         String(localized: "Di")][weekday - 1]
    }

    static func dayName(_ weekday: Int) -> String {
        [String(localized: "lundi"), String(localized: "mardi"), String(localized: "mercredi"), String(localized: "jeudi"),
         String(localized: "vendredi"), String(localized: "samedi"), String(localized: "dimanche")][weekday - 1]
    }

    static func moment(_ moment: V1CoachCheckIn.Moment) -> String {
        switch moment {
        case .morning: String(localized: "le matin")
        case .midday: String(localized: "à midi")
        }
    }

    static func when(_ checkIn: V1CoachCheckIn) -> String {
        when(weekdays: checkIn.weekdays, once: checkIn.once, moment: checkIn.moment)
    }

    /// The same words for a point being written, before the server holds it.
    static func when(_ draft: CoachCheckInDraft) -> String {
        when(weekdays: draft.weekdays.sorted(), once: draft.once, moment: draft.moment)
    }

    /// « Le lundi et jeudi », « En semaine », « Tous les jours »: no day chosen is every day.
    static func days(_ weekdays: [Int]) -> String {
        if weekdays.isEmpty || weekdays.count == 7 { return String(localized: "Tous les jours") }
        if weekdays.sorted() == [1, 2, 3, 4, 5] { return String(localized: "En semaine") }
        return String(localized: "Le \(weekdays.sorted().map(dayName).formatted(.list(type: .and)))")
    }

    private static func when(weekdays: [Int], once: Bool, moment: V1CoachCheckIn.Moment) -> String {
        "\(once ? String(localized: "Une fois") : days(weekdays)) · \(self.moment(moment))"
    }
}
