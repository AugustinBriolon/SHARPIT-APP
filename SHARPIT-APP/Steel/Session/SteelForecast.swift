import SwiftUI

/// What the sky holds for a session, in one quiet line; what it asks of it opens at the touch.
struct SteelForecast: View {
    /// Nil where its figures already stand above.
    let weather: V1SessionWeather?
    let advisories: [V1SessionAdvisory]
    @State private var isOpen = false

    var body: some View {
        if let line = Self.line(weather, advisories) {
            if advisories.isEmpty {
                words(line).accessibilityElement(children: .combine)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Button { withAnimation(.snappy(duration: 0.28)) { isOpen.toggle() } } label: {
                        HStack(spacing: 8) {
                            words(line)
                            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).rotationEffect(.degrees(isOpen ? 180 : 0)).accessibilityHidden(true)
                        }
                        .foregroundStyle(SharpitColor.slate)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(isOpen ? String(localized: "Ouvert") : String(localized: "Fermé"))
                    if isOpen {
                        ForEach(advisories, id: \.self) { advisory in
                            VStack(alignment: .leading, spacing: 1) {
                                if advisory.headline != line { Text(advisory.headline).font(SteelType.font(16, weight: .medium)) }
                                Text(advisory.rationale).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityElement(children: .combine)
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
    }

    private func words(_ line: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "cloud.sun").font(.system(size: 14)).accessibilityLabel("Météo prévue")
            Text(line).font(SteelType.note).multilineTextAlignment(.leading)
        }
        .foregroundStyle(SharpitColor.slate)
    }

    /// « 4–7 °C, pluie 70 %, vent 20 km/h »; without figures, the most pressing advice.
    static func line(_ weather: V1SessionWeather?, _ advisories: [V1SessionAdvisory]) -> String? {
        var parts: [String] = []
        if let weather {
            if let temperature = SessionWeatherReadout.temperature(weather) { parts.append(temperature) }
            if let chance = weather.maxPrecipitationProbabilityPct.flatMap({ Int(exactly: $0.rounded()) }), chance > 0 { parts.append(String(localized: "pluie \(chance) %")) }
            if let wind = weather.maxWindMps, wind >= 1, let speed = Int(exactly: (wind * 3.6).rounded()) { parts.append("\(String(localized: "vent")) \(speed) km/h") }
        }
        return parts.isEmpty ? advisories.first?.headline : parts.joined(separator: ", ")
    }
}
