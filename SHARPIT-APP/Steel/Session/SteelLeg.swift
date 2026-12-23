import Foundation

/// One stretch of a session to come, as its page reads it: a step, or a set of steps done several times.
struct SteelLeg: Identifiable, Equatable {
    /// Its place in the session.
    var id: Int
    /// What a change is made on; nil when the session's steps cannot be rewritten.
    var block: UUID?
    var name: String
    /// How much: « 22 min », « 5 × 3 min ».
    var dose: String
    /// The band to hold: « 5:20 à 5:38 ».
    var aim: String?
    /// The same band as the server writes it, unit included.
    var target: String?
    var tip: String?
    /// How many times it is done; nil for a plain step.
    var count: Int?
    /// What it is made of, as long as it lasts.
    var stretches: [SteelSession.Stretch]

    var seconds: Double { stretches.reduce(0) { $0 + $1.seconds } }

    /// The same, as it is drawn: twenty seconds of a set would not show in an hour, so each keeps a minute.
    var shape: [SteelSession.Stretch] {
        count == nil ? stretches : stretches.map { .init(seconds: max(60, $0.seconds), effort: $0.effort) }
    }

    var width: Double { shape.reduce(0) { $0 + $1.seconds } }
}

enum SteelLegReading {
    /// The session's steps, from what can be edited when it can, else from the server's own reading.
    static func legs(of item: V1PlannedSessionItem) -> [SteelLeg] {
        legs(of: item, steps: PlannedSessionDraft(session: item).steps)
    }

