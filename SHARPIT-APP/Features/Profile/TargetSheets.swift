import SwiftUI
import UIKit

nonisolated enum SleepTargetFormat {
    static func date(fromMinutes minutes: Int) -> Date {
        Calendar.current.date(
            bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()
        ) ?? Date()
    }

    static func minutes(from date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// 450 → « 7 h 30 », 480 → « 8 h ».
    static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(String(format: "%02d", rest))"
    }

    /// The wake time a bedtime and a duration give, in minutes after midnight.
    static func wake(bedtime: Int, duration: Int) -> Int {
        (bedtime + duration) % (24 * 60)
    }

    /// 420 → « 07:00 ».
    static func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    /// 450 → « 7h30 », 480 → « 8 h » — for the presets.
    static func short(_ minutes: Int) -> String {
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60) h" : "\(minutes / 60)h\(String(format: "%02d", rest))"
    }
}
