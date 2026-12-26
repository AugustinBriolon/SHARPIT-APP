import SwiftUI

/// What re-reads a note: its words and the athlete's answer. A new value cancels the pause being
/// waited, never a reading in flight (`NoteKindReader`).
nonisolated struct NoteReading: Equatable {
    let text: String
    let preference: OnDeviceSuggestionsPreference
}

extension MemoryEntryDraft {
    /// A free note moved to a kind with its own form: the words go on as the note, the rest of
    /// the form (where it hurts, the dates, the effect on the plan) is the athlete's to fill.
    init(reclassifying source: MemoryEntryDraft, as kind: CoachMemoryType) {
        self.init(type: kind)
        note = source.note
    }
}

/// Asked once, the first time a free note is long enough to be read on an eligible iPhone.
/// It states the consent in full (ADR 0026 keeps consent text): what is read, where, and that
/// nothing leaves the iPhone. The answer can be changed in Réglages › Confidentialité.
struct NoteSuggestionsConsent: View {
    let onAnswer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            Text("Ranger tes notes avec Apple Intelligence ?")
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
            Text(OnDeviceSuggestionsCopy.detail)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: SharpitSpacing.xs) {
                Button { onAnswer(false) } label: { Text("Non merci").frame(maxWidth: .infinity) }
                    .buttonStyle(CliniqueButtonStyle(kind: .outline))
                Button { onAnswer(true) } label: { Text("Activer").frame(maxWidth: .infinity) }
                    .buttonStyle(CliniqueButtonStyle(kind: .primary))
            }
        }
        .padding(.top, SharpitSpacing.xxs)
    }
}

/// The model's reading of a note: a « suggéré » pill, what it looks like, and the one action
/// that moves it. Nothing happens unless the athlete taps.
struct NoteKindSuggestionRow: View {
    let kind: CoachMemoryType
    let onAccept: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
                CliniqueStatusPill(String(localized: "suggéré"), status: .unknown)
                Text(NoteKindSuggestionPolicy.headline(kind))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: onAccept) {
                Label(NoteKindSuggestionPolicy.action(kind), systemImage: kind.symbol)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .outline))
        }
    }
}

/// While the model reads, what it does, in slate (HIG, Generative AI: specific feedback, not
/// « Processing… »); the field's Apple Intelligence edge carries the motion.
struct NoteReadingLine: View {
    var body: some View {
        Text("Apple Intelligence lit ta note sur l'iPhone…")
            .font(SharpitTypography.meta)
            .foregroundStyle(SharpitColor.slate)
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
        String(localized: "Ta note est lue sur l'iPhone pour proposer de la ranger en blessure, déplacement ou contrainte, et le nom d'un plat pour choisir son image. Rien n'est envoyé.")
    }

    /// What the athlete can do while the model is not ready, or nil when there is nothing to do:
    /// ready, the switch shows instead; on an iPhone without Apple Intelligence, nothing is promised.
    static func pending(_ state: OnDeviceModelState) -> String? {
        switch state {
        case .notEnabled:
            String(localized: "Active Apple Intelligence dans Réglages › Apple Intelligence et Siri : SharpIt repérera une blessure, un déplacement ou une contrainte dans tes notes, sans rien envoyer.")
        case .downloading:
            String(localized: "Apple Intelligence se télécharge sur ton iPhone. Les suggestions arrivent dès qu'il est prêt.")
        case .ready, .unsupported:
            nil
        }
    }
}
