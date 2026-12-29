import SwiftUI

extension MemoryEntryDraft {
    /// A free note moved to a kind with its own form: the words go on as the note, the rest of
    /// the form (where it hurts, the dates, the effect on the plan) is the athlete's to fill.
    init(reclassifying source: MemoryEntryDraft, as kind: CoachMemoryType) {
        self.init(type: kind)
        note = source.note
    }
}

/// The words of the on-device consent, shared by the note form and Réglages › Confidentialité.
nonisolated enum OnDeviceSuggestionsCopy {
    static var title: String { String(localized: "Suggestions Apple Intelligence") }
    static var detail: String {
        String(localized: "Ta note est lue sur l'iPhone pour proposer de la ranger en blessure, déplacement ou contrainte. Rien n'est envoyé.")
    }

    /// The switch of the new pages, where the model also chooses a food's picture.
    static var steelDetail: String {
        String(localized: "Ta note est lue sur ton appareil pour proposer de la ranger en blessure, déplacement ou contrainte, et le nom d'un plat pour choisir son image. Rien n'est envoyé.")
    }

    /// What the athlete can do while the model is not ready, or nil when there is nothing to do:
    /// ready, the switch shows instead; on an iPhone without Apple Intelligence, nothing is promised.
    static func pending(_ state: OnDeviceModelState) -> String? {
        switch state {
        case .notEnabled:
            String(localized: "Active Apple Intelligence dans Réglages › Apple Intelligence et Siri : SharpIt repérera une blessure, un déplacement ou une contrainte dans tes notes, sans rien envoyer.")
        case .downloading:
            String(localized: "Apple Intelligence se télécharge sur ton appareil. Les suggestions arrivent dès qu'il est prêt.")
        case .ready, .unsupported:
            nil
        }
    }
}
