import SwiftUI

nonisolated enum BodySignalReadout {
    /// What is out of range comes first: it is what decided.
    static func ordered(_ signals: [V1BodySignal]) -> [V1BodySignal] {
        signals.filter { $0.status != .good } + signals.filter { $0.status == .good }
    }

    static func summary(_ signals: [V1BodySignal]) -> String {
        let off = signals.count { $0.status != .good }
        return off == 0
            ? String(localized: "Tout est dans tes repères.")
            : String(localized: "\(off) sur \(signals.count) hors de tes repères.")
    }

    static func place(_ status: V1BodySignal.Status) -> String {
        switch status {
        case .good: String(localized: "dans ton repère")
        case .low: String(localized: "trop bas")
        case .high: String(localized: "trop haut")
        }
    }

    static func spoken(_ signal: V1BodySignal) -> String {
        let place = signal.status == .good
            ? String(localized: "dans ton repère")
            : String(localized: "hors de ton repère")
        return String(localized: "\(signal.label) : \(signal.value), \(place), \(signal.reference)")
    }

    static func points(_ signal: V1BodySignal) -> [SharpitScrubPoint]? {
        let points = (signal.days ?? []).compactMap { day in
            TrainingDayId.date(day.day).map { SharpitScrubPoint(date: $0, value: day.value) }
        }
        return points.count > 1 ? points : nil
    }

    /// The range to shade; its open side reaches the furthest measure.
    static func band(_ signal: V1BodySignal) -> ClosedRange<Double>? {
        let values = (signal.days ?? []).map(\.value)
        guard signal.low != nil || signal.high != nil, let least = values.min(), let most = values.max() else { return nil }
        let low = signal.low ?? min(least, signal.high ?? least)
        return low...max(signal.high ?? most, low)
    }

    static func figure(_ value: Double, key: String?) -> String {
        switch key {
        case "SLEEP": SharpitFigureFormat.duration(minutes: value)
        case "RESTING_HR": "\(Int(value.rounded())) bpm"
        default: "\(Int(value.rounded())) ms"
        }
    }
}
