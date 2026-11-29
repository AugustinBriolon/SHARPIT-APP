import Foundation

/// What the forecast asks of a planned session — the server's `environmentContext`, resolved from
/// Open-Meteo and kept fresh by its `planned-forecast` cron (`docs/adr/0041`). The app never reads
/// weather itself.
///
/// Only the advisories that change something the athlete does are kept: the server's
/// « conditions favorables », « séance en intérieur », « prévision indisponible » and the location
/// question have nothing to act on here.
nonisolated enum V1SessionAdvisory: String, Sendable, Hashable, CaseIterable {
    case reduceIntensity = "REDUCE_INTENSITY"
    case shiftEarlier = "SHIFT_EARLIER"
    case hydration = "HYDRATION"
    case indoorAlternative = "INDOOR_ALTERNATIVE"
    case recoveryDemand = "RECOVERY_DEMAND"
    case rainRisk = "RAIN_RISK"
    case coldRisk = "COLD_RISK"
}

/// The forecast's figures over a session's window (`environmentContext.weather`), so the drawer
/// can say « 4 °C · pluie 70 % » and not only the advice drawn from them. Each nil when unread.
nonisolated struct V1SessionWeather: Decodable, Sendable, Hashable {
    var minTemperatureC: Double?
    var maxTemperatureC: Double?
    var totalPrecipitationMm: Double?
    var maxPrecipitationProbabilityPct: Double?
    var maxWindMps: Double?

    var isEmpty: Bool {
        minTemperatureC == nil && maxTemperatureC == nil && totalPrecipitationMm == nil
            && maxPrecipitationProbabilityPct == nil && maxWindMps == nil
    }
}

/// The advisories of a session's `environmentContext`, in the server's order (most pressing first),
/// and the figures they were drawn from.
nonisolated struct V1SessionConditions: Decodable, Sendable, Hashable {
    let advisories: [V1SessionAdvisory]
    let weather: V1SessionWeather?

    init(advisories: [V1SessionAdvisory], weather: V1SessionWeather? = nil) {
        self.advisories = advisories
        self.weather = weather
    }

    private enum CodingKeys: String, CodingKey { case advisories, weather }
    private struct RawAdvisory: Decodable { let kind: String }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = (try? container.decodeIfPresent([RawAdvisory].self, forKey: .advisories)) ?? []
        var seen = Set<V1SessionAdvisory>()
        advisories = raw.compactMap { V1SessionAdvisory(rawValue: $0.kind) }.filter { seen.insert($0).inserted }
        let weather = try? container.decodeIfPresent(V1SessionWeather.self, forKey: .weather)
        self.weather = weather?.isEmpty == false ? weather : nil
    }
}
