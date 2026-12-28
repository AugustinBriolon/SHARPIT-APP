import SwiftUI

extension View {
    /// The modal that confirms removing an assistant's access: a centred alert, as every
    /// confirmation of the app.
    func confirmsAssistantRevocation(_ assistant: Binding<V1ConnectedAssistant?>, store: ConnectedAssistantsStore) -> some View {
        alert(
            assistant.wrappedValue.map(ConnectedAssistantReadout.confirmationTitle) ?? "",
            isPresented: Binding(get: { assistant.wrappedValue != nil }, set: { if !$0 { assistant.wrappedValue = nil } }),
            presenting: assistant.wrappedValue
        ) { assistant in
            Button("Retirer l'accès", role: .destructive) { Task { await store.revoke(assistant) } }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("L'assistant ne pourra plus lire tes données SharpIt. Pour le reconnecter, il faudra l'autoriser à nouveau.")
        }
    }
}
