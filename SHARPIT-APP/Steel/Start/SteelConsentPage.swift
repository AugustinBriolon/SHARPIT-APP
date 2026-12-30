import SwiftUI

/// The consents owed again: a new version of the documents, or the health data withdrawn. Nothing opens
/// before them.
struct SteelConsentPage: View {
    let reason: V1PrivacyConsents.WallReason
    let client: any PrivacyConsentServing
    let tokenProvider: () async throws -> String
    let accepted: (V1PrivacyConsents) async -> Void

    @State private var terms = false
    @State private var privacy = false
    @State private var health = false
    @State private var coach: Bool
    @State private var isSaving = false
    @State private var error: String?

    init(
        reason: V1PrivacyConsents.WallReason, initial: V1PrivacyConsents?, client: any PrivacyConsentServing,
        tokenProvider: @escaping () async throws -> String, accepted: @escaping (V1PrivacyConsents) async -> Void
    ) {
        (self.reason, self.client, self.tokenProvider, self.accepted) = (reason, client, tokenProvider, accepted)
        // What was already given stays given: this page never withdraws anything.
        _coach = State(initialValue: initial?.hasAIConsent ?? false)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SteelQuestion(title: String(localized: "Avant de continuer"), note: said)
                    SteelHead(title: String(localized: "Nécessaires pour utiliser SharpIt")).padding(.top, SharpitSpacing.xl).padding(.bottom, 10)
                    VStack(spacing: 14) {
                        SteelConsentLine(isOn: $terms, name: LegalDocument.terms.title, note: String(localized: "À lire ci-dessous"), symbol: "doc.text.fill", ink: .indigo)
                        SteelConsentLine(isOn: $privacy, name: LegalDocument.privacy.title, note: String(localized: "À lire ci-dessous"), symbol: "hand.raised.fill", ink: .azure)
                        SteelConsentLine(
                            isOn: $health, name: String(localized: "Traitement de mes données de santé"),
                            note: String(localized: "Sommeil, fréquence cardiaque, poids, analyses : pour lire ta forme."), symbol: "heart.fill", ink: .rose
                        )
                    }
                    SteelHead(title: String(localized: "Facultatifs, modifiables à tout moment")).padding(.top, SharpitSpacing.xl).padding(.bottom, 10)
                    SteelConsentLine(
                        isOn: $coach, name: String(localized: "Lecture par l'IA du coach"),
                        note: String(localized: "Sans elle : tes données et ton plan, sans coach ni ajustements."), symbol: "bubble.left.fill", ink: .indigo
                    )
                    SteelLegalLinks().padding(.top, SharpitSpacing.lg)
                    Text(PrivacyCopy.healthDisclaimer).font(SteelType.note).foregroundStyle(SharpitColor.slate).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm)
                }
                .steelColumn()
                .padding(.top, SharpitSpacing.lg)
                .padding(.bottom, 24)
            }
            .steelOverFoot()
            VStack(spacing: 0) {
                if let error { Text(error).font(SteelType.note).padding(.bottom, 10) }
                Button {
                    withAnimation(.smooth) { (terms, privacy, health, coach) = (true, true, true, true) }
                    Task { await save() }
                } label: { if isSaving { ProgressView() } else { Text("Tout accepter") } }
                    .buttonStyle(.steelTempered).disabled(isSaving)
                Button { Task { await save() } } label: {
                    Text(reason == .healthWithdrawn ? "Réactiver avec ma sélection" : "Continuer avec ma sélection")
                        .font(SteelType.font(16, weight: .medium)).frame(maxWidth: .infinity, minHeight: 50).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(!canSave).opacity(canSave ? 1 : 0.45)
            }
            .steelColumn()
            .padding(.top, SharpitSpacing.sm)
        }
        .steelPage()
    }

    private var canSave: Bool { terms && privacy && health && !isSaving }

    private var said: String {
        switch reason {
        case .healthWithdrawn:
            String(localized: "Tu as retiré ton consentement pour les données de santé. Résumé et les traitements physiologiques restent bloqués tant que tu ne le réactives pas.")
        case .documents:
            String(localized: "Tes données de santé restent à toi. Voici ce que tu acceptes, point par point.")
        }
    }

    private func save() async {
        guard canSave else { return }
        (isSaving, error) = (true, nil)
        defer { isSaving = false }
        do {
            await accepted(try await client.updateConsents(.wall(ai: coach), token: try await tokenProvider()))
        } catch SharpitAPIError.unauthorized {
            error = String(localized: "Session expirée. Reconnecte-toi.")
        } catch {
            self.error = String(localized: "Enregistrement impossible. Réessaie.")
        }
    }
}

/// One sentence and what to do about it, where the app cannot open: the account cannot be read, or its
/// session has ended.
struct SteelStopPage: View {
    let title: String
    let note: String
    let action: String
    let act: () -> Void
    var other: (title: String, act: () -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            SteelKnot(size: 76, isStill: true).padding(.leading, -8)
            SteelSentence(title, size: 34).padding(.top, SharpitSpacing.md)
            Text(note).font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xs)
            Spacer()
            Button(action, action: act).buttonStyle(.steelTempered)
            if let other {
                Button(action: other.act) { Text(other.title).font(SteelType.font(16, weight: .medium)).frame(maxWidth: .infinity, minHeight: 56).contentShape(.rect) }.buttonStyle(.plain)
            }
        }
        .steelColumn()
        .padding(.bottom, 8)
        .steelPage()
    }
}
