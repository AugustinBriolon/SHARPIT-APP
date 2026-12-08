import SwiftUI

/// What re-reads a note: its words and the athlete's answer. A new value cancels the reading
/// in flight, so only the last pause in typing is read.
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

/// While the model reads: a small spinner and what it does, in slate. No sparkle, no shimmer.
struct NoteReadingLine: View {
    var body: some View {
        HStack(spacing: SharpitSpacing.xs) {
            ProgressView().controlSize(.mini)
            Text("Lecture de ta note sur l'iPhone…")
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The words of the on-device consent, shared by the note form and Réglages › Confidentialité.
nonisolated enum OnDeviceSuggestionsCopy {
    static var title: String { String(localized: "Suggestions Apple Intelligence") }
    static var detail: String {
        String(localized: "Ta note est lue sur l'iPhone pour proposer de la ranger en blessure, déplacement ou contrainte. Rien n'est envoyé.")
    }
}
