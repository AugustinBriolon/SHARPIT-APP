import SwiftUI

/// « Météo prévue »: what the forecast asks of a session still to do, one line per advisory — a
/// glyph, what to do, why. Ink only: the advice is the content, not a status. Absent when the
/// forecast asks nothing (`docs/adr/0041`).
struct SessionConditionsSection: View {
    let advisories: [V1SessionAdvisory]
    var weather: V1SessionWeather?

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            Text("Météo prévue")
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            if let weather, !SessionWeatherReadout.figures(weather).isEmpty {
                figures(SessionWeatherReadout.figures(weather))
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(advisories.enumerated()), id: \.element) { index, advisory in
                    if index > 0 { CliniqueDivider() }
                    line(advisory)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The window's figures side by side between hairlines, as the session's own.
    private func figures(_ figures: [SessionWeatherReadout.Figure]) -> some View {
        VStack(spacing: 0) {
            CliniqueDivider()
            HStack(spacing: 0) {
                ForEach(Array(figures.enumerated()), id: \.element.label) { index, figure in
                    if index > 0 {
                        Rectangle().fill(SharpitColor.divider).frame(width: 1, height: 34)
                    }
                    VStack(spacing: 4) {
                        Label(figure.label, systemImage: figure.symbol)
                            .labelStyle(.titleAndIcon)
                            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
                            .foregroundStyle(SharpitColor.slate)
                            .lineLimit(1)
                        Text(figure.value)
                            .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body, digits: true))
                            .foregroundStyle(SharpitColor.foreground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                }
            }
            CliniqueDivider()
        }
    }

    private func line(_ advisory: V1SessionAdvisory) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
            Image(systemName: advisory.symbolName)
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(advisory.headline)
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                Text(advisory.rationale)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, SharpitSpacing.sm)
        .accessibilityElement(children: .combine)
    }
}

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

    var symbolName: String {
        switch self {
        case .reduceIntensity: "gauge.with.dots.needle.33percent"
        case .shiftEarlier: "sunrise"
        case .hydration: "drop"
        case .indoorAlternative: "house"
        case .recoveryDemand: "bed.double"
        case .rainRisk: "cloud.rain"
        case .coldRisk: "thermometer.snowflake"
        }
    }
}

/// The forecast's figures as the drawer reads them: the temperature over the window, the chance of
/// rain and what falls, the wind — each only when the server read it.
nonisolated enum SessionWeatherReadout {
    struct Figure: Hashable {
        let label: String
        let value: String
        let symbol: String
    }

    static func figures(_ weather: V1SessionWeather) -> [Figure] {
        var figures: [Figure] = []
        if let temperature = temperature(weather) {
            figures.append(Figure(label: String(localized: "Temp."), value: temperature, symbol: "thermometer.medium"))
        }
        if let rain = rain(weather) {
            figures.append(Figure(label: String(localized: "Pluie"), value: rain, symbol: "cloud.rain"))
        }
        if let wind = weather.maxWindMps, wind >= 1, let kmh = Int(exactly: (wind * 3.6).rounded()) {
            figures.append(Figure(label: String(localized: "Vent"), value: "\(kmh) km/h", symbol: "wind"))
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
