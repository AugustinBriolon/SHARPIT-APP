import Foundation

/// A session's structured steps as its edit page changes them (`docs/adr/0051`).
///
/// Read from the server's `endurancePrescription` and written back whole: a repeat's count, a
/// step's kind and length, a step added or taken out. What the page does not edit — a step's
/// target, its stroke, its notes, the pool length — travels in `preserved` and goes back as it
/// came, so an edit never strips what the coach wrote. Garmin nests one level: a repeat holds
/// steps, never another repeat.
struct EnduranceStepsDraft: Equatable {
    enum Block: Identifiable, Equatable {
        case step(EnduranceStepDraft)
        case repeated(id: UUID, iterations: Int, steps: [EnduranceStepDraft])

        var id: UUID {
            switch self {
            case .step(let step): step.id
            case .repeated(let id, _, _): id
            }
        }
    }

    /// `RUN`, `BIKE` or `SWIM`: the sports Garmin renders as a structured workout.
    var sport: String
    var blocks: [Block]
    private var preserved: [String: JSONValue]

    static let iterationsRange = 1...30
    static let maxBlocks = 30
    static let maxStepsInRepeat = 6

    /// The sports a session's steps can be written for.
    static func sport(for type: V1ActivityType) -> String? {
        switch type {
        case .run: "RUN"
        case .bike: "BIKE"
        case .swim: "SWIM"
        default: nil
        }
    }

    /// No steps yet, for a session of `type`; nil for a sport the watch cannot run as steps.
    static func empty(for type: V1ActivityType) -> EnduranceStepsDraft? {
        sport(for: type).map { EnduranceStepsDraft(sport: $0, blocks: [], preserved: [:]) }
    }

    init(sport: String, blocks: [Block], preserved: [String: JSONValue] = [:]) {
        self.sport = sport
        self.blocks = blocks
        self.preserved = preserved
    }

    /// The prescription as the server stored it; `breakdown` is the server's reading of it, in the
    /// steps' order — each step's name (« Bloc ») and resolved target (« 4:05 – 4:20 /km ») shown
    /// beside it. Nil when the JSON is not a prescription this page can rewrite whole.
    init?(json: JSONValue?, breakdown: [V1PlannedSessionStep] = []) {
        guard case .object(var object)? = json,
              let sport = object["sport"]?.string,
              let rawBlocks = object["blocks"]?.array
        else { return nil }
        var index = 0
        func nextRead() -> V1PlannedSessionStep? {
            defer { index += 1 }
            return index < breakdown.count ? breakdown[index] : nil
        }
        var blocks: [Block] = []
        for raw in rawBlocks {
            switch raw["kind"]?.string {
            case "step":
                guard let step = EnduranceStepDraft(json: raw["step"], read: nextRead()) else { return nil }
                blocks.append(.step(step))
            case "repeat":
                let steps = (raw["steps"]?.array ?? []).compactMap { EnduranceStepDraft(json: $0, read: nextRead()) }
                guard !steps.isEmpty else { return nil }
                let iterations = Int(raw["iterations"]?.number ?? 1)
                blocks.append(.repeated(id: UUID(), iterations: iterations, steps: steps))
            default:
                return nil
            }
        }
        object["sport"] = nil
        object["blocks"] = nil
        self.init(sport: sport, blocks: blocks, preserved: object)
    }

    var isEmpty: Bool { blocks.isEmpty }

    /// The prescription to send; nil once every step is gone, which clears it.
    var json: JSONValue? {
        guard !blocks.isEmpty else { return nil }
        var object = preserved
        object["version"] = .number(1)
        object["sport"] = .string(sport)
        object["blocks"] = .array(blocks.map { block in
            switch block {
            case .step(let step):
                .object(["kind": .string("step"), "step": step.json])
            case .repeated(_, let iterations, let steps):
                .object(["kind": .string("repeat"), "iterations": .number(Double(iterations)), "steps": .array(steps.map(\.json))])
            }
        })
        return .object(object)
    }

    /// The steps in words, for the written déroulé a creation needs (the server asks for one):
    /// « 15 min échauffement, 5 × (3 min effort, 90 s récupération), 10 min retour au calme ».
    var summary: String {
        blocks.map { block in
            switch block {
            case .step(let step): step.summary
            case .repeated(_, let iterations, let steps):
                "\(iterations) × (\(steps.map(\.summary).joined(separator: ", ")))"
            }
        }
        .joined(separator: ", ")
    }

