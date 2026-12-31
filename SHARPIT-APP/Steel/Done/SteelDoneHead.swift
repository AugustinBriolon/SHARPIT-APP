import SwiftUI

/// When and where a session was.
enum SteelMomentLines {
    /// « 25 décembre 2026, de 11 h 13 à 11 h 39 », and nothing more: the place made the head heavy (the athlete, 2026-12-29).
    static func time(of detail: V1ActivityDetail) -> String {
        let day = detail.date.sharpitFormatted(.dateTime.day().month(.wide).year()), start = hour(of: detail.date)
        guard let seconds = detail.duration, seconds > 0 else { return "\(day), \(start)" }
        return String(localized: "\(day), de \(start) à \(hour(of: detail.date.addingTimeInterval(seconds)))")
    }

    /// « 18 h 31 ».
    static func hour(of date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
    }
}

/// A session's sign, and beside it its sport and its name.
struct SteelSignedHead<Names: View>: View {
    let symbol: String
    let ink: SteelInk
    @ViewBuilder let names: Names

    var body: some View {
        SteelBeside(spacing: 14) {
            // The three rings of a triathlon are the app's own sign: asked of the system, the disc stood empty.
            Image(sharpitSymbol: symbol).font(.system(size: 23, weight: .semibold)).foregroundStyle(ink.color)
                .frame(width: 52, height: 52).background(ink.color.opacity(0.14), in: .circle).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) { names }
        }
    }
}

/// The sport in its hue. With a third of ink, a hue is read as text on both grounds.
struct SteelSportName: View {
    let name: String
    let ink: SteelInk

    var body: some View {
        Text(name).font(SteelType.row).foregroundStyle(ink.color.mix(with: SharpitColor.foreground, by: 0.35))
    }
}
