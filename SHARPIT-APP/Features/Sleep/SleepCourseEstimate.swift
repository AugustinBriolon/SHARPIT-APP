import Foundation

/// A night's course drawn from its totals when Apple Health holds no stage-by-stage record (the
/// athlete's call, 2026-12-17: a Garmin night not yet synced to Apple Health showed no course).
///
/// The night is cut into cycles of about 90 minutes. Deep sleep weighs on the first cycles and REM on
/// the last, as a night runs; light sleep fills each cycle, and the time awake falls at the cycles'
/// ends. Every stage keeps its total, scaled to the time between bed and wake. It is an estimate,
/// drawn as one — never a record.
nonisolated enum SleepCourseEstimate {
    static let cycleMinutes = 90.0

    /// Nil without both ends of the night or any stage total.
    static func segments(_ sleep: V1SleepResponse, calendar: Calendar = .current) -> [HealthSleepSample]? {
        guard let bed = sleep.bedtimeMin, let wake = sleep.wakeMin,
              let day = TrainingDayId.date(sleep.trainingDayId) else { return nil }
        return segments(bedtimeMin: bed, wakeMin: wake, stages: sleep.stages, nightEndingOn: day, calendar: calendar)
    }

    static func segments(
        bedtimeMin: Double, wakeMin: Double, stages: V1SleepStages, nightEndingOn day: Date, calendar: Calendar = .current
    ) -> [HealthSleepSample]? {
        let morning = calendar.startOfDay(for: day)
        let wakeAt = morning.addingTimeInterval(wakeMin * 60)
        // A bedtime after the wake's clock was the evening before.
        let bedAt = morning.addingTimeInterval((bedtimeMin > wakeMin ? bedtimeMin - 1_440 : bedtimeMin) * 60)
        let span = wakeAt.timeIntervalSince(bedAt) / 60
        let deep = stages.deepMin ?? 0, rem = stages.remMin ?? 0, light = stages.lightMin ?? 0, awake = stages.awakeMin ?? 0
        let total = deep + rem + light + awake
        guard span > 0, total > 0 else { return nil }
        let scale = span / total
        let cycles = max(1, Int((span / cycleMinutes).rounded()))
        let early = (0..<cycles).map { Double(cycles - $0) }
        let late = (0..<cycles).map { Double($0 + 1) }

        var samples: [HealthSleepSample] = []
        var cursor = bedAt
        func add(_ minutes: Double, _ stage: HealthSleepSample.Stage) {
            guard minutes > 0.5 else { return }
            let end = cursor.addingTimeInterval(minutes * 60)
            samples.append(HealthSleepSample(start: cursor, end: end, stage: stage, source: "estimate"))
            cursor = end
        }
        for index in 0..<cycles {
            let deepPart = deep * scale * early[index] / early.reduce(0, +)
            let remPart = rem * scale * late[index] / late.reduce(0, +)
            let lightPart = light * scale / Double(cycles)
            let awakePart = awake * scale / Double(cycles)
            add(lightPart / 2, .core)
            add(deepPart, .deep)
            add(lightPart / 2, .core)
            add(remPart, .rem)
            add(awakePart, .awake)
        }
        return samples
    }
}
