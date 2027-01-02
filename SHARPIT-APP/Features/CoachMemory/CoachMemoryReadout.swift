import SwiftUI

/// How the coach's memory words an entry.
nonisolated enum CoachMemoryReadout {
    /// The note when there is one — it is the athlete's sentence — else the entry's name. A
    /// leading machine tag (« [Playbook CONTINUE] », written by the coach's tool before
    /// 2026-11-30) is not the athlete's to read.
    static func text(_ entry: CoachMemoryEntry) -> String {
        guard let note = entry.note.map(withoutTag), !note.isEmpty else { return entry.displayTitle }
        guard let label = entry.label, !label.isEmpty, label != note else { return note }
        return "\(label) : \(note)"
    }

    private static func withoutTag(_ note: String) -> String {
        guard note.hasPrefix("["), let close = note.firstIndex(of: "]") else { return note }
        return note[note.index(after: close)...].trimmingCharacters(in: .whitespaces)
    }
}
