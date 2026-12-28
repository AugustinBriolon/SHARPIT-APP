import SwiftUI

private extension V1PlannedSessionStep {
    var spokenLabel: String {
        let guide = target == nil ? guideCeiling.map { String(localized: "repère \($0)") } : nil
        let feel = target == nil ? guideFeel : nil
        return [label, detail, target, guide, feel, notes].compactMap { $0 }.joined(separator: ", ")
    }
}
