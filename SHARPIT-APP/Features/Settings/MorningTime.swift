import ClerkKit
import SwiftData
import SwiftUI
import UIKit
import UserNotifications

// MARK: - Notifications

/// « 07:30 » on the wire, a `Date` today in the picker.
nonisolated enum MorningTime {
    static let earliest = "05:30"

    static func date(_ value: String?, calendar: Calendar = .current, now: Date = .now) -> Date {
        let parts = (value ?? earliest).split(separator: ":").compactMap { Int($0) }
        let hour = parts.first ?? 5, minute = parts.count > 1 ? parts[1] : 30
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
    }

    static func string(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 5, parts.minute ?? 30)
    }
}
