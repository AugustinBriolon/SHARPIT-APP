import SwiftUI

/// How an advisory words itself — the web's copy (`presentation/planned-session`), in « tu ».
extension V1SessionAdvisory {
    var headline: String {
        switch self {
        case .reduceIntensity: String(localized: "Réduire l’intensité prévue")
        case .shiftEarlier: String(localized: "Envisager un créneau plus tôt")
        case .hydration: String(localized: "Hydratation renforcée")
        case .indoorAlternative: String(localized: "Alternative en intérieur possible")
        case .recoveryDemand: String(localized: "Récupération plus exigeante")
        case .rainRisk: String(localized: "Pluie probable sur le créneau")
        case .coldRisk: String(localized: "Froid marqué attendu")
        }
    }

    var rationale: String {
        switch self {
        case .reduceIntensity:
            String(localized: "Forte chaleur prévue pour une séance intense : vise la qualité plutôt que la charge.")
        case .shiftEarlier:
            String(localized: "Les températures montent dans la journée : un départ matinal limite le stress thermique.")
        case .hydration:
            String(localized: "Chaleur ou humidité prévues : prévois plus à boire avant et pendant la séance.")
        case .indoorAlternative:
            String(localized: "Les conditions pèseront nettement sur ta performance : le home trainer ou le tapis restent une option.")
        case .recoveryDemand:
            String(localized: "La séance demandera plus de récupération que prévu : garde de la marge les jours suivants.")
        case .rainRisk:
            String(localized: "De la pluie est attendue : sol glissant, prudence dans les virages et les descentes.")
        case .coldRisk:
            String(localized: "Températures basses attendues : échauffe-toi plus longtemps, couvre-toi et méfie-toi du verglas.")
        }
    }

    /// The advice's Apple emoji (`docs/adr/0044`): weather and the body are named, not drawn.
    var emoji: String {
        switch self {
        case .reduceIntensity: "🥵"
        case .shiftEarlier: "🌅"
        case .hydration: "💧"
        case .indoorAlternative: "🏠"
        case .recoveryDemand: "🛌"
        case .rainRisk: "☔️"
        case .coldRisk: "🥶"
        }
    }
}

/// The forecast's figures as the drawer reads them: the temperature over the window, the chance of
/// rain and what falls, the wind — each only when the server read it.
nonisolated enum SessionWeatherReadout {
    struct Figure: Hashable {
        let label: String
        let value: String
        let emoji: String
    }

    static func figures(_ weather: V1SessionWeather) -> [Figure] {
        var figures: [Figure] = []
        if let temperature = temperature(weather) {
            figures.append(Figure(label: String(localized: "Temp."), value: temperature, emoji: "🌡️"))
        }
        if let rain = rain(weather) {
            figures.append(Figure(label: String(localized: "Pluie"), value: rain, emoji: "🌧️"))
        }
        if let wind = weather.maxWindMps, wind >= 1, let kmh = Int(exactly: (wind * 3.6).rounded()) {
            figures.append(Figure(label: String(localized: "Vent"), value: "\(kmh) km/h", emoji: "💨"))
        }
        return figures
    }

    /// « 4 °C », or « 4–7 °C » when the window warms.
    static func temperature(_ weather: V1SessionWeather) -> String? {
        let low = weather.minTemperatureC.flatMap { Int(exactly: $0.rounded()) }
        let high = weather.maxTemperatureC.flatMap { Int(exactly: $0.rounded()) }
        switch (low, high) {
        case let (low?, high?) where high > low: return "\(low)–\(high) °C"
        case let (low?, _): return "\(low) °C"
        case let (nil, high?): return "\(high) °C"
        default: return nil
        }
    }

    /// « 70 % · 1,2 mm », the chance first; « 0 % » never said, nor a trace under 0,1 mm.
    static func rain(_ weather: V1SessionWeather) -> String? {
        var parts: [String] = []
        if let chance = weather.maxPrecipitationProbabilityPct.flatMap({ Int(exactly: $0.rounded()) }), chance > 0 {
            parts.append("\(chance) %")
        }
        if let total = weather.totalPrecipitationMm, total >= 0.1 {
            parts.append("\(total.formatted(.number.precision(.fractionLength(0...1)))) mm")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