    /// `told` is the server's own reading when the session carries only the app's, which has no advice.
    static func legs(of item: V1PlannedSessionItem, steps draft: EnduranceStepsDraft?, told: [V1PlannedSessionStep]? = nil) -> [SteelLeg] {
        let rows = told ?? item.breakdown?.steps ?? []
        // A session that is only « Vélo » has no name to give its main stretch.
        let named = SteelSessionReading.titled(item.title, sport: item.activityType).name
        let title = named == item.activityType.label ? "" : named
        let work = SteelSessionReading.effort(of: item.intensity)
        let read = Dictionary(rows.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        let sets: [Batch] = if let draft, !draft.isEmpty {
            draft.blocks.enumerated().map { index, block in
                switch block {
                case .step(let step):
                    Batch(block: block.id, steps: [Step(step, row: read["\(index)-0"] ?? row(named: step, in: rows))], count: nil)
                case .repeated(_, let iterations, let steps):
                    Batch(
                        block: block.id,
                        steps: steps.enumerated().map { Step($1, row: read["\(index)-\($0)"] ?? row(named: $1, in: rows)) },
                        count: iterations
                    )
                }
            }
        } else {
            grouped(rows).map { group in
                Batch(block: nil, steps: group.map(Step.init(row:)), count: group.first.flatMap { $0.repeatCount > 1 ? $0.repeatCount : nil })
            }
        }
        let pace = secondsPerMetre(of: sets, minutes: item.durationMin)
        return sets.enumerated().map { index, set in leg(set, at: index, title: title, work: work, secondsPerMetre: pace) }
    }

    /// The whole session as one line; nil when a step's length is not known, since none is made up.
    static func shape(of legs: [SteelLeg]) -> [SteelSession.Stretch]? {
        guard !legs.isEmpty, legs.allSatisfy({ $0.seconds > 0 }) else { return nil }
        return legs.flatMap(\.shape)
    }

    // MARK: - One leg

    private struct Batch {
        var block: UUID?
        var steps: [Step]
        var count: Int?
    }

    /// A step, whichever of the two readings it comes from.
    private struct Step {
        var kind: EnduranceStepDraft.Kind?
        var label: String
        var length: String?
        var seconds: Double?
        var metres: Double?
        var target: String?
        var notes: String?
        var ceiling: String?
        var feel: String?

        init(_ step: EnduranceStepDraft, row: V1PlannedSessionStep?) {
            kind = step.kind
            label = step.displayName
            length = step.lengthText
            switch step.length {
            case .time(let value): seconds = Double(value)
            case .distance(let value): metres = Double(value)
            case .lap: break
            }
            target = step.targetText
            notes = row?.notes
            ceiling = row?.guideCeiling
            feel = row?.guideFeel
        }

        init(row: V1PlannedSessionStep) {
            kind = row.kind.flatMap(EnduranceStepDraft.Kind.init(rawValue:))
            label = row.label
            length = row.detail
            seconds = row.seconds
            target = row.target
            notes = row.notes
            ceiling = row.guideCeiling
            feel = row.guideFeel
        }

        var isRest: Bool { kind == .recovery || kind == .rest }
    }

    /// The server numbers its rows « block-step ».
    private static func grouped(_ rows: [V1PlannedSessionStep]) -> [[V1PlannedSessionStep]] {
        rows.reduce(into: []) { groups, row in
            if let group = row.group, let last = groups.last?.last, last.group == group {
                groups[groups.count - 1].append(row)
            } else {
                groups.append([row])
            }
        }
    }

    private static func row(named step: EnduranceStepDraft, in rows: [V1PlannedSessionStep]) -> V1PlannedSessionStep? {
        rows.first { $0.label == step.name && $0.target == step.targetText }
    }

    /// What a metre takes, from the time the session is given less the steps already timed.
    private static func secondsPerMetre(of sets: [Batch], minutes: Int?) -> Double? {
        var (timed, metres) = (0.0, 0.0)
        for set in sets {
            let times = Double(set.count ?? 1)
            for step in set.steps {
                timed += (step.seconds ?? 0) * times
                metres += (step.metres ?? 0) * times
            }
        }
        guard metres > 0, let minutes, Double(minutes) * 60 > timed else { return nil }
        return (Double(minutes) * 60 - timed) / metres
    }

    private static func leg(_ set: Batch, at index: Int, title: String, work: Double, secondsPerMetre: Double?) -> SteelLeg {
        let main = set.steps.first { !$0.isRest } ?? set.steps[0]
        let rest = set.steps.first(where: \.isRest)
        let once = set.steps.map { step in
            SteelSession.Stretch(
                seconds: step.seconds ?? step.metres.flatMap { metres in secondsPerMetre.map { metres * $0 } } ?? 0,
                effort: effort(of: step.kind, work: work)
            )
        }
        let isKnown = once.allSatisfy { $0.seconds > 0 }
        return SteelLeg(
            id: index, block: set.block, name: name(of: main, count: set.count, title: title),
            dose: [set.count.map { "\($0) ×" }, main.length ?? main.label].compactMap(\.self).joined(separator: " "),
            aim: main.target.map(aim), target: main.target, tip: tip(for: main, rest: set.count == nil ? nil : rest), count: set.count,
            stretches: isKnown ? (0..<max(1, set.count ?? 1)).flatMap { _ in once } : []
        )
    }

    static func effort(of kind: EnduranceStepDraft.Kind?, work: Double) -> Double {
        switch kind {
        case .interval: work
        case .warmup: 0.38
        case .cooldown, .recovery: 0.32
        case .rest: 0.28
        case nil: min(work, 0.56)
        }
    }

    /// « Bloc » says nothing the page does not show: the stretch that makes the session takes its name.
    private static func name(of step: Step, count: Int?, title: String) -> String {
        guard step.kind == .interval, !step.label.contains(" · ") else { return step.label }
        if count != nil { return (step.seconds ?? 60) <= 30 ? String(localized: "Accélérations") : String(localized: "Blocs") }
        return title.isEmpty || title.count > 18 ? step.label : title
    }

    /// « 5:20–5:38/km » reads « 5:20 à 5:38 »: the sport already says the unit of a pace.
    static func aim(_ target: String) -> String {
        let bare = target.replacingOccurrences(of: #"\s*/\s*(km|100\s*m)$"#, with: "", options: .regularExpression)
        let ends = bare.components(separatedBy: "–").map { $0.trimmingCharacters(in: .whitespaces) }
        guard ends.count == 2 else { return bare }
        return String(localized: "\(ends[0]) à \(ends[1])")
    }

    /// The coach's own words, else the guide: what to feel, and the bound worth respecting.
    private static func tip(for step: Step, rest: Step?) -> String? {
        var parts: [String] = []
        if let notes = step.notes, !notes.isEmpty {
            parts.append(sentence(notes))
        } else {
            let feel = step.feel?.components(separatedBy: " · ") ?? []
            if let words = feel.first(where: { !$0.hasPrefix("RPE") }) { parts.append(sentence(words)) }
            if let effort = feel.first(where: { $0.hasPrefix("RPE") }) {
                parts.append(String(localized: "Effort \(effort.replacingOccurrences(of: "RPE ", with: "").replacingOccurrences(of: "–", with: "-")) sur 10."))
            }
            if let ceiling = step.ceiling { parts.append(sentence(ceiling)) }
        }
        if let length = rest?.length { parts.append(String(localized: "\(length) tranquilles après chacun.")) }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private static func sentence(_ words: String) -> String {
        let said = words.trimmingCharacters(in: .whitespaces).capitalizedFirst
        return said.hasSuffix(".") || said.hasSuffix("!") || said.hasSuffix("?") ? said : said + "."
    }
}
