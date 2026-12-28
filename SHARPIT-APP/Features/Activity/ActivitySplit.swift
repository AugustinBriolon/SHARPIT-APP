import MapKit
import SwiftUI
import Charts

extension V1ActivityType {
    /// Per-kilometre splits read one sport's pace; a triathlon's legs are read by leg instead.
    nonisolated var supportsSplits: Bool {
        switch self {
        case .run, .bike, .hike:
            true
        case .swim, .strength, .triathlon, .other:
            false
        }
    }

    /// Metres per split: a ride is read every 5 km.
    nonisolated var splitDistance: Double { self == .bike ? 5_000 : 1_000 }

    /// The sports the coach can read on request — the server answers 422 for the others.
    var supportsCoachAnalysis: Bool {
        switch self {
        case .run, .bike, .swim, .triathlon, .strength:
            true
        case .hike, .other:
            false
        }
    }
}

nonisolated struct ActivitySplit: Identifiable, Equatable {
    let id: Int
    let distanceLabel: String
    let paceSeconds: Double
    let variation: Double
    let heartRate: Double?
    let elevationGain: Double
    let progress: Double

    static func make(
        samples: [V1ActivityStreamSample],
        totalDuration: Double?,
        segmentDistance: Double
    ) -> [ActivitySplit] {
        guard samples.count > 1 else { return [] }
        let ordered = samples.sorted { $0.d < $1.d }
        guard let totalDistance = ordered.last?.d, totalDistance >= 500 else { return [] }
        let overallPace = totalDuration.map { $0 / totalDistance * 1_000 }
            ?? duration(for: ordered.last!, after: ordered.first!) / totalDistance * 1_000
        guard overallPace > 0 else { return [] }

        let segmentCount = Int(ceil(totalDistance / segmentDistance))
        return (0..<segmentCount).compactMap { index in
            let startDistance = Double(index) * segmentDistance
            let endDistance = min(Double(index + 1) * segmentDistance, totalDistance)
            guard
                let start = sample(at: startDistance, in: ordered),
                let end = sample(at: endDistance, in: ordered),
                end.d > start.d,
                end.t > start.t
            else { return nil }

            let distance = end.d - start.d
            let pace = (end.t - start.t) / distance * 1_000
            let points = ordered.filter { $0.d >= start.d && $0.d <= end.d }
            let heartRates = points.compactMap(\.hr)
            let elevationGain = zip(points, points.dropFirst())
                .reduce(0) { result, pair in result + max(0, (pair.1.alt ?? pair.0.alt ?? 0) - (pair.0.alt ?? pair.1.alt ?? 0)) }

            return ActivitySplit(
                id: index,
                distanceLabel: endDistance - startDistance < segmentDistance
                    // Where the split ends, like the whole ones: « 13,8 km », not its own 3,8.
                    ? String(format: String(localized: "%.1f km"), endDistance / 1_000).replacingOccurrences(of: ".", with: AppLanguage.decimalMark)
                    : "\(Int(endDistance / 1_000)) km",
                paceSeconds: pace,
                variation: (pace / overallPace - 1) * 100,
                heartRate: heartRates.isEmpty ? nil : heartRates.reduce(0, +) / Double(heartRates.count),
                elevationGain: elevationGain,
                progress: max(0.16, min(1, overallPace / pace))
            )
        }
    }

    /// A ride reads in km/h (its 5 km segments); a run or a swim in pace per km.
    @MainActor func figure(segmentDistance: Double) -> String {
        guard segmentDistance >= 5_000, paceSeconds > 0 else { return ActivityFormat.pace(paceSeconds) }
        return "\(RaceAnalysisReadout.pace(3_600 / paceSeconds, .kmh)) km/h"
    }

    private static func sample(at distance: Double, in samples: [V1ActivityStreamSample]) -> V1ActivityStreamSample? {
        samples.min { abs($0.d - distance) < abs($1.d - distance) }
    }

    private static func duration(for end: V1ActivityStreamSample, after start: V1ActivityStreamSample) -> Double {
        max(0, end.t - start.t)
    }
}
