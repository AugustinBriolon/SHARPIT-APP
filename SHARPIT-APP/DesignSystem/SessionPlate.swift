import SwiftUI

extension SessionCardModel {
    /// « Vélo → Course » for a brick line, nil otherwise.
    var brickChain: String? {
        brickLegs.map { legs in
            legs.map { (V1ActivityType(rawValue: $0.type) ?? .other).label }.joined(separator: " → ")
        }
    }
}
