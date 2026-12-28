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

    /// The tile an entry wears: a pain in the alert family, a note or preference in the coach's violet.
    static func look(_ type: CoachMemoryType) -> (symbol: String, tint: Color) {
        switch type {
        case .injury: ("bandage.fill", CliniqueStatus.alert.foreground)
        default: ("lightbulb.fill", SharpitColor.pillarCoach)
        }
    }

    /// « Retenu le 18 mars »: the section already says the kind.
    @MainActor static func kept(_ entry: CoachMemoryEntry, locale: Locale = SharpitLocale.current) -> String {
        let day = entry.startDate.formatted(.dateTime.day().month(.abbreviated).locale(locale))
        return String(localized: "Retenu le \(day)")
    }

    private static func withoutTag(_ note: String) -> String {
        guard note.hasPrefix("["), let close = note.firstIndex(of: "]") else { return note }
        return note[note.index(after: close)...].trimmingCharacters(in: .whitespaces)
    }
}
