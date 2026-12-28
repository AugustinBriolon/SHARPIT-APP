import SwiftUI

private extension V1GoogleCalendar {
    static let placeholders: [V1GoogleCalendar] = (0..<3).map { index in
        V1GoogleCalendar(id: "placeholder-\(index)", summary: String(localized: "Mon agenda"), primary: index == 0, isTarget: index == 0)
    }
}
