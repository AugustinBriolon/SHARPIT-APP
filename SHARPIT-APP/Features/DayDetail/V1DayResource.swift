import Foundation
import Observation

/// A v1 resource read for one training day, which may come back empty.
nonisolated protocol V1DayResource: Decodable, Equatable, Sendable {
    var empty: V1DayEmpty? { get }
    /// Whether each day of the payload's history carried data, by training day id.
    var dataByDay: [String: Bool] { get }
}

nonisolated extension V1SleepResponse: V1DayResource {
    var dataByDay: [String: Bool] {
        Dictionary(history.map { ($0.date, $0.minutes != nil) }, uniquingKeysWith: { $1 })
    }
}

nonisolated extension V1RecoveryResponse: V1DayResource {
    var dataByDay: [String: Bool] {
        Dictionary(history.map { ($0.date, $0.hrv != nil || $0.restingHr != nil) }, uniquingKeysWith: { $1 })
    }
}

/// Effort and Adaptation carry no per-day history of their own: the picker's marks come
/// from `/api/v1/data-days` alone.
nonisolated extension V1EffortResponse: V1DayResource {
    var dataByDay: [String: Bool] { [:] }
}

nonisolated extension V1AdaptationResponse: V1DayResource {
    var dataByDay: [String: Bool] { [:] }
}
