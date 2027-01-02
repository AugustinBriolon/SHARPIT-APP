import Foundation

enum ShellDestination: String, CaseIterable, Sendable {
    case plan
    case coach
    case activity
    case body

    var title: String {
        switch self {
        case .plan: String(localized: "Plan")
        case .coach: String(localized: "Coach")
        case .activity: String(localized: "Activité")
        case .body: String(localized: "Santé")
        }
    }

    var systemImage: String {
        switch self {
        case .plan: "calendar"
        case .coach: "bubble.left"
        case .activity: "figure.run"
        case .body: "heart"
        }
    }
}
