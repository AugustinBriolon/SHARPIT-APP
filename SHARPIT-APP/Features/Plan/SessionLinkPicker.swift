import SwiftUI

private extension SessionLinkCandidate {
    static let placeholders: [SessionLinkCandidate] = (0..<3).map { index in
        SessionLinkCandidate(
            id: "skeleton-\(index)",
            title: String(localized: "Sortie longue endurance"),
            sport: "RUN",
            symbolName: "figure.run",
            dayLabel: String(localized: "Même jour"),
            durationLabel: "1 h 05"
        )
    }
}
