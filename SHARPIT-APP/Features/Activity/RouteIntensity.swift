import Foundation

/// The route cut into stretches by how hard each was.
nonisolated enum RouteIntensity {
    struct Segment: Equatable, Sendable {
        /// 0 (easiest) and up, relative to the session itself.
        let level: Int
        let coordinates: [V1ActivityCoordinate]
    }
}
