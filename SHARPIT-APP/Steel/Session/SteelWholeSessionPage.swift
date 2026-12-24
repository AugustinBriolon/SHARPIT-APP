import SwiftUI

/// Everything a session holds, in the shipped form: its sport, its title, its words, and the rest. It
/// starts from what the page shows, a change not yet kept included.
struct SteelWholeSessionPage: View {
    let original: PlannedSessionDraft
    let load: Double?
    let keep: (PlannedSessionDraft) -> Void

    @State private var draft: PlannedSessionDraft
    private let shown: PlannedSessionDraft
    @Environment(\.dismiss) private var dismiss

    init(original: PlannedSessionDraft, shown: PlannedSessionDraft, load: Double?, keep: @escaping (PlannedSessionDraft) -> Void) {
        self.original = original
        self.shown = shown
        self.load = load
        self.keep = keep
        _draft = State(initialValue: shown)
    }

    private var requirement: String? { draft.missingRequirement(editing: original) }

    var body: some View {
        PlannedSessionFormContent(draft: $draft, original: original, requirement: requirement, failure: nil, load: load)
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(draft != shown)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        keep(draft)
                        dismiss()
                    }
                    .disabled(draft == original || requirement != nil)
                }
            }
    }
}
