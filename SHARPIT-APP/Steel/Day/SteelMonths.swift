import Foundation
import Observation

/// Days that come a month at a time and are kept on the iPhone, so that turning from one to the next asks nothing and
/// no part of a page comes after another (`docs/adr/0116`).
@Observable
final class SteelMonths<Day: Sendable> {
    typealias Ask = @Sendable (_ until: String?, _ token: String) async throws -> [Day]

    private(set) var days: [String: Day] = [:]
    /// Nil where the client reads its days one by one.
    @ObservationIgnored private let ask: Ask?
    @ObservationIgnored private let name: (Day) -> String
    @ObservationIgnored private let tokenProvider: () async throws -> String
    @ObservationIgnored private var askedAt: Date?
    /// The one on its way, joined rather than asked twice: the app opening and the page just touched both want it.
    @ObservationIgnored private var reading: Task<Void, Never>?

    /// Ten minutes, or the next thing written: a sync may have brought a day the watch was late with.
    private static var staleAfter: TimeInterval { 600 }
    /// Asked for again this many days before the last one known: a finger never reaches the end.
    private static var ahead: Int { 7 }

    init(name: @escaping (Day) -> String, tokenProvider: @escaping () async throws -> String, ask: Ask?) {
        (self.name, self.tokenProvider, self.ask) = (name, tokenProvider, ask)
    }

    /// What the iPhone kept, without a word to the server.
    func recall() async {
        guard let ask, days.isEmpty, let kept = await SharpitLastAnswer.recalled({ try await ask(nil, "") }), days.isEmpty else { return }
        keep(kept)
    }

    /// The month behind `day`: at most one call, none while it is known.
    func read(around day: String, force: Bool = false) async {
        guard let ask else { return }
        await recall()
        if force || askedAt.map({ $0 < DayReadCache.shared.expiredAt || Date.now.timeIntervalSince($0) > Self.staleAfter }) ?? true {
            if reading == nil { reading = Task { await readLatest(ask) } }
            await reading?.value
        }
        guard !days.isEmpty, let edge = SteelDayStore.day(day, moved: -Self.ahead), days[edge] == nil, let until = SteelDayStore.day(day, moved: Self.ahead),
              let token = try? await tokenProvider(), !Task.isCancelled, let older = try? await ask(min(until, TrainingDayId.today()), token) else { return }
        keep(older)
    }

    private func readLatest(_ ask: @escaping Ask) async {
        defer { reading = nil }
        let now = Date.now
        guard let token = try? await tokenProvider(), let read = try? await SharpitLastAnswer.keeping({ try await ask(nil, token) }) else { return }
        askedAt = now
        keep(read)
    }

    private func keep(_ read: [Day]) { days.merge(read.map { (name($0), $0) }) { $1 } }
}
