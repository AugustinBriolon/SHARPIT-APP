#if DEBUG
import SwiftData
import SwiftUI

/// A made-up body: a short night, tired calves, a knee on the mend, a year of heart.
enum SteelBodyDemo {
    private static let leaves: [SteelDemo: SteelBodyLeaf] = [
        .slept: .sleep, .recovered: .recovery, .strained: .effort, .fresh: .muscles, .sore: .zones, .hurting: .hurt, .aching: .zone(UserDefaults.standard.string(forKey: "SharpitSteelZone") ?? "knee"),
        .weight: .marker(.weight), .pulse: .marker(.restingHr), .walking: .marker(.steps), .aged: .age, .blood: .blood, .bleeding: .bloodImport, .shared: .share,
    ]

    static var services: SteelBodyServices {
        let day = SteelDemoBodyDay()
        return SteelBodyServices(
            health: SteelDemoHealth(), profile: SteelDemoProfile(), recovery: day, today: day, adaptation: day, muscles: SteelDemoFreshness(),
            zones: SteelDemoZones(), blood: SteelDemoBlood(), meals: SteelDemoMeals(), nutrition: SteelDemoTable(), journal: SteelDemoJournal(), weight: SteelDemoWeight(), healthWriter: nil, activities: SteelDemoActivities(state: .season)
        )
    }

    /// The page asked for alone; nil for the body itself, which opens from the shell.
    static func page(_ state: SteelDemo) -> AnyView? {
        if state == .exercising { return AnyView(SteelProgrammeDemoPage(zone: "shoulders", programme: "rounded-shoulders")) }
        if state == .confirming { return AnyView(SteelProgrammeDemoPage(zone: "hips", programme: "patellofemoral")) }
        if state == .proposed { return AnyView(SteelProgrammeDemoPage(zone: "knee", programme: "patellofemoral")) }
        if state == .overnight {
            return AnyView(SteelSheetRoot(detents: [.medium, .large]) {
                SteelMorningCheckPage(
                    check: MorningZoneCheck(noteId: "n", activityId: "a", zoneTitle: "Genou droit", sessionName: "ta course seuil", eveningSeverity: 4),
                    client: SteelDemoNight(), tokenProvider: { "demo" }
                ) { _ in }
            })
        }
        // With `-SharpitSteelBare 0` (or 3.14), the body alone, turned so: what mock-ups are drawn on.
        if state == .fresh, let turned = UserDefaults.standard.string(forKey: "SharpitSteelBare").flatMap(Float.init) {
            return AnyView(SteelHuman(muscles: [], shape: .man, turntable: SteelTurntable(facing: turned)) { _ in }.frame(height: 620).frame(maxHeight: .infinity).steelPage())
        }
        guard state == .checking || leaves[state] != nil else { return nil }
        return AnyView(SteelBodyDemoPage(leaf: leaves[state]))
    }

    static func store(context: ModelContext? = nil) -> SteelBodyStore {
        let day = SteelDemoBodyDay()
        var services = services
        if UserDefaults.standard.string(forKey: "SharpitSteelFace") != nil { services.wellness = SteelDemoWellness() }
        return SteelBodyStore(
            day: SteelDayStore(today: day, signals: day, nutrition: day, status: SteelDemoStatus(isSick: false), wellness: SteelDemoWellness(), tokenProvider: { "demo" }, modelContext: nil),
            services: services, tokenProvider: { "demo" }, modelContext: context
        )
    }

    /// The last `count` days, oldest first, as the server writes them.
    nonisolated static func points(_ count: Int, _ value: (Int) -> Double?) -> String {
        (0..<count).compactMap { index in
            value(index).map { #"{"date":"\#(APIDate.dayString(SteelSeasonDemo.day(index - count + 1)))","value":\#((($0 * 100).rounded()) / 100)}"# }
        }.joined(separator: ",")
    }

    nonisolated static func wave(_ index: Int, _ swing: Double) -> Double {
        swing * (0.6 * sin(Double(index) * 1.7) + 0.4 * sin(Double(index) * 0.63 + 1))
    }
}

/// A zone's programme, followed or only proposed.
private struct SteelProgrammeDemoPage: View {
    let zone: String
    let programme: String
    @State private var store = SteelBodyDemo.store()

