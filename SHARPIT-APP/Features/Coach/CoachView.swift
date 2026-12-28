import ClerkKit
import SwiftData
import SwiftUI
import UIKit

/// Text put on the pasteboard — labeled turns so a paste reads as a conversation.
enum CoachMessageCopy {
    static func plainText(of message: CoachMessage) -> String {
        let assembled = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !assembled.isEmpty { return message.text }
        return CoachSegment.segments(of: message).compactMap { segment -> String? in
            if case .text(_, let text) = segment {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : text
            }
            return nil
        }.joined(separator: "\n\n")
    }

    static func roleLabel(for message: CoachMessage) -> String {
        message.role == .user ? String(localized: "Moi") : String(localized: "Coach")
    }

    /// « Coach\n… » / « Moi\n… » — what selection and long-press put on the pasteboard.
    static func labeledTurn(_ message: CoachMessage) -> String {
        let body = plainText(of: message).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return "" }
        return "\(roleLabel(for: message))\n\(body)"
    }

    static func labeledTranscript(messages: [CoachMessage]) -> String {
        messages.compactMap { turn -> String? in
            let labeled = labeledTurn(turn)
            return labeled.isEmpty ? nil : labeled
        }.joined(separator: "\n\n")
    }
}

/// A coach turn read in order: its prose, its proposals and its cards where the coach made them.
/// Consecutive text parts read as one; reasoning, steps and read-only tools are not shown.
nonisolated enum CoachSegment: Identifiable, Equatable {
    case text(id: String, String)
    case proposal(CoachProposal)
    case foodLog(CoachFoodLogProposal)
    case workout(id: String, CoachWorkout)
    case followUps(id: String, [String])
    case questions(id: String, CoachQuestions)
    case dataCard(id: String, CoachDataCard)
    case meal(id: String, CoachMeal)

    var id: String {
        switch self {
        case .text(let id, _): id
        case .proposal(let proposal): "proposal-\(proposal.id)"
        case .foodLog(let proposal): "food-\(proposal.id)"
        case .workout(let id, _): "workout-\(id)"
        case .followUps(let id, _): "follow-ups-\(id)"
        case .questions(let id, _): "questions-\(id)"
        case .dataCard(let id, _): "data-card-\(id)"
        case .meal(let id, _): "meal-\(id)"
        }
    }

    static func segments(of message: CoachMessage) -> [CoachSegment] {
        guard let parts = message.parts else {
            return message.text.isEmpty ? [] : [.text(id: "text-0", message.text)]
        }
        var segments: [CoachSegment] = []
        var pending: [String] = []
        func flush() {
            guard !pending.isEmpty else { return }
            segments.append(.text(id: "text-\(segments.count)", pending.joined(separator: "\n\n")))
            pending = []
        }
        for part in parts {
            if part["type"]?.string == "text", let text = part["text"]?.string, !text.isEmpty {
                pending.append(text)
            } else if let meal = CoachMeal(part: part) {
                flush()
                segments.append(.meal(id: part["id"]?.string ?? "\(segments.count)", meal))
            } else if let food = CoachFoodLogProposal(part: part) {
                flush()
                segments.append(.foodLog(food))
            } else if let proposal = CoachProposal(part: part) {
                flush()
                segments.append(.proposal(proposal))
            } else if let workout = CoachWorkout(part: part) {
                flush()
                segments.append(.workout(id: part["toolCallId"]?.string ?? "\(segments.count)", workout))
            } else if let card = CoachDataCard(part: part) {
                flush()
                segments.append(.dataCard(id: part["toolCallId"]?.string ?? part["id"]?.string ?? "\(segments.count)", card))
            } else if let questions = CoachQuestions(part: part) {
                flush()
                segments.append(.questions(id: part["toolCallId"]?.string ?? "\(segments.count)", questions))
            } else if let followUps = CoachFollowUps(part: part) {
                flush()
                segments.append(.followUps(id: part["toolCallId"]?.string ?? "\(segments.count)", followUps.suggestions))
            }
        }
        flush()
        return segments
    }
}

/// How the coach thread is laid out: the turns before, and the one under way — from the last
/// question on — which fills the screen so the question can rise to its top.
struct CoachThreadLayout {
    let earlier: [CoachMessage]
    let current: [CoachMessage]

    init(messages: [CoachMessage]) {
        guard let lastQuestion = messages.lastIndex(where: { $0.role == .user }) else {
            earlier = messages
            current = []
            return
        }
        earlier = Array(messages[..<lastQuestion])
        current = Array(messages[lastQuestion...])
    }

    /// The id of the turn under way, from its question's: the container a sent question rises with.
    static func turnId(_ questionId: String?) -> String {
        "turn-\(questionId ?? "none")"
    }

    /// The id of the thread's last line, which the arrow down scrolls to.
    static let endId = "thread-end"

    /// Past this many points below the screen, the answer has run out of sight.
    static let jumpThreshold: CGFloat = 24

    /// Whether the arrow down shows: the thread goes on below what the screen shows.
    static func showsJumpToLatest(contentHeight: CGFloat, visibleBottom: CGFloat) -> Bool {
        contentHeight - visibleBottom > jumpThreshold
    }
}
