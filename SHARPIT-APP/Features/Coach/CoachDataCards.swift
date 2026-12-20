import Foundation

/// The coach's data cards (SHARPIT ADR-119): the numbers a read tool measured, returned in the
/// tool's output as `card`, or laid by the server itself before the model's first word as a
/// `data-card` part (SHARPIT-WEBAPP ADR-220). The model writes none of it. The server's zod schema is the contract
/// (`coach-data-cards.ts`); the fixtures in `SHARPIT-APPTests/Fixtures/CoachDataCards` are a copy
/// of the web's, kept identical by its tests.
nonisolated enum CoachDataCard: Decodable, Equatable, Sendable {
    case sleepVsReadiness(windowDays: Int, points: [SleepPoint])
    case dayScores(DayScores)
    case targetBand(trainingDayId: String, band: Band, readiness: Double?)
    case nutritionDay(NutritionDay)
    case trainingLoad(TrainingLoad)
    case weekAhead([WeekDay])

    /// The contract this build draws. A card stamped with another version is left out.
    static let schemaVersion = 1

    /// The part the server lays a card in itself; its `data` reads as a read tool's output does.
    static let partType = "data-card"

    static let toolTypes: Set<String> = [
        "tool-explainDayScores", "tool-explainTargetBand", "tool-compareSleepVsReadiness",
    ]

    struct SleepPoint: Decodable, Equatable, Sendable {
        let trainingDayId: String
        let sleepMinutes: Double?
        let readiness: Double?
    }

    struct Band: Decodable, Equatable, Sendable {
        let low: Double
        let high: Double
        let status: String?
    }

    struct DayScores: Decodable, Equatable, Sendable {
        let trainingDayId: String
        let energyBank: EnergyBank?
        let stress: Double?
        let targetBand: Band?
        let readiness: Double?
    }

    struct EnergyBank: Decodable, Equatable, Sendable {
        let value: Double
        let typicalBaseline: Double?
    }

    /// One figure of the food log against its goal; no goal set is nil, never zero.
    struct Intake: Decodable, Equatable, Sendable {
        let consumed: Double
        let goal: Double?
    }

    struct NutritionDay: Decodable, Equatable, Sendable {
        let trainingDayId: String
        let calories: Intake
        let protein: Intake
        let carbohydrates: Intake
        let fat: Intake
    }

    /// CTL, ATL and TSB of the day, and the TSB of the days before it, oldest first.
    struct TrainingLoad: Decodable, Equatable, Sendable {
        let trainingDayId: String
        let fitness: Double
        let fatigue: Double
        let form: Double
        let formSeries: [Double]
        let calibrating: Bool
    }

    struct WeekDay: Decodable, Equatable, Sendable {
        let trainingDayId: String
        let sessions: [WeekSession]
    }

    struct WeekSession: Decodable, Equatable, Sendable {
        /// Nil for a session planned without a name: the row then reads its sport's.
        let title: String?
        /// The sport as stored: RUN, BIKE, SWIM, STRENGTH…
        let type: String
        let durationMin: Double?
        let completed: Bool
    }

    private enum Keys: String, CodingKey {
        case kind, windowDays, points, trainingDayId, band, readiness, days
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "sleepVsReadiness":
            self = .sleepVsReadiness(
                windowDays: try container.decode(Int.self, forKey: .windowDays),
                points: try container.decode([SleepPoint].self, forKey: .points)
            )
        case "dayScores":
            self = .dayScores(try DayScores(from: decoder))
        case "targetBand":
            self = .targetBand(
                trainingDayId: try container.decode(String.self, forKey: .trainingDayId),
                band: try container.decode(Band.self, forKey: .band),
                readiness: try container.decodeIfPresent(Double.self, forKey: .readiness)
            )
        case "nutritionDay":
            self = .nutritionDay(try NutritionDay(from: decoder))
        case "trainingLoad":
            self = .trainingLoad(try TrainingLoad(from: decoder))
        case "weekAhead":
            let days = try container.decode([WeekDay].self, forKey: .days)
            guard !days.isEmpty else {
                throw DecodingError.dataCorruptedError(forKey: .days, in: container, debugDescription: "a week without days")
            }
            self = .weekAhead(days)
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: container, debugDescription: "unknown card kind")
        }
    }

    /// The card a part carries — a read tool's output or the server's own `data-card` — or nil
    /// while the tool runs, when it answered without one, when the card is of a kind this build
    /// does not draw, or when it was drawn for another version of the contract.
    init?(part: JSONValue) {
        let payload: JSONValue?
        switch part["type"]?.string {
        case Self.partType: payload = part["data"]
        case let type? where Self.toolTypes.contains(type) && part["state"]?.string == "output-available":
            payload = part["output"]
        default: payload = nil
        }
        guard payload?["schemaVersion"]?.number.map({ Int($0) == Self.schemaVersion }) ?? false,
              let card = payload?["card"],
              let data = try? JSONEncoder().encode(card),
              let decoded = try? JSONDecoder().decode(Self.self, from: data)
        else { return nil }
        self = decoded
    }
}

/// How a data card words its figures — the markdown's own rounding, in the coach's French.
enum CoachDataCardFormat {
    static func score(_ value: Double) -> String {
        Int(exactly: value.rounded()).map(String.init) ?? "—"
    }

    /// « 6 h 50 », « 7 h 00 ».
    static func sleep(_ minutes: Double) -> String {
        guard minutes.isFinite, minutes >= 0, let total = Int(exactly: minutes.rounded()) else { return "—" }
        return String(format: "%d h %02d", total / 60, total % 60)
    }

    static func band(_ band: CoachDataCard.Band) -> String {
        "\(score(band.low))–\(score(band.high))"
    }

    static func status(_ status: String?) -> String? {
        switch status {
        case "below": String(localized: "sous la cible")
        case "within": String(localized: "dans la cible")
        case "above": String(localized: "au-dessus de la cible")
        default: nil
        }
    }

    /// What follows a figure eaten: « / 140 g » against its goal, « g » alone without one.
    static func goalSuffix(_ intake: CoachDataCard.Intake, unit: String) -> String {
        intakeShare(intake) == nil ? " \(unit)" : " / \(SharpitFigureFormat.kcal(intake.goal)) \(unit)"
    }

    /// The share of its goal a figure has reached, for its bar; nil without a goal to read against.
    static func intakeShare(_ intake: CoachDataCard.Intake) -> Double? {
        guard let goal = intake.goal, goal > 0, intake.consumed.isFinite else { return nil }
        return min(max(intake.consumed / goal, 0), 1)
    }

    /// « lun. 26 » from a `yyyy-MM-dd` day id; the id itself when it does not parse.
    static func day(_ trainingDayId: String) -> String {
        guard let date = APIDate.day(trainingDayId) else { return trainingDayId }
        return date.formatted(.dateTime.weekday(.abbreviated).day().locale(AppLanguage.locale))
    }
}
