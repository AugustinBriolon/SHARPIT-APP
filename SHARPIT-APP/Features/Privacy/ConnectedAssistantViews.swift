import SwiftUI

/// One assistant connected through the MCP connector (SHARPIT ADR-167): its mark, its name and
/// last use, and the trash that asks to remove it. Shared by Confidentialité and Connexions.
struct ConnectedAssistantRow: View {
    let assistant: V1ConnectedAssistant
    let isRevoking: Bool
    let isLocked: Bool
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            if let logo = ConnectedAssistantReadout.logo(assistant) {
                ProviderLogo(provider: logo)
            } else {
                SharpitRowIcon.tile("link")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(assistant.name)
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                Text(ConnectedAssistantReadout.lastUsed(assistant))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isRevoking {
                ProgressView().controlSize(.small)
            } else {
                Button(action: onRemove) {
                    Image(systemName: "trash")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(SharpitColor.foreground)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(ConnectedAssistantReadout.confirmationTitle(assistant))
                .disabled(isLocked)
            }
        }
    }
}

/// An assistant not connected yet: its mark and the address to paste into its settings.
struct AssistantInvitationRow: View {
    let provider: ProviderLogo.Provider
    let onCopy: () -> Void

    var body: some View {
        // The address button sits under the words: beside them it squeezed the disclosure into
        // a column of eight short lines.
        HStack(alignment: .top, spacing: SharpitSpacing.sm) {
            ProviderLogo(provider: provider)
            VStack(alignment: .leading, spacing: 2) {
                Text(ConnectedAssistantReadout.name(of: provider))
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                Text(String(localized: "Colle l'adresse du connecteur dans les réglages de \(ConnectedAssistantReadout.name(of: provider))."))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
                // Said before the address is copied (App Review 5.1.2(i): sharing with a
                // third-party AI is disclosed up front; consent is then given on the sign-in).
                Text(String(localized: "Il pourra lire tes séances, ton plan et tes données de santé, hors analyses de sang. Ce qu'il en fait suit sa propre politique de confidentialité."))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Copier l'adresse", action: onCopy)
                    .buttonStyle(CliniqueButtonStyle(kind: .outline))
                    .padding(.top, SharpitSpacing.xs)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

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
