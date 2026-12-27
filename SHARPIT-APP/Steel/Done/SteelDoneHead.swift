import SwiftUI

/// The course at the head of its page, from edge to edge under the bar, melting into the page.
struct SteelRouteHead: View, Animatable {
    let ground: SteelGround?
    let morph: SteelMorph
    var blend: Double
    /// How much of the route has been run, from its start.
    var run: Double
    /// Where the finger stands on the line further down.
    var finger: Double?
    @Environment(\.colorScheme) private var colorScheme

    static let height: CGFloat = 400

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(blend, run) }
        set { (blend, run) = (newValue.first, newValue.second) }
    }

    var body: some View {
        GeometryReader { proxy in
            let scale = max(1, proxy.size.width / SteelGround.headSize.width)
            ZStack {
                if let ground {
                    let picture = colorScheme == .dark ? ground.dark : ground.light
                    if let picture { Image(decorative: picture, scale: 1).resizable().frame(width: ground.size.width * scale, height: ground.size.height * scale) }
                    SteelRouteDrawing(way: ground.way, morph: morph, blend: blend, run: run, finger: finger, scale: scale)
                }
            }
            .transition(.opacity)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .frame(height: Self.height)
        .background(SharpitColor.tile)
        // The hour and the battery stay readable over the streets.
        .overlay(alignment: .top) { LinearGradient(colors: [SharpitColor.card.opacity(0.85), SharpitColor.card.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 90) }
        .mask { LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
    }
}

/// When and where it was, said without a touch.
struct SteelMomentLines: View {
    let detail: V1ActivityDetail

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            line("calendar", Self.time(of: detail))
            if let place = Self.place(of: detail) { line(V1ActivityWeather(rawValue: detail.weather).city == nil ? "thermometer.medium" : "mappin.and.ellipse", place) }
        }
        .font(SteelType.note)
        .foregroundStyle(SharpitColor.slate)
    }

    private func line(_ symbol: String, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).frame(width: 16).accessibilityHidden(true)
            Text(words).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// « Vendredi 25 décembre, de 11 h 13 à 11 h 39 ».
    static func time(of detail: V1ActivityDetail) -> String {
        let day = detail.date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).capitalizedFirst, start = hour(of: detail.date)
        guard let seconds = detail.duration, seconds > 0 else { return "\(day), \(start)" }
        return String(localized: "\(day), de \(start) à \(hour(of: detail.date.addingTimeInterval(seconds)))")
    }

    /// « Vincennes, 11 °C »; a weather noted by hand is said as it was written.
    static func place(of detail: V1ActivityDetail) -> String? {
        guard let raw = detail.weather else { return nil }
        let weather = V1ActivityWeather(rawValue: raw)
        let said = [weather.city, weather.temperature.map { "\(Int($0.rounded())) °C" }, weather.note].compactMap(\.self).filter { !$0.isEmpty }
        return said.isEmpty ? nil : said.joined(separator: ", ")
    }

    /// « 18 h 31 ».
    static func hour(of date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
    }
}
