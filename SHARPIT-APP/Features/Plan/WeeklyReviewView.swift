import Charts
import Observation
import StoreKit
import SwiftUI

/// The coach's review of the week (SharpIt Pro): the latest one written, or the way to write
/// the one for the week in progress.
@MainActor
@Observable
final class WeeklyReviewStore {
    enum Phase: Equatable {
        case loading
        case empty
        case loaded(V1WeeklyReview)
        case proRequired
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    private(set) var isWriting = false
    /// Why the last « Écrire le bilan » failed, shown without losing the review on screen.
    private(set) var writeError: String?

    private let client: any WeeklyReviewServing
    private let tokenProvider: () async throws -> String

    init(client: any WeeklyReviewServing = WeeklyReviewClient(), tokenProvider: @escaping () async throws -> String) {
        self.client = client
        self.tokenProvider = tokenProvider
    }

    func load() async {
        do {
            let review = try await client.latestReview(token: try await tokenProvider())
            phase = review.map(Phase.loaded) ?? .empty
        } catch is CancellationError {
        } catch WeeklyReviewError.proRequired {
            phase = .proRequired
        } catch {
            // The review on screen stays: read again behind, it is not lost to a cut network.
            if case .loaded = phase { return }
            phase = .failed(SharpitErrorGuidance.message(for: error, subject: String(localized: "Le bilan")))
        }
    }

    /// Writes the review of the week in progress; it replaces the one on screen.
    func write() async {
        guard !isWriting else { return }
        isWriting = true
        writeError = nil
        defer { isWriting = false }
        do {
            let review = try await client.generateReview(token: try await tokenProvider())
            phase = .loaded(review)
        } catch WeeklyReviewError.proRequired {
            phase = .proRequired
        } catch SharpitAPIError.rateLimited {
            writeError = String(localized: "Tu as demandé plusieurs bilans d'affilée. Réessaie dans une heure.")
        } catch {
            writeError = SharpitErrorGuidance.message(for: error, subject: String(localized: "Le bilan"))
        }
    }
}

/// How the review words the week's frame.
nonisolated enum WeeklyReviewReadout {
    /// « Bilan du 3 au 9 novembre », the week's seven days from its Monday.
    @MainActor static func title(weekStart: String, locale: Locale = SharpitLocale.current) -> String {
        guard let start = TrainingDayId.date(weekStart),
              let end = Calendar.current.date(byAdding: .day, value: 6, to: start) else { return String(localized: "Bilan de la semaine") }
        let sameMonth = Calendar.current.component(.month, from: start) == Calendar.current.component(.month, from: end)
        let from = start.formatted((sameMonth ? Date.FormatStyle.dateTime.day() : .dateTime.day().month(.wide)).locale(locale))
        let to = end.formatted(.dateTime.day().month(.wide).locale(locale))
        return String(localized: "Bilan du \(from) au \(to)")
    }

    /// The week's sessions against its plan: the planned ones marked done when the server says
    /// so (a session done the day before still counts for its plan), else every activity.
    static func sessions(_ stats: V1WeeklyStats?) -> (done: Int, planned: Int)? {
        if let planned = stats?.sessionsPlanned, planned > 0, let completed = stats?.sessionsCompleted {
            return (completed, planned)
        }
        guard let done = stats?.sessionsDone else { return nil }
        return (done, max(stats?.sessionsPlanned ?? done, done))
    }

    /// Every planned session done.
    static func isFull(_ stats: V1WeeklyStats?) -> Bool {
        guard let (done, planned) = sessions(stats) else { return false }
        return planned > 0 && done >= planned
    }

    /// How full the week was against its plan; nil when the sessions are not counted.
    static func standing(_ stats: V1WeeklyStats?) -> (text: String, status: CliniqueStatus)? {
        guard let (done, planned) = sessions(stats), planned > 0 else { return nil }
        if isFull(stats) { return (String(localized: "Semaine pleine"), .good) }
        return Double(done) / Double(planned) >= 0.5
            ? (String(localized: "Semaine presque pleine"), .good)
            : (String(localized: "Semaine légère"), .watch)
    }

    /// The strip under the title: sessions against the plan, the volume, the load.
    static func strip(_ stats: V1WeeklyStats) -> [ReviewHeroFigure] {
        var figures: [ReviewHeroFigure] = []
        if let (done, planned) = sessions(stats) {
            figures.append(.init(caption: String(localized: "Séances"), value: "\(done)", unit: "/ \(planned)"))
        }
        if let minutes = stats.totalDurationMin, minutes > 0 {
            let whole = Int(minutes.rounded())
            figures.append(.init(caption: String(localized: "Volume"), value: duration(minutes: Double(whole)), unit: nil))
        }
        if let load = stats.totalLoad {
            figures.append(.init(caption: String(localized: "Charge"), value: "\(Int(load.rounded()))", unit: nil))
        }
        return figures
    }

    /// The sport a share names: the server sends some by key, older reviews in French words.
    static func sport(_ type: String) -> V1ActivityType? {
        if let sport = V1ActivityType(rawValue: type.uppercased()) { return sport }
        switch type.lowercased() {
        case "course": return .run
        case "vélo": return .bike
        case "natation": return .swim
        case "renfo", "musculation": return .strength
        case "randonnée": return .hike
        default: return nil
        }
    }

    static func sessions(_ count: Int) -> String {
        count <= 1 ? String(localized: "\(count) séance") : String(localized: "\(count) séances")
    }

    /// « 52 min », « 1 h 17 ».
    static func duration(minutes: Double) -> String {
        let whole = Int(minutes.rounded())
        return whole >= 60 ? "\(whole / 60) h \(String(format: "%02d", whole % 60))" : String(localized: "\(whole) min")
    }
}

/// A figure of the strip: « 5 / 6 Séances », « 9 h 10 Volume », « 412 Charge ».
struct ReviewHeroFigure: Identifiable, Equatable {
    let caption: String
    let value: String
    let unit: String?
    var id: String { caption }
}
