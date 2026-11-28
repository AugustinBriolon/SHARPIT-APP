import SwiftUI

/// « Réordonner les exercices »: the session's exercises as a list held in edit mode, each moved
/// by its handle; a move reaches the session at once, so closing keeps it.
struct ExerciseReorderSheet: View {
    @State private var names: [String]
    let onMove: (IndexSet, Int) -> Void
    @Environment(\.dismiss) private var dismiss

    init(names: [String], onMove: @escaping (IndexSet, Int) -> Void) {
        _names = State(initialValue: names)
        self.onMove = onMove
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(names, id: \.self) { name in
                    Text(name)
                        .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                }
                .onMove { source, destination in
                    names.move(fromOffsets: source, toOffset: destination)
                    onMove(source, destination)
                }
            }
            .environment(\.editMode, .constant(.active))
            .sharpitGroupedList()
            .navigationTitle("Réordonner les exercices")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Terminé") { dismiss() }
                }
            }
        }
        .sharpitSheet()
    }
}
