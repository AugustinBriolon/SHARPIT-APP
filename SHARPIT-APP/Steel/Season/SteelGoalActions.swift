import SwiftUI

extension View {
    /// What can be done with a row, under a held finger; nothing opens without choices.
    func steelHold(_ choices: [SteelChoice]) -> some View {
        contextMenu {
            ForEach(choices) { choice in
                Button(choice.title, systemImage: choice.symbol ?? "trash", role: choice.isDestructive ? .destructive : nil, action: choice.action)
            }
        }
    }

    func steelGoalDeletion(isPresented: Binding<Bool>, delete: @escaping () -> Void) -> some View {
        alert("Supprimer cet objectif ?", isPresented: isPresented) {
            Button("Supprimer", role: .destructive, action: delete)
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Tes séances restent. Le plan qui y menait s’arrête.")
        }
    }
}

extension SteelSeasonStore {
    func reaching(_ goal: V1Goal) -> SteelChoice {
        SteelChoice(
            title: goal.achieved ? String(localized: "Pas encore atteint") : String(localized: "C’est atteint"),
            symbol: goal.achieved ? "arrow.uturn.backward" : "checkmark.circle"
        ) { Task { await self.toggleReached(goal) } }
    }
}
