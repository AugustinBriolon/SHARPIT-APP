import Foundation

/// What was done beside what it is compared to, each a share of the longer of the two.
nonisolated struct SteelVersus: Identifiable, Equatable, Sendable {
    var name: String
    var done: String
    var reference: String
    var doneShare: Double
    var referenceShare: Double
    var heat: Double

    var id: String { name }

    init?(_ name: String, done: Double?, reference: Double?, heat: Double, words: (Double) -> String, unit: String = "") {
        guard let done, let reference, done >= 0, reference > 0 else { return nil }
        let most = max(done, reference) / 0.94
        self.name = name
        self.done = words(done)
        self.reference = [words(reference), unit].filter { !$0.isEmpty }.joined(separator: " ")
        doneShare = done / most
        referenceShare = reference / most
        self.heat = heat
    }
}

nonisolated enum SteelComparison {
    enum Against: Hashable, Sendable { case plan, last }

    /// The band a step asks for, in the unit its line is kept in.
    struct Band: Equatable {
        var kind: SteelMeasure.Kind
        var range: ClosedRange<Double>
    }

    static func band(_ target: String?) -> Band? {
        guard let target else { return nil }
        if let match = target.firstMatch(of: /(\d+):(\d\d)\D+(\d+):(\d\d)\s*\/\s*(km|100)/) {
            let ends = [(match.1, match.2), (match.3, match.4)].compactMap { minutes, seconds in
                Double(minutes).flatMap { m in Double(seconds).map { m * 60 + $0 } }
            }
            guard ends.count == 2, let fast = ends.min(), let slow = ends.max(), fast > 0 else { return nil }
            let length = match.5 == "km" ? 1_000.0 : 100
            return Band(kind: match.5 == "km" ? .pace : .swimPace, range: (length / slow)...(length / fast))
        }
        if let match = target.firstMatch(of: /(\d+)\D+(\d+)\s*(W|bpm)/), let one = Double(match.1), let two = Double(match.2) {
            return Band(kind: match.3 == "W" ? .power : .heart, range: min(one, two)...max(one, two))
        }
        return nil
    }

    /// How long the session held the band, a hair either side: a watch does not read to the second.
    static func seconds(in band: Band, of recording: SteelRecording) -> Double? {
        // A ride keeps its speed under its own name; a run's pace is its speed.
        guard let values = recording.measures.first(where: { $0.kind == band.kind })?.values, !values.isEmpty,
              let duration = recording.stream?.samples.last?.t ?? recording.detail.duration else { return nil }
        let held = values.filter { $0 >= band.range.lowerBound * 0.98 && $0 <= band.range.upperBound * 1.02 }.count
        return duration * Double(held) / Double(values.count)
    }

    private static func minutes(_ value: Double) -> String { "\(Int(value.rounded()))" }

    @MainActor
    static func toPlan(_ recording: SteelRecording, asked: V1PlannedSessionItem) -> [SteelVersus] {
        let legs = SteelLegReading.legs(of: asked)
        let main = legs.filter { band($0.target) != nil }.max { $0.seconds < $1.seconds }
        var rows = [SteelVersus(
            String(localized: "Durée"), done: recording.detail.duration.map { $0 / 60 }, reference: asked.durationMin.map(Double.init),
            heat: 0.5, words: minutes, unit: "min"
        )]
        if let main, let band = band(main.target), let held = seconds(in: band, of: recording) {
            let peak = main.stretches.map(\.effort).max() ?? 0
            let work = main.stretches.filter { $0.effort == peak }.reduce(0) { $0 + $1.seconds }
            rows.append(SteelVersus(
                String(localized: "Dans la cible"), done: held / 60, reference: work / 60, heat: 0.88, words: minutes, unit: "min"
            ))
        }
        rows.append(SteelVersus(
            String(localized: "Charge"), done: recording.detail.load, reference: asked.load, heat: 0.68, words: minutes
        ))
        return rows.compactMap(\.self)
    }

    static func toLast(_ recording: SteelRecording, last: SteelRecording) -> [SteelVersus] {
        func speed(_ detail: V1ActivityDetail) -> Double? {
            detail.distanceM.flatMap { distance in detail.duration.flatMap { $0 > 0 && distance > 0 ? distance / $0 : nil } }
        }
        let type = recording.detail.type
        let pace: (Double) -> String = switch type {
        case .bike: { SteelMeasureWords.decimal($0 * 3.6) }
        case .swim: { SteelMeasureWords.clock(100 / $0) }
        default: { SteelMeasureWords.clock(1_000 / $0) }
        }
        return [
            SteelVersus(
                type == .bike ? String(localized: "Vitesse") : String(localized: "Allure"),
                done: speed(recording.detail), reference: speed(last.detail), heat: 0.88, words: pace
            ),
            SteelVersus(String(localized: "Battements"), done: recording.detail.avgHr, reference: last.detail.avgHr, heat: 0.76, words: minutes),
            SteelVersus(
                String(localized: "Distance"), done: recording.detail.distanceM.map { $0 / 1_000 }, reference: last.detail.distanceM.map { $0 / 1_000 },
                heat: 0.62, words: SteelMeasureWords.decimal, unit: "km"
            ),
        ].compactMap(\.self)
    }

    /// How the session went against its plan, in one sentence whose word opens the reading.
    @MainActor
    static func verdict(_ analysis: V1PlannedSessionAnalysis) -> (lead: String, word: String) {
        switch analysis.verdict.flatMap(SessionVerdict.init(rawValue:)) {
        case .asPlanned, nil: (String(localized: "Bonne séance,"), String(localized: "comme prévu."))
        case .harder: (String(localized: "Séance faite,"), String(localized: "plus dure."))
        case .easier: (String(localized: "Séance faite,"), String(localized: "plus facile."))
        case .shorter: (String(localized: "Séance faite,"), String(localized: "plus courte."))
        case .longer: (String(localized: "Séance faite,"), String(localized: "plus longue."))
        case .different: (String(localized: "Séance faite,"), String(localized: "pas celle prévue."))
        }
    }
}
