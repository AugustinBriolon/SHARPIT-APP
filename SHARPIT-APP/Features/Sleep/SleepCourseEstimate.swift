import Foundation

/// A night's course drawn from its totals when Apple Health holds no stage-by-stage record (the
/// athlete's call, 2026-12-17: a Garmin night not yet synced to Apple Health showed no course).
///
/// The night is cut into cycles of about 90 minutes. Deep sleep weighs on the first cycles and REM on
/// the last, as a night runs; light sleep fills each cycle, and the time awake falls at some cycles'
/// ends. Each night draws its own variation from its day and totals (a fixed seed, so the same night
/// reads the same twice; the athlete saw every night drawn alike). Every stage keeps its total, scaled
/// to the time between bed and wake. It is an estimate, drawn as one — never a record.
nonisolated enum SleepCourseEstimate {
    static let cycleMinutes = 90.0

    /// Nil without both ends of the night or any stage total.
    static func segments(_ sleep: V1SleepResponse, calendar: Calendar = .current) -> [HealthSleepSample]? {
        guard let bed = sleep.bedtimeMin, let wake = sleep.wakeMin,
              let day = TrainingDayId.date(sleep.trainingDayId) else { return nil }
        let seed = seed(sleep.trainingDayId, bed, wake, sleep.stages)
        return segments(bedtimeMin: bed, wakeMin: wake, stages: sleep.stages, nightEndingOn: day, seed: seed, calendar: calendar)
    }

    static func segments(
        bedtimeMin: Double, wakeMin: Double, stages: V1SleepStages, nightEndingOn day: Date,
        seed: UInt64 = 0, calendar: Calendar = .current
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
        var random = SplitMix(seed)
        let early = (0..<cycles).map { Double(cycles - $0) * random.next(in: 0.55...1.45) }
        let late = (0..<cycles).map { Double($0 + 1) * random.next(in: 0.55...1.45) }
        let lightShare = (0..<cycles).map { _ in random.next(in: 0.7...1.3) }
        // Some cycles end awake, the last more often: a night wakes towards its morning.
        let awakeShare = (0..<cycles).map { index in
            random.next(in: 0...1) < (index == cycles - 1 ? 0.9 : 0.5) ? random.next(in: 0.4...1.6) : 0
        }
        let awakeTotal = awakeShare.reduce(0, +)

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
            let lightPart = light * scale * lightShare[index] / lightShare.reduce(0, +)
            let awakePart = awakeTotal > 0
                ? awake * scale * awakeShare[index] / awakeTotal
                : (index == cycles - 1 ? awake * scale : 0)
            let split = random.next(in: 0.3...0.7)
            add(lightPart * split, .core)
            add(deepPart, .deep)
            add(lightPart * (1 - split), .core)
            add(remPart, .rem)
            add(awakePart, .awake)
        }
        return samples
    }

    /// The same night always draws the same course.
    static func seed(_ day: String, _ bed: Double, _ wake: Double, _ stages: V1SleepStages) -> UInt64 {
        var hash: UInt64 = 1_469_598_103_934_665_603
        let text = "\(day)|\(bed)|\(wake)|\(stages.deepMin ?? 0)|\(stages.remMin ?? 0)|\(stages.lightMin ?? 0)|\(stages.awakeMin ?? 0)"
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return hash
    }

    /// A small seeded generator, so a night's estimate never changes between two reads.
    struct SplitMix {
        private var state: UInt64

        init(_ seed: UInt64) { state = seed }

        mutating func next(in range: ClosedRange<Double>) -> Double {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            let unit = Double(z >> 11) / Double(1 << 53)
            return range.lowerBound + unit * (range.upperBound - range.lowerBound)
        }
    }
}