    var body: some View {
        ZStack {
            if store.zones.zones != nil { SteelProgrammePage(store: store, zoneId: zone, programmeId: programme) { _ in } }
        }
        .task { await store.zones.load() }
    }
}

/// Two points more than last evening ask for a lighter week.
nonisolated private struct SteelDemoNight: PostSessionCheckInServing {
    func postSessionStatus(activityId _: String, token _: String) async throws -> V1PostSessionStatus { throw SharpitAPIError.server }
    func answerPostSession(_: V1PostSessionCheckIn, answer _: String, token _: String) async throws -> V1PostSessionStatus { throw SharpitAPIError.server }
    func answerHealth(_: String, answer _: String, activityId _: String, token _: String) async throws -> V1PostSessionStatus { throw SharpitAPIError.server }
    func answerMorning(_ check: MorningZoneCheck, severity: Int, token _: String) async throws -> V1PostSessionStatus {
        let rose = severity >= check.eveningSeverity + 2
        return try JSONDecoder().decode(V1PostSessionStatus.self, from: Data(#"{"checkIn":null,"adaptFocus":\#(rose ? #""genou""# : "null"),"overnight":"\#(rose ? "rose" : "settled")"}"#.utf8))
    }
}

private struct SteelBodyDemoPage: View {
    let leaf: SteelBodyLeaf?
    @State private var store = SteelBodyDemo.store()
    @State private var isReady = false

    var body: some View {
        ZStack {
            if isReady {
                if let leaf { SteelBodyLeafPage(store: store, leaf: leaf) { _ in } } else if let zone = store.zones.zone("knee") {
                    SteelCheckPage(zones: store.zones, zone: zone)
                }
            }
        }
        .task {
            await store.day.load()
            await store.load()
            isReady = true
        }
    }
}

/// The day of the other demos, with the history the body's pages stand on.
struct SteelDemoBodyDay: SteelDayServing, AdaptationServing, DayHeartServing, SleepNightsServing, BodyDaysServing {
    /// A month that goes up and down, its lift in the evening, a walk at noon.
    func bodyDays(until: String?, token: String) async throws -> [V1BodyDay] {
        let last = until ?? TrainingDayId.today(), day = Self.battery(until: 24), heart = Self.heart
        var days: [V1BodyDay] = []
        for step in -30...0 {
            guard let id = await SteelDayStore.day(last, moved: step) else { continue }
            let swing = Int(SteelBodyDemo.wave(step + 60, 22).rounded())
            days.append(V1BodyDay(
                trainingDayId: id, recovery: try Self.recovery(on: id, score: step == 0 ? 55 : 70 + swing), effort: try Self.effort(on: id, strain: step == 0 ? 8.7 : max(1, 8 + Double(swing) / 4)),
                heart: .init(bpm: heart, battery: day.battery ?? [], batterySource: "garmin"), measures: try Self.measures(),
                sessions: step.isMultiple(of: 2) ? [.init(id: "lifted", sport: .strength, title: "Renfo", startMin: 1_072, minutes: 58)] : []
            ))
        }
        return days
    }

    nonisolated private static let heart: [Int?] = (0..<144).map { slot in
        let hour = Double(slot) / 6
        guard !(17.4...17.8).contains(hour) else { return nil }
        let day = hour < 8.5 ? 52.0 : 72, walk = 38 * exp(-pow((hour - 12.4) / 0.6, 2)), lift = 58 * exp(-pow((hour - 18.3) / 0.35, 2))
        return Int(day + walk + lift + SteelBodyDemo.wave(slot, 6))
    }

    nonisolated private static func measures() throws -> [V1SleepMeasure] {
        func measure(_ key: String, _ last: Double, _ middle: Double, _ swing: Double) -> String {
            let values = (0..<31).map { $0 == 30 ? "\(last)" : $0 == 12 ? "null" : "\((middle + SteelBodyDemo.wave($0, swing)).rounded())" }.joined(separator: ",")
            return #"{"key":"\#(key)","values":[\#(values)],"usual":{"low":\#(middle - swing * 0.7),"high":\#(middle + swing * 0.7),"middle":\#(middle)}}"#
        }
        let all = [measure("hrv", 54, 69, 11), measure("restingHr", 50, 48, 4), measure("sleep", 396, 440, 70), measure("stress", 32, 30, 8), measure("steps", 13_347, 7_400, 6_000)]
        return try JSONDecoder().decode([V1SleepMeasure].self, from: Data("[\(all.joined(separator: ","))]".utf8))
    }

    func sleepNights(until: String?, token: String) async throws -> [V1SleepResponse] {
        let last = until ?? TrainingDayId.today()
        var nights: [V1SleepResponse] = []
        for step in -30...0 {
            if let day = await SteelDayStore.day(last, moved: step) { nights.append(try await sleep(trainingDayId: day, token: token)) }
        }
        return nights
    }

    /// Filled by the night, spent by the day, the watch off for a while.
    func dayHeart(_: String, token _: String) async throws -> V1DayHeart {
        Self.battery(until: 21)
    }

    nonisolated static func battery(until end: Double, source: String = "garmin") -> V1DayHeart {
        V1DayHeart(slotMinutes: 10, bpm: [], battery: (0..<144).map { slot in
            let hour = Double(slot) / 6
            guard hour < end, !(9.3...10.4).contains(hour) else { return nil }
            return Int(hour < 7 ? 34 + hour * 7.4 : 86 - (hour - 7) * 3.4 - (hour > 12.5 ? 9 : 0))
        }, batterySource: source)
    }

    private let base = SteelDemoDay(state: .day)

    func today(trainingDayId: String, token: String) async throws -> V1TodayResponse { try await base.today(trainingDayId: trainingDayId, token: token) }
    func nutrition(trainingDayId: String, token: String) async throws -> V1NutritionResponse { throw SharpitAPIError.server }

    func sleep(trainingDayId: String, token _: String) async throws -> V1SleepResponse {
        let nights: [Double?] = [364, 377, 420, 301, nil, 589, 389, 446, 538, 486, nil, 501, 509, 396]
        let history = nights.enumerated().map { index, minutes in
            #"{"date":"\#(APIDate.dayString(SteelSeasonDemo.day(index - 13)))","minutes":\#(minutes.map { "\($0)" } ?? "null")}"#
        }.joined(separator: ",")
        return try JSONDecoder().decode(V1SleepResponse.self, from: Data(#"""
        { "apiVersion": 1, "trainingDayId": "\#(trainingDayId)", "nightStatus": "present", "empty": null, "score": 61,
          "adequacy": { "key": "INSUFFICIENT", "label": "" }, "durationMin": 396, "targetMin": 480, "targetDeltaMin": -84, "delta7dMin": 0,
          "stages": { "deepMin": 71, "remMin": 35, "lightMin": 290, "awakeMin": 96 }, "bedtimeMin": 80, "wakeMin": 572,
          "breakdown": { "durationScore": 60, "architectureScore": 60, "restorativeRatio": 0.5 },
          "averages": { "score": 70, "durationMin": 430, "deepPct": 17, "remPct": 20, "nights": 7 }, "regularityMin": 29,
          "recommendedBedtimeMin": 1350, "recommendedDurationMin": 505, "sleepNeededMin": 505,
          "sleepNeededContributors": { "debtBoostMin": 25, "strainBoostMin": 0, "efficiencyBoostMin": 0 }, "debt7Min": 60, "debt14Min": 80, "recoveryNote": null,
          "history": [\#(history)], "insights": [], "confidencePct": 80,
          "reading": \#(Self.reading),
          "tonight": { "bedtimeMin": 1350, "windDownStartMin": 1305, "tomorrow": { "sportLabel": "\#(SteelDemo.said("Course"))", "startTime": "12:45" } } }
        """#.utf8))
    }

    /// A month of nights, a heart that settles after three, one habit that holds.
    nonisolated private static var reading: String {
        func measure(_ key: String, _ last: Double, _ middle: Double, _ swing: Double) -> String {
            let values = (0..<31).map { index -> String in
                index == 30 ? "\(last)" : index == 12 || index == 18 ? "null" : "\((middle + SteelBodyDemo.wave(index, swing)).rounded())"
            }
            return #"{"key":"\#(key)","values":[\#(values.joined(separator: ","))],"usual":{"low":\#(middle - swing * 0.7),"high":\#(middle + swing * 0.7)}}"#
        }
        let heart = (0..<49).map { slot in "\((50 + 12 * exp(-Double(slot) / 9) + SteelBodyDemo.wave(slot, 3)).rounded())" }.joined(separator: ",")
        let measures = [
            measure("awake", 96, 18, 16), measure("hrv", 54, 69, 11), measure("restingHr", 50, 48, 3), measure("rem", 35, 58, 38), measure("deep", 71, 94, 38),
            measure("bedtime", 80, 34, 80), measure("wake", 572, 516, 55), measure("debt", 80, 60, 40),
        ].joined(separator: ",")
        return #"""
        { "measures": [\#(measures)], "heart": [\#(heart)], "weights": [
          { "key": "beforeMidnight", "minutes": 64, "nights": 25, "isSure": true }, { "key": "mobility", "minutes": 38, "nights": 20, "isSure": false },
          { "key": "strength", "minutes": 14, "nights": 15, "isSure": false }, { "key": "cardio", "minutes": -26, "nights": 41, "isSure": false },
          { "key": "lateSport", "minutes": -35, "nights": 11, "isSure": false }] }
        """#
    }

    func recovery(trainingDayId: String, token _: String) async throws -> V1RecoveryResponse { try Self.recovery(on: trainingDayId, score: 55) }

    nonisolated private static func recovery(on trainingDayId: String, score: Int) throws -> V1RecoveryResponse {
        try JSONDecoder().decode(V1RecoveryResponse.self, from: Data(#"""
        { "apiVersion": 1, "trainingDayId": "\#(trainingDayId)", "empty": null, "readinessScore": \#(score), "signal": { "label": "", "tone": "moderate" },
          "isCalibrating": false, "limiter": "Sommeil", "estimatedRecoveryDays": 1, "intensity": "",
          "rationale": ["\#(String(localized: "Ta nuit a été courte, reste facile."))"],
          "dimensions": [{ "key": "autonomic", "score": 56, "status": "" }, { "key": "sleep", "score": 50, "status": "" },
            { "key": "loadContext", "score": 84, "status": "" }, { "key": "subjective", "score": null, "status": "" }], "pillars": [],
          "dissonanceDetected": false, "today": { "hrv": 56, "restingHr": 49, "bodyBattery": 60, "hrvBaselineLow": 62, "hrvBaselineHigh": 74 },
          "history": [], "alerts": [], "keyEvidence": ["Variabilité du cœur sous ton habitude"], "confidencePct": 80, "completenessLabel": "" }
        """#.utf8))
    }

    func effort(trainingDayId: String, token _: String) async throws -> V1EffortResponse { try Self.effort(on: trainingDayId, strain: 5.2) }

    nonisolated private static func effort(on trainingDayId: String, strain: Double) throws -> V1EffortResponse {
        let weeks = [253, 254, 246, 217, 120, 168, 181, 122].enumerated().map { #"{"label":"\#(SteelBodyWords.shortDay(SteelSeasonDemo.day(($0 - 7) * 7)))","tss":\#($1)}"# }.joined(separator: ",")
        let pmc = (0..<48).map { index in
            let day = APIDate.dayString(SteelSeasonDemo.day(index - 47)), form = 42 - Double(index) * 0.3
            let tired = form - 6 + SteelBodyDemo.wave(index, 9) + (index == 12 ? 26 : 0)
            return #"{"date":"\#(day)","ctl":\#(form),"atl":\#(tired),"tsb":\#(form - tired)}"#
        }.joined(separator: ",")
        let days = [7, 5.2, 9.4, 12.8, 3.1, 8.2, 5.2].enumerated().map { index, strain in
            #"{"date":"\#(APIDate.dayString(SteelSeasonDemo.day(index - 6)))","strain":\#(strain),"low":6,"high":\#([8, 6, 11, 13, 8, 9, 11][index]),"status":"within"}"#
        }.joined(separator: ",")
        return try JSONDecoder().decode(V1EffortResponse.self, from: Data(#"""
        { "apiVersion": 1, "trainingDayId": "\#(trainingDayId)", "empty": null, "strain": { "score": \#(strain), "label": "Charge légère", "subtitle": "", "tone": "good" },
          "verdict": { "key": "MAINTAIN", "label": "Maintenir", "tone": "good" }, "fatigueTypeLabel": null, "trainingCapacity": "FULL", "rationale": [], "keyEvidence": [],
          "consecutiveDays": 2, "estimatedDaysToFresh": 1, "load": { "daily": 34, "weekly": 122, "acwr": 1.09, "chronicWeeklyAvg": 160, "tsb": 10, "avgWeeklyTss": 160 },
          "dimensions": [], "dominantDimension": null, "limitingFactor": null, "overreaching": null,
          "composition": { "available": false, "dominantKey": null, "contributors": [], "signals": { "steps": 7300, "stress": 28, "bodyBattery": 61 } },
          "pmc": [\#(pmc)], "weeklyTss": [\#(weeks)], "confidencePct": 82, "completenessLabel": "",
          "targetBand": { "algorithmVersion": "demo", "low": 6, "high": 11, "status": "below" }, "cardioLoad": { "ctl": 27, "atl": 18, "tsb": 10, "label": "" },
          "strainPerformance": { "withinCount": 3, "dayCount": 7, "withinPct": 43, "history": [\#(days)] } }
        """#.utf8))
    }

    func adaptation(trainingDayId: String, token _: String) async throws -> V1AdaptationResponse {
        try JSONDecoder().decode(V1AdaptationResponse.self, from: Data(#"""
        { "apiVersion": 1, "trainingDayId": "\#(trainingDayId)", "empty": null, "index": 62, "status": { "label": "", "tone": "good" }, "trendLabel": "Stable",
          "verdict": { "key": "", "label": "", "tone": "good" }, "loadMultiplier": 1, "rationale": [], "keyEvidence": [], "limitingFactor": null, "plateauRisk": false,
          "overreachingWithoutAdaptation": false, "dimensions": [], "historyLength": 90, "confidencePct": 70 }
        """#.utf8))
    }
}

private struct SteelDemoHealth: BodyServing, HealthOverviewServing, DaySeriesServing {
    func bodyOverview(token _: String) async throws -> V1BodyOverview {
        func metric(_ key: CorpsMetricKey, _ value: Double) -> V1BodyMetric { V1BodyMetric(key: key, value: value, measuredAt: SteelSeasonDemo.day(-22), source: "withings") }
        return V1BodyOverview(metrics: [
            metric(.weight, 82.2), metric(.bodyFatPct, 10.7), metric(.musclePct, 85), metric(.waterPct, 58.6), metric(.boneKg, 3.5), metric(.bmr, 2_162),
            V1BodyMetric(key: .restingHr, value: 48, measuredAt: SteelSeasonDemo.day(0), source: "garmin"),
        ])
    }

    func daySeries(_ metric: String, range: CorpsRange, token _: String) async throws -> V1BodySeries {
        let count = min(range.days ?? 365, 365)
        let points = (0..<count).compactMap { index -> V1BodySeries.Point? in
            guard index % 11 != 4 else { return nil }
            let (middle, swing): (Double, Double) = switch metric {
            case "sleepMin": (440, 80)
            case "sleepAwakeMin": (18, 16)
            case "sleepRemMin": (58, 38)
            case "sleepDeepMin": (94, 38)
            case "sleepBedtimeMin": (34, 80)
            case "sleepWakeMin": (516, 55)
            case "readiness": (70, 22)
            case "strain": (8, 5)
            // More in August, and at weekends.
            case "steps": ((130..<161 ~= count - index ? 13_800 : 7_600) + (Calendar.current.isDateInWeekend(SteelSeasonDemo.day(index - count + 1)) ? 3_400 : 0), 4_200)
            default: (31, 14)
            }
            // The day the page opens on, as its own answer gives it.
            let today = index == count - 1 ? ["readiness": 55, "strain": 5.2][metric] : nil
            let value = today ?? middle + SteelBodyDemo.wave(index, swing)
            return V1BodySeries.Point(date: APIDate.dayString(SteelSeasonDemo.day(index - count + 1)), value: metric == "strain" ? (value * 10).rounded() / 10 : value.rounded())
        }
        return V1BodySeries(metric: metric, range: range.apiValue, points: points, baseline: nil)
    }

    func bodySeries(metric: CorpsMetricKey, range: CorpsRange, token _: String) async throws -> V1BodySeries {
        let count = min(range.days ?? 365, 365)
        let points = (0..<count).compactMap { index -> V1BodySeries.Point? in
            let day = APIDate.dayString(SteelSeasonDemo.day(index - count + 1)), left = Double(count - 1 - index)
            let value: Double? = switch metric {
            case .hrv: [4, 9, 10].contains(Int(left)) ? nil : left == 0 ? 56 : 68 + left * 0.09 + SteelBodyDemo.wave(index, 11)
            // Lower after a long night, and slower five months ago.
            case .restingHr: 48 - SteelBodyDemo.wave(index, 4) - (120..<190 ~= left ? 4 : 0)
            case .weight: left == 3 ? 84.5 : left > 20 && index.isMultiple(of: 9) ? 81.4 + SteelBodyDemo.wave(index, 1) : nil
            case .visceralFat: index.isMultiple(of: 9) ? 1.3 + SteelBodyDemo.wave(index, 0.3) : nil
            default: index.isMultiple(of: 9) ? 11 + SteelBodyDemo.wave(index, 1) : nil
            }
            return value.map { V1BodySeries.Point(date: day, value: ($0 * 10).rounded() / 10) }
        }
        return V1BodySeries(metric: metric.rawValue, range: range.apiValue, points: points, baseline: nil)
    }

    func healthOverviewData(token _: String) async throws -> Data {
        func marker(_ key: String, _ value: Double, _ norm: String?, swing: Double, count: Int = 30, target: Double? = nil, scale: String = "null", average: Double? = nil) -> String {
            let said = norm.map { #"{"band":"","label":"\#($0)","tone":"good","reference":"ACSM, 2021","scale":\#(scale),"average":\#(average.map { "\($0)" } ?? "null")}"# } ?? "null"
            return #"""
            {"key":"\#(key)","value":\#(value),"basis":"latest","measuredAt":"\#(SteelSeasonDemo.day(key == "weight" ? -22 : 0).toAPI)","norm":\#(said),
             "trend":{"recent":\#(value),"baseline":\#(value),"delta":0,"stable":true,"tone":"neutral"},"target":\#(target.map { "\($0)" } ?? "null"),
             "series":[\#(swing == 0 ? "" : SteelBodyDemo.points(count) { value + SteelBodyDemo.wave($0, swing) })]}
            """#
        }
        return Data(#"""
        {"synthesis":{"biologicalAge":{"years":23,"chronologicalYears":25,"confidenceBand":"medium","contributions":[{"key":"restingHr","years":-2,"value":48,"reference":71},{"key":"vo2max","years":-0.3,"value":54,"reference":54,"asOf":"\#(SteelSeasonDemo.day(-83).toAPI)","usableUntil":"\#(SteelSeasonDemo.day(7).toAPI)"}],
          "missingBloodMarkers":["albumin","creatinine","glucose_fasting","crp"]},"normed":8,"inNorm":7,"highlights":[]},"watch":[{"key":"weight","title":"\#(SteelDemo.said("Poids qui bouge vite"))","detail":"\#(SteelDemo.said("2,3 kg de plus en 28 jours. Deux pesées ne font pas une tendance : l’eau compte aussi."))"}],
         "vitals":[\#(marker("restingHr", 48, SteelDemo.said("Niveau athlète"), swing: 4, average: 71)),\#(marker("hrv", 56, nil, swing: 9)),\#(marker("sleep", 440, nil, swing: 70)),\#(marker("vo2max", 54, SteelDemo.said("Moyenne de ton âge"), swing: 0, scale: #"{"place":0.5,"low":0.438,"high":0.563}"#))],
         "body":[\#(marker("weight", 84.5, nil, swing: 0.9, target: 78)),\#(marker("bodyFatPct", 10.7, SteelDemo.said("Niveau athlète"), swing: 0.6, scale: #"{"place":0.29,"low":0.133,"high":0.533}"#)),\#(marker("visceralFat", 1.5, SteelDemo.said("Zone saine"), swing: 0, scale: #"{"place":0.075,"low":0,"high":0.6}"#))],
         "daily":[\#(marker("steps", 8_061, nil, swing: 2_400)),\#(marker("respiration", 14.6, SteelDemo.said("Dans la norme"), swing: 0.7))]}
        """#.utf8)
    }
}

private actor SteelDemoProfile: AthleteProfileServing, BodyCompositionServing {
    private var profile = try? JSONDecoder().decode(V1AthleteProfile.self, from: Data(#"{"sex":"\#(UserDefaults.standard.string(forKey: "SharpitSex") ?? "male")","targetWeightKg":78,"sleepTargetMinutes":480,"runThresholdPaceSecPerKm":296}"#.utf8))

    func athleteProfile(token _: String) async throws -> V1AthleteProfile {
        guard let profile else { throw SharpitAPIError.server }
        return profile
    }

    func patchAthleteProfile(_ patch: AthleteProfilePatch, token _: String) async throws -> V1AthleteProfile {
        profile = profile?.applying(patch)
        guard let profile else { throw SharpitAPIError.server }
        return profile
    }

    func thresholdHistory(token _: String) async throws -> [V1ThresholdSnapshot] { [] }
    func bodyComposition(days _: Int, token _: String) async throws -> [V1BodyMeasurement] { [] }
}

private actor SteelDemoFreshness: MuscleFreshnessServing {
    private var said: [String: Int] = [:]

    func muscleFreshnessData(trainingDayId: String, token _: String) async throws -> Data {
        // Two days of the athlete's own, a strength session then a ride, and the run planned this morning.
        let doses: [(type: String, hours: Double, doses: [String: Double])] = [
            ("SWIM", -61, ["lats": 1, "delts": 1.5, "triceps": 0.6, "upper back": 0.6]),
            ("STRENGTH", -38, ["quads": 2.8, "glutes": 2.5, "delts": 2.8, "upper back": 2, "abs": 1.5, "calves": 1.5, "pectorals": 1.5, "triceps": 1.3, "biceps": 1, "hamstrings": 0.8, "traps": 0.5]),
            ("BIKE", -15.75, ["quads": 1.4, "glutes": 1, "hamstrings": 0.6, "calves": 0.5]), ("RUN", 3.25, ["calves": 3.58, "quads": 3.07, "hamstrings": 2.15, "glutes": 1.79]),
        ]
        let big: Set<String> = ["quads", "glutes", "hamstrings", "lats", "pectorals", "upper back"]
        let names = ["quads", "glutes", "upper back", "delts", "hamstrings", "calves", "abs", "triceps", "biceps", "traps", "lats"]
        func percent(_ muscle: String, _ hours: Double) -> Int {
            let half = big.contains(muscle) ? 30.0 : 20, start = hours >= 0 ? said[muscle].map { 10 - Double($0) / 10 } : nil
            let left = doses.filter { $0.hours <= hours && (start == nil || $0.hours > 0) }.reduce(0) { $0 + ($1.doses[muscle] ?? 0) * pow(0.5, (hours - $1.hours) / half) }
            return Int((100 - 10 * min(10, left + (start ?? 0) * pow(0.5, hours / half))).rounded())
        }
        let now = try Date("\(TrainingDayId.today())T08:00:00Z", strategy: .iso8601)
        func stamp(_ hours: Double) -> String { now.addingTimeInterval(hours * 3_600).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }
        let moments = (Array(stride(from: -56.0, through: 64, by: 3)) + [0] + doses.flatMap { [$0.hours - 0.001, $0.hours] }).filter { $0 >= -56 }.sorted()
        let rows = names.map { name in
            let percent = percent(name, 0)
            return #"{"muscle":"\#(name)","freshnessPct":\#(percent),"state":"\#(percent < 40 ? "exhausted" : percent < 80 ? "fatigued" : "recovered")","lastLoadedAt":null,"overriddenAt":\#(said[name] == nil ? "null" : "\"now\"")}"#
        }
        let curves = names.map { name in #""\#(name)":[\#(moments.map { "\(percent(name, $0))" }.joined(separator: ","))]"# }
        let sessions = doses.map { dose in
            #"{"id":"\#(dose.type)","type":"\#(dose.type)","title":null,"at":"\#(stamp(dose.hours))","isPlanned":\#(dose.hours > 0),"doses":{\#(dose.doses.map { "\"\($0)\":\($1)" }.joined(separator: ","))}}"#
        }
        let lives = names.map { #""\#($0)":\#(big.contains($0) ? 30 : 20)"# }
        let timeline = #"{"now":"\#(stamp(0))","times":[\#(moments.map { "\"\(stamp($0))\"" }.joined(separator: ","))],"freshness":{\#(curves.joined(separator: ","))},"sessions":[\#(sessions.joined(separator: ","))],"halfLifeHours":{\#(lives.joined(separator: ","))}}"#
        return Data(#"{"trainingDayId":"\#(trainingDayId)","muscles":[\#(rows.joined(separator: ",")),{"muscle":"forearms","freshnessPct":100,"state":"calibrating","lastLoadedAt":null}],"timeline":\#(timeline)}"#.utf8)
    }

    func setFreshness(muscle: String, freshnessPct: Int?, token _: String) async throws { said[muscle] = freshnessPct }
}

private actor SteelDemoZones: SensitiveZoneServing {
    private var levels: [Int] = [5, 3, 2, 1, 0, 1, 0, 0, 0, 0, 2, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 1, 2, 3, 1, 0, 0, 0, 0, 1, 0, 0, 0]
    private var status = "ACTIVE"
    private var isGone = false
    private var isFollowing = true
    private let isConfirming = UserDefaults.standard.string(forKey: "SharpitSteelDemo") == "confirming"
    private var isConfirmed = false

    func sensitiveZonesData(token _: String) async throws -> Data {
        let timeline = levels.enumerated().reversed().map { index, level in
            let day = SteelSeasonDemo.day((index - levels.count + 1) * 5).toAPI
            return #"{"id":"r\#(index)","date":"\#(day)","kind":"reading","label":"\#(level)/10","severity":\#(level),"moment":"\#(index.isMultiple(of: 2) ? "WAKING" : "AFTER")"\#(index == 30 ? #","comment":"Gêne en fin de sortie longue""# : "")}"#
        }.joined(separator: ",")
        func zone(_ id: String, _ title: String, _ part: String, _ side: String, _ severity: Int, _ strategy: String, _ label: String, _ detail: String, status: String = "ACTIVE", category: (String, String) = ("PAIN", "Douleur"), more: String = "") -> String {
            #"""
            {"id":"\#(id)","title":"\#(title)","category":"\#(category.0)","categoryLabel":"\#(category.1)","bodyPart":"\#(part)","side":"\#(side)","sideLabel":null,"status":"\#(status)","statusLabel":"Active",
             "severity":\#(severity),"affectsTraining":true,"startDate":"\#(SteelSeasonDemo.day(-61).toAPI)","strategy":"\#(strategy)","strategyLabel":"\#(label)","strategyDetail":"\#(detail)"\#(more)}
            """#
        }
        let knee = zone("knee", "Genou gauche", "Genou", "LEFT", levels.last ?? 0, "progressive", "Reprise douce", "Pas deux courses de suite, côtes et sauts évités.", status: status,
                        more: #","resolutionSuggested":\#(status != "RESOLVED"),"upcomingSessionsLoading":2,\#(status == "RESOLVED" ? #""resolvedAt":"\#(SteelSeasonDemo.day(0).toAPI)","# : "")"proposals":\#(SteelProgrammeDemo.proposals),"timeline":[\#(timeline)]"#)
        return Data(#"""
        {"bodyParts":["Pied","Cheville","Tendon d'Achille","Mollet","Tibia","Genou","Quadriceps","Ischio","Adducteurs","Hanche","Fessier","Psoas","Bassin","Lombaires","Dos","Abdominaux","Pectoraux","Trapèzes","Épaule","Bras","Coude","Poignet","Cou"],
         "recentSessions":[{"id":"a1","kind":"activity","title":"Tempo 40 min","type":"RUN","date":"\#(APIDate.wallClock(SteelSeasonDemo.day(-1)))"}],
         "zones":[\#(isGone ? "" : knee + ",")
          \#(zone("shoulders", SteelDemo.said("Épaules enroulées"), "Épaule", "BILATERAL", 5, "correct", "À corriger", "Ton renfo du mercredi y travaille.", category: ("POSTURE", "Posture"), more: isFollowing ? #","programme":\#(SteelProgrammeDemo.followed)"# : "")),
          \#(zone("hips", SteelDemo.said("Bassin"), "Bassin", "NA", 2, "correct", "À corriger", "Ta mobilité y travaille.", category: ("POSTURE", "Posture"), more: isConfirming ? #","programme":\#(SteelProgrammeDemo.confirming(isDone: isConfirmed))"# : "")),
          \#(zone("thigh", "Biceps fémoral", "Ischio", "RIGHT", 0, "none", "Sans effet", "", status: "RESOLVED", more: #","resolvedAt":"\#(SteelSeasonDemo.day(-79).toAPI)""#))]}
        """#.utf8)
    }

    func createNote(_: CreatePhysicalNoteInput, token _: String) async throws {}
    func updateNote(id: String, patch: PhysicalNotePatch, token _: String) async throws { if id == "knee", let next = patch.status { status = next } }
    func addCheckin(noteId: String, input: PhysicalCheckinInput, token _: String) async throws { if noteId == "knee" { levels.append(input.severity) } }
    func deleteNote(id: String, token _: String) async throws { if id == "knee" { isGone = true } }
    func followProgramme(_ programmeId: String?, noteId: String, token _: String) async throws { if noteId == "shoulders" { isFollowing = programmeId != nil } }
    func confirmPhase(_: String, noteId _: String, token _: String) async throws { isConfirmed = true }
    func readPain(_ text: String, token _: String) async throws -> V1PainReading {
        let isKnee = text.lowercased().contains("gen")
        return V1PainReading(status: isKnee ? "clear" : "unknown", bodyPart: isKnee ? "Genou" : nil, side: isKnee ? "RIGHT" : nil, category: isKnee ? "PAIN" : nil, corrected: nil)
    }
}

private struct SteelDemoBlood: BloodTestServing, BloodTestWriting, BloodTestReading {
    func bloodTests(token: String) async throws -> [V1BloodTest] {
        var tests = try await DemoBloodTests().bloodTests(token: token)
        guard let last = tests.first else { return tests }
        func result(_ key: String, _ value: Double, _ unit: String, _ low: Double?, _ high: Double?) -> V1BloodTest.Result { .init(markerKey: key, value: value, unit: unit, refLow: low, refHigh: high) }
        tests[0] = V1BloodTest(id: last.id, sampledAt: last.sampledAt, results: last.results.filter { $0.marker != nil } + [
            result("glucose_fasting", 0.86, "g/L", 0.7, 1), result("creatinine", 9.8, "mg/L", 7, 12), result("albumin", 44, "g/L", 35, 50), result("sodium", 140, "mmol/L", 136, 145),
        ])
        return tests
    }

    func deleteBloodTest(id _: String, token _: String) async throws {}
    func createBloodTest(sampledAt _: Date, results _: [BloodTestResultInput], token _: String) async throws {}

    func reading(testId _: String, token _: String) async throws -> V1BloodTestReading {
        try JSONDecoder().decode(V1BloodTestReading.self, from: Data(#"""
        {"training":{"sessionsInWeek":4,"strengthInWeek":1,"sessionsInFourWeeks":17},"findings":[{"key":"iron","markerKeys":["ferritin"],"tone":"doctor",
         "text":"Un fer bas freine l’endurance. Parles-en à ton médecin avant d’en prendre.","source":"Sim et coll., 2019"}]}
        """#.utf8))
    }
}

private struct SteelDemoWeight: BodyWeightWriting {
    func saveWeight(kilograms _: Double, on _: Date, token _: String) async throws {}
}
#endif