    /// The steps as the drawer reads them, for the session shown until the server's copy comes back.
    var breakdown: V1PlannedSessionBreakdown {
        var rows: [V1PlannedSessionStep] = []
        for (blockIndex, block) in blocks.enumerated() {
            switch block {
            case .step(let step):
                rows.append(step.row(key: "\(blockIndex)", group: nil, repeatCount: 1))
            case .repeated(_, let iterations, let steps):
                for (stepIndex, step) in steps.enumerated() {
                    rows.append(step.row(key: "\(blockIndex)-\(stepIndex)", group: "\(blockIndex)", repeatCount: iterations))
                }
            }
        }
        return V1PlannedSessionBreakdown(steps: rows)
    }

    // MARK: - Edits

    mutating func setIterations(_ iterations: Int, ofBlock id: UUID) {
        guard let index = blocks.firstIndex(where: { $0.id == id }),
              case .repeated(let blockId, _, let steps) = blocks[index] else { return }
        blocks[index] = .repeated(id: blockId, iterations: Self.clamped(iterations), steps: steps)
    }

    /// Adds a step at the end, or as the last step of the repeat `id`; false when Garmin's limits are reached.
    @discardableResult
    mutating func append(_ step: EnduranceStepDraft, toRepeat id: UUID? = nil) -> Bool {
        if let id, let index = blocks.firstIndex(where: { $0.id == id }), case .repeated(let blockId, let iterations, var steps) = blocks[index] {
            guard steps.count < Self.maxStepsInRepeat else { return false }
            steps.append(step)
            blocks[index] = .repeated(id: blockId, iterations: iterations, steps: steps)
            return true
        }
        guard blocks.count < Self.maxBlocks else { return false }
        blocks.append(.step(step))
        return true
    }

    /// Replaces the step of the same id, wherever it sits.
    mutating func update(_ step: EnduranceStepDraft) {
        blocks = blocks.map { block in
            switch block {
            case .step(let current) where current.id == step.id: .step(step)
            case .repeated(let id, let iterations, let steps):
                .repeated(id: id, iterations: iterations, steps: steps.map { $0.id == step.id ? step : $0 })
            default: block
            }
        }
    }

    /// Takes the step out; a repeat left with no step goes with it.
    mutating func remove(stepId: UUID) {
        blocks = blocks.compactMap { block in
            switch block {
            case .step(let step): step.id == stepId ? nil : block
            case .repeated(let id, let iterations, let steps):
                steps.count == 1 && steps[0].id == stepId
                    ? nil
                    : .repeated(id: id, iterations: iterations, steps: steps.filter { $0.id != stepId })
            }
        }
    }

    private static func clamped(_ iterations: Int) -> Int {
        min(max(iterations, iterationsRange.lowerBound), iterationsRange.upperBound)
    }
}

