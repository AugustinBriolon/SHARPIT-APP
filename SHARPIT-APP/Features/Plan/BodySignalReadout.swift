import SwiftUI

nonisolated enum BodySignalReadout {
    static func figure(_ value: Double, key: String?) -> String {
        switch key {
        case "SLEEP": SharpitFigureFormat.duration(minutes: value)
        case "RESTING_HR": "\(Int(value.rounded())) bpm"
        default: "\(Int(value.rounded())) ms"
        }
    }
}
