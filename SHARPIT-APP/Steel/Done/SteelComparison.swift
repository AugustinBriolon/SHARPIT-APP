import Foundation

nonisolated enum SteelComparison {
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

    /// One thing the plan asked for, and how much of it was done.
    enum Part: Equatable {
        case minutes(done: Int, asked: Int)
        /// The time held in the main step's band, « 5:15–5:25/km ».
        case target(held: Int, asked: Int, band: String)
        case exercises(done: Int, asked: Int, missed: [String])
    }

    @MainActor
    static func parts(_ recording: SteelRecording, asked: V1PlannedSessionItem) -> [Part] {
        func minutes(_ seconds: Double) -> Int { Int((seconds / 60).rounded()) }
        if recording.detail.isLift {
            let exercises = StrengthExerciseDraft.exercises(in: asked.strengthPrescription).filter(\.isNamed)
            guard !exercises.isEmpty, !recording.detail.strengthSets.isEmpty else { return [] }
            let missed = SteelLiftReport(recording.detail.strengthSets, asked: exercises).missed.map(\.name)
            return [.exercises(done: exercises.count - missed.count, asked: exercises.count, missed: missed)]
        }
        guard let done = recording.detail.duration, let planned = asked.durationMin else { return [] }
        let whole = Part.minutes(done: minutes(done), asked: planned)
        let main = SteelLegReading.legs(of: asked).filter { band($0.target) != nil }.max { $0.seconds < $1.seconds }
        guard let main, let target = main.target, let band = band(target), let held = seconds(in: band, of: recording) else { return [whole] }
        let peak = main.stretches.map(\.effort).max() ?? 0
        let work = main.stretches.filter { $0.effort == peak }.reduce(0) { $0 + $1.seconds }
        // A step ended by hand says no length: « sur 0 » would mean nothing.
        guard minutes(work) > 0 else { return [whole] }
        return [whole, .target(held: minutes(held), asked: minutes(work), band: target)]
    }

    /// What the score is made of: « 40 min sur 45, dont 16 sur 20 dans la cible ».
    static func why(_ parts: [Part]) -> String? {
        switch (parts.first, parts.dropFirst().first) {
        case (.exercises(let done, let asked, _), _): String(localized: "\(done) exercices sur \(asked)")
        case (.minutes(let done, let asked), .target(let held, let work, _)): String(localized: "\(done) min sur \(asked), dont \(held) sur \(work) dans la cible")
        case (.minutes(let done, let asked), _): String(localized: "\(done) min sur \(asked)")
        default: nil
        }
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