/// One step: what kind of effort, and how it ends — a time, a distance, or the lap button.
struct EnduranceStepDraft: Identifiable, Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case warmup, interval, recovery, rest, cooldown

        var id: String { rawValue }

        var label: String {
            switch self {
            case .warmup: String(localized: "Échauffement")
            case .interval: String(localized: "Effort")
            case .recovery: String(localized: "Récupération")
            case .rest: String(localized: "Repos")
            case .cooldown: String(localized: "Retour au calme")
            }
        }
    }

    enum Length: Equatable {
        case time(seconds: Int)
        case distance(meters: Int)
        case lap
    }

    let id: UUID
    var kind: Kind
    var length: Length
    /// The server's name for the step (« Bloc », « Récup »), display only; nil once its kind changes.
    var name: String?
    /// The resolved target the breakdown gave for this step; display only.
    var targetText: String?
    private var preserved: [String: JSONValue]

    static let secondsRange = 5...(6 * 3600)
    static let metersRange = 25...200_000

    init(id: UUID = UUID(), kind: Kind, length: Length, name: String? = nil, targetText: String? = nil) {
        self.id = id
        self.kind = kind
        self.length = length
        self.name = name
        self.targetText = targetText
        preserved = ["target": .object(["metric": .string("none")])]
    }

    init?(json: JSONValue?, read: V1PlannedSessionStep?) {
        guard case .object(var object)? = json,
              let kind = object["kind"]?.string.flatMap(Kind.init(rawValue:)),
              let duration = object["duration"]
        else { return nil }
        switch duration["type"]?.string {
        case "time": length = .time(seconds: Int(duration["seconds"]?.number ?? 60))
        case "distance": length = .distance(meters: Int(duration["meters"]?.number ?? 1000))
        case "lap": length = .lap
        default: return nil
        }
        object["kind"] = nil
        object["duration"] = nil
        if object["target"] == nil { object["target"] = .object(["metric": .string("none")]) }
        id = UUID()
        self.kind = kind
        name = read?.label
        targetText = read?.target
        preserved = object
    }

    var json: JSONValue {
        var object = preserved
        object["kind"] = .string(kind.rawValue)
        object["duration"] = switch length {
        case .time(let seconds): .object(["type": .string("time"), "seconds": .number(Double(seconds))])
        case .distance(let meters): .object(["type": .string("distance"), "meters": .number(Double(meters))])
        case .lap: .object(["type": .string("lap")])
        }
        return .object(object)
    }

    /// What the line says: the server's name, else the kind.
    var displayName: String { name ?? kind.label }

    func row(key: String, group: String?, repeatCount: Int) -> V1PlannedSessionStep {
        V1PlannedSessionStep(
            key: key, label: displayName, detail: lengthText, target: targetText,
            group: group, repeatCount: repeatCount, notes: preserved["notes"]?.string
        )
    }

    /// « 3 min », « 400 m », « Au tour ».
    var lengthText: String {
        switch length {
        case .time(let seconds): EnduranceStepFormat.time(seconds)
        case .distance(let meters): EnduranceStepFormat.distance(meters)
        case .lap: String(localized: "Au tour")
        }
    }

    var summary: String {
        length == .lap ? "\(kind.label.lowercased()) (\(lengthText.lowercased()))" : "\(lengthText) \(kind.label.lowercased())"
    }

    /// Ignores the display-only target text: the same step read twice is the same step.
    static func == (lhs: EnduranceStepDraft, rhs: EnduranceStepDraft) -> Bool {
        lhs.id == rhs.id && lhs.kind == rhs.kind && lhs.length == rhs.length && lhs.preserved == rhs.preserved
    }
}

enum EnduranceStepFormat {
    /// « 90 s », « 3 min », « 1 min 15 », « 1 h 05 » — units the two languages share.
    static func time(_ seconds: Int) -> String {
        if seconds < 60 || seconds == 90 { return "\(seconds) s" }
        let minutes = seconds / 60
        let rest = seconds % 60
        if minutes >= 60 { return PlannedSessionFormat.duration(minutes) }
        return rest == 0 ? "\(minutes) min" : "\(minutes) min \(String(format: "%02d", rest))"
    }

    /// « 400 m », « 2 km », « 2,5 km ».
    static func distance(_ meters: Int) -> String {
        if meters < 1000 { return "\(meters) m" }
        let km = Double(meters) / 1000
        let figure = km.rounded() == km
            ? "\(Int(km))"
            : km.formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))
        return "\(figure) km"
    }

    /// The next length a − or + gives: 15 s steps under 5 min, 1 min under an hour, 5 min beyond;
    /// 25 m under 1 km (a pool length), 100 m under 10 km, 1 km beyond.
    static func stepped(_ length: EnduranceStepDraft.Length, by direction: Int) -> EnduranceStepDraft.Length {
        switch length {
        case .time(let seconds):
            let step = seconds < 300 || (seconds == 300 && direction < 0) ? 15 : seconds < 3600 || (seconds == 3600 && direction < 0) ? 60 : 300
            let next = seconds + direction * step
            return .time(seconds: min(max(next, EnduranceStepDraft.secondsRange.lowerBound), EnduranceStepDraft.secondsRange.upperBound))
        case .distance(let meters):
            let step = meters < 1000 || (meters == 1000 && direction < 0) ? 25 : meters < 10_000 || (meters == 10_000 && direction < 0) ? 100 : 1000
            let next = meters + direction * step
            return .distance(meters: min(max(next, EnduranceStepDraft.metersRange.lowerBound), EnduranceStepDraft.metersRange.upperBound))
        case .lap:
            return .lap
        }
    }
}
