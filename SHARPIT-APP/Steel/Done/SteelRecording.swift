import Foundation
import Observation

/// A session done, as its pages read it.
nonisolated struct SteelRecording: Equatable, Sendable {
    var detail: V1ActivityDetail
    var stream: V1ActivityStreamPayload?
    var measures: [SteelMeasure]
    var route: [V1ActivityCoordinate]
    var swim: [SwimInterval]
    /// Kilometre by kilometre, cut once; empty for a sport or a length that has none.
    var splits: [SteelSplits.Row]

    /// `legRoute` is a triathlon's course put together from its legs, when the race itself has none.
    init(detail: V1ActivityDetail, stream: V1ActivityStreamPayload?, legRoute: [V1ActivityCoordinate] = []) {
        self.detail = detail
        self.stream = stream
        measures = SteelMeasureReading.measures(of: detail, stream: stream)
        let recorded = stream?.route ?? []
        let kept = recorded.isEmpty ? detail.stream?.route ?? [] : recorded
        route = kept.isEmpty ? legRoute : kept
        swim = SwimReadout.intervals(detail.swimLengths)
        splits = SteelSplits.rows(of: detail, samples: stream?.samples ?? [])
    }

    /// What its sport is really looked at for, when the lines do not say it.
    var figures: [(value: String, name: String)] { SteelSportFigures.figures(of: detail, samples: stream?.samples ?? []) }

    var hasRoute: Bool { route.count > 8 && detail.type != .swim }
    /// Both empty when no time was spent in any; the power is only read on a bike.
    var heartZones: [V1ActivityAnalysis.Zone] { Self.lived(stream?.analysis?.hr?.zones) }
    var powerZones: [V1ActivityAnalysis.Zone] { detail.type == .bike ? Self.lived(stream?.analysis?.power?.zones) : [] }

    private static func lived(_ zones: [V1ActivityAnalysis.Zone]?) -> [V1ActivityAnalysis.Zone] {
        zones.flatMap { $0.contains { $0.seconds > 0 } ? $0 : nil } ?? []
    }

    /// The line a session opens on: the one that says its effort.
    var opening: SteelMeasure.Kind? {
        let wanted: [SteelMeasure.Kind] = switch detail.type {
        case .hike: [.climb, .heart, .pace]
        case .bike: [.power, .heart, .speed]
        case .swim: [.swimPace, .heart]
        default: [.heart, .pace, .climb]
        }
        return wanted.first { kind in measures.contains { $0.kind == kind && $0.isDrawn } }
    }
}

/// The recordings read so far, kept while the app runs: Jour, the week and a session's page share them.
@Observable
final class SteelRecordings {
    private(set) var known: [String: SteelRecording] = [:]
    private(set) var failures: [String: String] = [:]

    private let activities: any ActivityServing
    private let tokenProvider: () async throws -> String
    @ObservationIgnored private var reading: [String: Task<Void, Never>] = [:]

    init(activities: any ActivityServing, tokenProvider: @escaping () async throws -> String) {
        self.activities = activities
        self.tokenProvider = tokenProvider
    }

    /// What the iPhone kept is shown first; the server is asked behind, whatever its age.
    func read(_ id: String, isFresh: Bool = false) async {
        if known[id] != nil {
            if !isFresh { return }
        } else if let (detail, stream) = await Self.kept(id, by: activities), known[id] == nil {
            await take(detail, stream: stream)
        }
        if let running = reading[id] { return await running.value }
        let task = Task { await ask(id) }
        reading[id] = task
        await task.value
        reading[id] = nil
    }

    /// Read and decoded away from the screen.
    @concurrent
    private nonisolated static func kept(_ id: String, by activities: any ActivityServing) async -> (V1ActivityDetail, V1ActivityStreamPayload?)? {
        activities.storedActivity(id: id).map { ($0, activities.storedStream(id: id)) }
    }

    private func ask(_ id: String) async {
        do {
            let token = try await tokenProvider()
            async let recorded = try? activities.activityStream(id: id, token: token)
            let detail = try await activities.freshActivity(id: id, token: token)
            failures[id] = nil
            if known[id] == nil { await take(detail, stream: nil) }
            let stream = await recorded ?? known[id]?.stream
            await take(detail, stream: stream)
            if detail.type == .triathlon, known[id]?.route.isEmpty == true { await readLegs(of: detail, stream: stream, token: token) }
        } catch is CancellationError {
        } catch {
            guard known[id] == nil else { return }
            failures[id] = SharpitErrorGuidance.message(for: error, subject: String(localized: "Le détail de la séance"))
        }
    }

    private func readLegs(of detail: V1ActivityDetail, stream: V1ActivityStreamPayload?, token: String) async {
        guard let legs = try? await activities.multisportStreams(id: detail.id, token: token) else { return }
        let route = TriathlonCourse.tracks(legs: detail.multisportLegs, parent: stream, legStreams: legs).flatMap(\.route)
        if !route.isEmpty { known[detail.id] = SteelRecording(detail: detail, stream: stream, legRoute: route) }
    }

    /// The athlete's own change, shown before the server has it.
    func show(_ detail: V1ActivityDetail) {
        guard var recording = known[detail.id] else { return }
        if recording.detail.type == detail.type {
            // The local copies of a detail leave these out, and no answer changes them.
            let (impact, lengths) = (recording.detail.loadImpact, recording.detail.swimLengths)
            recording.detail = detail
            if detail.loadImpact == nil { recording.detail.loadImpact = impact }
            if detail.swimLengths.isEmpty { recording.detail.swimLengths = lengths }
        } else {
            recording = SteelRecording(detail: detail, stream: recording.stream)
        }
        known[detail.id] = recording
    }

    private func take(_ detail: V1ActivityDetail, stream: V1ActivityStreamPayload?) async {
        let recording = await Self.reading(detail, stream)
        if known[detail.id] != recording { known[detail.id] = recording }
    }

    /// Hundreds of samples and as many colours: off the main thread.
    @concurrent
    private nonisolated static func reading(_ detail: V1ActivityDetail, _ stream: V1ActivityStreamPayload?) async -> SteelRecording {
        SteelRecording(detail: detail, stream: stream)
    }
}
