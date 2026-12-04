import ActivityKit
import Foundation

/// Live Activity for a coach turn the athlete left mid-reply.
///
/// `nonisolated`: ActivityKit updates off the main actor; default main-actor isolation
/// would trap the conformance in `@concurrent` contexts.
nonisolated struct CoachReplyAttributes: ActivityAttributes {
    var conversationId: String
    /// The athlete's question, kept on top so the answer reads against it. Optional: an
    /// activity started by an older build still decodes.
    var question: String?

    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var phase: Phase
        var preview: String
        /// What the coach has read so far, in the words of the thread's activity line.
        var steps: [Step]?

        init(phase: Phase, preview: String = "", steps: [Step]? = nil) {
            self.phase = phase
            self.preview = preview
            self.steps = steps
        }
    }

    /// One read of the coach's: « Lecture de ton plan », done or under way.
    nonisolated struct Step: Codable, Hashable, Sendable {
        var label: String
        var done: Bool
    }

    nonisolated enum Phase: String, Codable, Hashable, Sendable {
        case replying, ready, failed
    }

    init(conversationId: String, question: String? = nil) {
        self.conversationId = conversationId
        self.question = question
    }
}

/// One short lock-screen line from the coach's answer.
nonisolated enum CoachReplyPreview {
    static let maxLength = 80
    /// The lock screen shows the last three reads: more would push the question off.
    static let maxSteps = 3

    /// The answer's first sentence, which leads — the coach's prompt opens on its verdict — and
    /// what follows it, quieter. A first sentence past the limit is the whole preview.
    static func verdict(from preview: String) -> (lead: String, rest: String?) {
        let text = preview.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let end = text.firstIndex(where: { ".!?".contains($0) }) else { return (text, nil) }
        let lead = String(text[...end])
        let rest = text[text.index(after: end)...].trimmingCharacters(in: .whitespaces)
        return (lead, rest.isEmpty ? nil : rest)
    }

    /// A question as one line on the lock screen, quoted.
    static func question(_ text: String?, max: Int = 70) -> String? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return "« \(line(from: text, max: max)) »"
    }

    static func line(from text: String, max: Int = maxLength) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > max else { return collapsed }
        let end = collapsed.index(collapsed.startIndex, offsetBy: max - 1)
        return String(collapsed[..<end]) + "…"
    }
}

/// French copy on the Live Activity surfaces.
nonisolated enum CoachReplyLiveActivityCopy {
    static let title = String(localized: "Coach")

    /// The state in a few words; the reply's first line, when there is one, sits under it.
    static func headline(phase: CoachReplyAttributes.Phase) -> String {
        switch phase {
        case .replying: String(localized: "Coach · réfléchit")
        case .ready: String(localized: "Coach · réponse prête")
        case .failed: String(localized: "Coach · réponse interrompue")
        }
    }

    /// What goes under the headline: the reply's start once ready, the way back once failed.
    static func detail(phase: CoachReplyAttributes.Phase, preview: String) -> String? {
        switch phase {
        case .replying: nil
        case .ready: preview.isEmpty ? nil : preview
        case .failed: String(localized: "La connexion a coupé avant la fin.")
        }
    }
}

/// Whether a Live Activity may start for this turn — pure, so the rules are tested.
nonisolated enum CoachReplyLiveActivityGate {
    static func shouldStart(
        isReplying: Bool,
        preferenceEnabled: Bool,
        activitiesEnabled: Bool
    ) -> Bool {
        isReplying && preferenceEnabled && activitiesEnabled
    }
}
