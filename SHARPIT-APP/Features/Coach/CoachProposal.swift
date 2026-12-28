import SwiftUI

/// A calendar change the coach proposed, as the thread shows it — the web's
/// `coach-tool-approval-helpers.tsx` and `tool-activity.tsx`, worded the same.
nonisolated struct CoachProposal: Equatable, Identifiable {
    enum Status: Equatable {
        /// Waiting for Valider or Refuser.
        case awaiting(approvalId: String)
        /// Validated, and on its way to the server.
        case accepted
        case refused
        /// Carried out by the server.
        case applied
        case failed(String)
        /// Still being written by the coach.
        case drafting
    }

    let id: String
    let toolType: String
    let status: Status
    let headline: String
    let date: String?
    let intentLine: String?
    let steps: [String]
    /// The day the change bears on, to open the plan there once it is carried out.
    let day: Date?

    /// As read from the thread (`init?(part:)`), or built whole by a demo or a test.
    init(id: String, toolType: String, status: Status, headline: String, date: String? = nil, intentLine: String? = nil, steps: [String] = [], day: Date? = nil) {
        self.day = day
        self.id = id
        self.toolType = toolType
        self.status = status
        self.headline = headline
        self.date = date
        self.intentLine = intentLine
        self.steps = steps
    }

    var isDelete: Bool { toolType == "tool-deletePlannedSession" }

    /// « Ajouter une séance », « Modifier une séance »…
    var proposal: String { Self.proposalLabels[toolType] ?? String(localized: "Proposition") }

    /// « Séance ajoutée », « Séance supprimée »…
    var doneLabel: String { Self.doneLabels[toolType] ?? String(localized: "Fait") }

    var symbolName: String {
        switch toolType {
        case "tool-createPlannedSession": "calendar.badge.plus"
        case "tool-createBrickSession": "square.stack.3d.up"
        case "tool-updatePlannedSession": "pencil.line"
        case "tool-deletePlannedSession": "calendar.badge.minus"
        case "tool-setTravelContext": "mappin.and.ellipse"
        case "tool-proposePlaybookAction": "cross.case"
        default: "heart.text.square"
        }
    }

    private static let proposalLabels = [
        "tool-createPlannedSession": String(localized: "Ajouter une séance"),
        "tool-createBrickSession": String(localized: "Ajouter un brick (multisport)"),
        "tool-updatePlannedSession": String(localized: "Modifier une séance"),
        "tool-deletePlannedSession": String(localized: "Supprimer une séance"),
        "tool-setTravelContext": String(localized: "Enregistrer un contexte voyage"),
        "tool-setTrainingConstraint": String(localized: "Enregistrer une contrainte"),
        "tool-proposePlaybookAction": "Action absence / douleur",
    ]

    private static let doneLabels = [
        "tool-createPlannedSession": String(localized: "Séance ajoutée"),
        "tool-createBrickSession": String(localized: "Brick ajouté"),
        "tool-updatePlannedSession": String(localized: "Séance modifiée"),
        "tool-deletePlannedSession": String(localized: "Séance supprimée"),
        "tool-setTravelContext": String(localized: "Contexte voyage enregistré"),
        "tool-setTrainingConstraint": String(localized: "Contrainte enregistrée"),
        "tool-proposePlaybookAction": String(localized: "Action enregistrée"),
    ]

    private static let failureHints = [
        "tool-createPlannedSession": String(localized: "Cette séance n'a pas pu être ajoutée"),
        "tool-createBrickSession": String(localized: "Ce brick n'a pas pu être ajouté"),
        "tool-updatePlannedSession": String(localized: "Cette séance n'a pas pu être modifiée"),
        "tool-deletePlannedSession": String(localized: "Cette séance n'a pas pu être supprimée"),
        "tool-setTravelContext": String(localized: "Ce contexte voyage n'a pas pu être enregistré"),
        "tool-setTrainingConstraint": String(localized: "Cette contrainte n'a pas pu être enregistrée"),
        "tool-proposePlaybookAction": String(localized: "Cette action n'a pas pu être enregistrée"),
    ]

    private static let sportLabels = [
        "RUN": String(localized: "Course"), "BIKE": String(localized: "Vélo"), "SWIM": String(localized: "Natation"), "STRENGTH": String(localized: "Musculation"),
        "TRIATHLON": String(localized: "Triathlon"), "HIKE": String(localized: "Randonnée"), "OTHER": String(localized: "Autre"),
    ]

    private static let playbookActionLabels = [
        "CONTINUE": String(localized: "Continuer"),
        "LIGHTEN": String(localized: "Alléger"),
        "POSTPONE": String(localized: "Reporter"),
        "RESTART": String(localized: "Reprendre progressivement"),
        "PAUSE": String(localized: "Mettre en pause"),
    ]

    /// The French name of a session intensity, as the coach and the generator both show it.
    static let intensityLabels = [
        "RECOVERY": String(localized: "Récupération"), "ENDURANCE": String(localized: "Endurance"), "TEMPO": String(localized: "Tempo"),
        "THRESHOLD": String(localized: "Seuil"), "VO2MAX": "VO2max", "RACE": String(localized: "Compétition"),
    ]

    /// The French name of an endurance step kind, shared with the workout card.
    static let stepKinds = [
        "warmup": String(localized: "Échauffement"), "interval": String(localized: "Travail"), "recovery": String(localized: "Récup"),
        "rest": String(localized: "Repos"), "cooldown": String(localized: "Retour au calme"),
    ]

    private static let maxSteps = 6

    /// Nil for a part that is not a calendar / context proposal (`logFoods` has its own card).
    init?(part: JSONValue) {
        guard let type = part["type"]?.string,
              CoachUIParts.calendarToolTypes.contains(type),
              type != "tool-logFoods",
              // A call refused before it reached the athlete (a tool the turn did not offer, an
              // input the model got wrong) asked nothing of them: no card (SHARPIT-WEBAPP ADR-219).
              !(part["state"]?.string == "output-error" && part["approval"] == nil)
        else { return nil }
        let input = part["input"] ?? .object([:])
        let output = part["output"]

        id = part["toolCallId"]?.string ?? part["approval"]?["id"]?.string ?? type
        toolType = type

        let state = part["state"]?.string ?? ""
        let approval = part["approval"]
        switch state {
        case "approval-requested" where approval?["isAutomatic"] != .bool(true):
            status = .awaiting(approvalId: approval?["id"]?.string ?? "")
        case "approval-responded":
            status = approval?["approved"] == .bool(false) ? .refused : .accepted
        case "output-denied":
            status = .refused
        case "output-available" where output?["ok"] != .bool(false):
            status = .applied
        case "output-available", "output-error":
            let raw = (output?["error"]?.string ?? part["errorText"]?.string)?.trimmingCharacters(in: .whitespaces)
            status = .failed(Self.humanized(raw) ?? Self.failureHints[type] ?? String(localized: "L'opération n'a pas abouti"))
        default:
            status = .drafting
        }

        let title = (output?["title"]?.string ?? input["title"]?.string)?.trimmingCharacters(in: .whitespaces)
        let rawDate = input["date"]?.string ?? output?["date"]?.string
        date = rawDate.map(Self.formattedDate)
        day = rawDate.flatMap { APIDate.day(String($0.prefix(10))) }

        switch type {
        case "tool-deletePlannedSession":
            headline = title.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Séance ciblée")
            intentLine = nil
            steps = []
        case "tool-createBrickSession":
            let legs = input["legs"]?.array ?? []
            headline = title.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Brick multisport")
            intentLine = legs.isEmpty ? nil : "\(legs.count) jambes"
            steps = legs.prefix(Self.maxSteps).map { leg in
                let sport = leg["type"]?.string.flatMap { Self.sportLabels[$0] } ?? String(localized: "Jambe")
                let name = leg["title"]?.string?.trimmingCharacters(in: .whitespaces)
                return [name.flatMap { $0.isEmpty ? nil : $0 } ?? sport, Self.minutes(leg["durationMin"])]
                    .compactMap { $0 }
                    .joined(separator: " · ")
            }
        case "tool-setTravelContext":
            headline = input["locationLabel"]?.string ?? title ?? Self.proposalLabels[type] ?? String(localized: "Proposition")
            intentLine = [input["startDate"]?.string, input["endDate"]?.string]
                .compactMap { $0.map(Self.formattedDate) }
                .joined(separator: " → ")
                .nilIfEmpty
            steps = []
        case "tool-proposePlaybookAction":
            let action = input["action"]?.string.flatMap { Self.playbookActionLabels[$0] }
            headline = input["label"]?.string
                ?? action
                ?? title
                ?? Self.proposalLabels[type]
                ?? String(localized: "Proposition")
            intentLine = input["rationale"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            steps = []
        default:
            headline = title.flatMap { $0.isEmpty ? nil : $0 } ?? Self.proposalLabels[type] ?? String(localized: "Proposition")
            intentLine = Self.intentLine(input)
            steps = Self.steps(input)
        }
    }

    private static func minutes(_ value: JSONValue?) -> String? {
        guard case .number(let minutes) = value else { return nil }
        return "\(Int(minutes)) min"
    }

    private static func intensity(_ value: JSONValue?) -> String? {
        guard let raw = value?.string else { return nil }
        return intensityLabels[raw] ?? raw
    }

    private static func intentLine(_ input: JSONValue) -> String? {
        var parts: [String] = []
        if let sport = input["type"]?.string.flatMap({ sportLabels[$0] }) { parts.append(sport) }
        if let duration = minutes(input["durationMin"]) { parts.append(duration) }
        if let intensity = intensity(input["intensity"]) { parts.append(intensity) }
        if case .number(let load) = input["load"] { parts.append(String(localized: "charge \(Int(load.rounded()))")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Endurance blocks, else the strength sets, else the description's lines.
    private static func steps(_ input: JSONValue) -> [String] {
        let blocks = input["endurancePrescription"]?["blocks"]?.array ?? []
        var lines: [String] = []
        for block in blocks {
            let blockSteps = block["steps"]?.array ?? []
            if case .number(let times) = block["times"], times > 1, !blockSteps.isEmpty {
                lines.append("\(Int(times))× " + blockSteps.map(step).joined(separator: " + "))
            } else {
                lines.append(contentsOf: blockSteps.map(step))
            }
            if lines.count >= maxSteps { break }
        }
        if !lines.isEmpty { return Array(lines.prefix(maxSteps)) }

        let sets = (input["strengthPrescription"]?["sets"]?.array ?? []).sorted {
            orderValue($0) < orderValue($1)
        }
        if !sets.isEmpty {
            return sets.prefix(maxSteps).map { $0["exercise"]?.string?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? String(localized: "Exercice") }
        }

        guard let description = input["description"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !description.isEmpty
        else { return [] }
        let split = description
            .split(whereSeparator: \.isNewline)
            .map { $0.replacingOccurrences(of: #"^[-•*\d.)\s]+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if split.count > 1 { return Array(split.prefix(maxSteps)) }
        return [description.count <= 220 ? description : String(description.prefix(200)).trimmingCharacters(in: .whitespaces) + "…"]
    }

    private static func orderValue(_ set: JSONValue) -> Double {
        if case .number(let order) = set["order"] { return order }
        return 0
    }

    private static func step(_ step: JSONValue) -> String {
        let kind = step["kind"]?.string.map { stepKinds[$0] ?? $0 }
        var duration = minutes(step["minutes"])
        if duration == nil, case .number(let meters) = step["meters"] {
            duration = meters >= 1000 ? "\(formatted(meters / 1000)) km" : "\(Int(meters)) m"
        }
        let parts = [kind, duration, intensity(step["effort"])].compactMap { $0 }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        return step["notes"]?.string?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? String(localized: "Étape")
    }

    private static func formatted(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))" : String(format: "%.1f", value).replacingOccurrences(of: ".", with: AppLanguage.decimalMark)
    }

    /// « 2026-09-26 » → « samedi 26 septembre »; anything else as it came.
    static func formattedDate(_ raw: String) -> String {
        let day = String(raw.prefix(10))
        guard let date = APIDate.day(day) else { return raw }
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        return formatter.string(from: date)
    }

    /// The web's `humanizeToolErrorMessage`: French passes through, English becomes a hint.
    private static func humanized(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let lower = raw.lowercased()
        if lower.hasPrefix("an error occurred") { return String(localized: "L'opération n'a pas abouti") }
        if lower.contains("fetch failed") || lower.contains("network") { return String(localized: "Problème de connexion. Réessaie dans un instant") }
        if lower.contains("timeout") || lower.contains("timed out") { return String(localized: "La requête a pris trop de temps") }
        if raw.range(of: "[àâäéèêëïîôùûüç]", options: [.regularExpression, .caseInsensitive]) != nil { return raw }
        return String(localized: "L'opération n'a pas abouti")
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? { isEmpty ? nil : self }
}
