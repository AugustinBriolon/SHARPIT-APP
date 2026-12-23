import ClerkKit
import StoreKit
import SwiftData
import SwiftUI

/// The athlete's data: what may be read, the documents, taking everything away or erasing it.
struct SteelDataPage: View {
    let store: SteelMeStore
    let back: String
    var deletion: any AccountDeletionServing = PrivacyConsentClient()
    var exporter: any PrivacyExporting = PrivacyExportClient()

    @State private var isWithdrawing = false
    @State private var isDeleting = false
    @State private var isManaging = false
    @State private var isBusy = false
    @State private var document: LegalDocument?
    @State private var file: SharpitSharedFile?
    @State private var error: String?
    @AppStorage(OnDeviceSuggestionsPreference.storageKey) private var suggestions: OnDeviceSuggestionsPreference = .undecided
    @Environment(\.noteKindSuggester) private var suggester
    @Environment(AccountGateModel.self) private var gate: AccountGateModel?
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(Clerk.self) private var clerk
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let privacy = store.privacy
        SteelLeaf(small: String(localized: "Tes données"), back: back) {
            head(privacy).padding(.top, 8)
            VStack(spacing: 14) {
                SteelConsentLine(
                    isOn: Binding(get: { privacy.consents?.hasHealthConsent ?? false }, set: { isOn in if isOn { write { $0.healthDataConsent = true } } else { isWithdrawing = true } }),
                    name: String(localized: "Données de santé (requis)"),
                    note: String(localized: "Données de santé / physiologiques (art. 9). Sans ce consentement, l'accès à Résumé est bloqué."), symbol: "heart.fill", ink: .rose
                )
                SteelConsentLine(
                    isOn: Binding(get: { privacy.consents?.hasAIConsent ?? false }, set: { isOn in write { $0.aiProcessingConsent = isOn } }),
                    name: String(localized: "Traitement par IA"),
                    note: String(localized: "Coach et bilans rédigés. Sans ce consentement, les moteurs déterministes restent disponibles."), symbol: "bubble.left.fill", ink: .indigo
                )
                if suggester.isAvailable {
                    SteelConsentLine(isOn: Binding(get: { suggestions == .on }, set: { suggestions = $0 ? .on : .off }), name: OnDeviceSuggestionsCopy.title, note: OnDeviceSuggestionsCopy.detail, symbol: "iphone", ink: .moss)
                }
            }
            .disabled(privacy.phase != .loaded || privacy.isSaving)
            .padding(.top, 20)
            if let said = privacy.saveError ?? error { Text(said).font(SteelType.label).fixedSize(horizontal: false, vertical: true).padding(.top, 14) }
            SteelHead(title: String(localized: "Documents")).padding(.top, 30)
            ForEach(LegalDocument.allCases) { paper in
                Button { document = paper } label: { SteelItem(paper.title, String(localized: "lire"), mark: .init(mark: .symbol(paper.symbol), size: 26)) }.buttonStyle(.plain)
            }
            SteelHead(title: String(localized: "Tout emporter, tout effacer")).padding(.top, 28)
            Button { export() } label: { SteelItem(String(localized: "Exporter mes données"), isBusy ? "…" : String(localized: "un fichier"), mark: .init(mark: .symbol("square.and.arrow.up"), size: 26)) }
                .buttonStyle(.plain).disabled(isBusy)
            Button { isDeleting = true } label: {
                SteelItem(String(localized: "Supprimer mon compte"), note: String(localized: "14 jours pour changer d’avis"), mark: .init(mark: .symbol("trash.fill"), size: 26))
            }
            .buttonStyle(.plain).disabled(isBusy)
            SteelFoldedItem(name: String(localized: "Ce que SharpIt n’est pas")) { Text(PrivacyCopy.healthDisclaimer) }.padding(.top, 14)
            Text(versions).font(SteelType.caption).opacity(0.74).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.top, 12)
        }
        .task { await privacy.load() }
        .sheet(item: $document) { LegalDocumentSheet(document: $0) }
        .sheet(item: $file) { SharpitShareSheet(file: $0).presentationDetents([.medium, .large]).ignoresSafeArea() }
        .manageSubscriptionsSheet(isPresented: $isManaging)
        .alert("Retirer le consentement santé ?", isPresented: $isWithdrawing) {
            Button("Retirer", role: .destructive) { write { $0.healthDataConsent = false } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Résumé et les traitements physiologiques seront bloqués immédiatement. Tu pourras réactiver le consentement sur l'écran dédié.")
        }
        .alert("Supprimer ton compte ?", isPresented: $isDeleting) {
            if renews { Button("Gérer mon abonnement d'abord") { isManaging = true } }
            Button("Supprimer définitivement", role: .destructive) { delete() }
            Button("Annuler", role: .cancel) {}
        } message: { Text(warning) }
    }

    @ViewBuilder
    private func head(_ privacy: PrivacySettingsStore) -> some View {
        switch privacy.phase {
        case .failed(let message):
            SteelWordFlow {
                SteelSentence(message, size: 26)
                GlassWord(String(localized: "réessayer ?"), size: 26) { Task { await privacy.load() } }
            }
        case .unauthorized: SteelSentence(String(localized: "Session expirée. Reconnecte-toi."), size: 26)
        case .loading, .loaded: SteelSentence(String(localized: "Elles sont à toi."), size: 30)
        }
    }

    private var versions: String {
        let accepted = store.privacy.consents?.privacyVersion ?? "—", current = store.privacy.consents?.currentPrivacyVersion ?? "—"
        return String(localized: "Version acceptée : \(accepted) · actuelle : \(current). Contact : augustin.briolon@gmail.com")
    }

    /// What the server kept; the health consent withdrawn brings the consents' page back at once.
    private func write(_ change: (inout PrivacyConsentUpdate) -> Void) {
        var update = PrivacyConsentUpdate()
        change(&update)
        let isWithdrawal = update.healthDataConsent == false
        Task { if let saved = await store.privacy.update(update), isWithdrawal { gate?.consentsChanged(saved) } }
    }

    private func export() {
        (isBusy, error) = (true, nil)
        Task {
            defer { isBusy = false }
            do {
                let data = try await SharpitRetry.run { try await exporter.exportData(token: try await store.tokenProvider()) }
                file = SharpitSharedFile(url: try PrivacyExport.write(data))
            } catch {
                self.error = SharpitErrorGuidance.message(for: error, subject: String(localized: "L'export de tes données"))
            }
        }
    }

    // MARK: - Leaving for good

    private var renews: Bool { pro?.hasRenewingSubscription ?? false }

    private var warning: String {
        let erased = String(localized: "Ton compte sera désactivé immédiatement et tes connexions Strava, Withings et autres révoquées. Tu auras un délai de grâce de 14 jours pour changer d'avis et réactiver ton compte en te reconnectant avant la suppression définitive de toutes tes données.")
        guard renews else { return erased }
        return erased + String(localized: "\n\nTon abonnement SharpIt Pro continue de se renouveler : supprimer ton compte ne l'arrête pas. Annule-le d'abord pour ne plus être facturé.")
    }

    private func delete() {
        (isBusy, error) = (true, nil)
        Task {
            defer { isBusy = false }
            do {
                try await deletion.deleteAccount(token: try await store.tokenProvider())
                LocalAccountData.erase(context: modelContext)
                try? await clerk.auth.signOut()
            } catch {
                self.error = SharpitErrorGuidance.message(for: error, subject: String(localized: "La suppression du compte"))
            }
        }
    }
}

/// A word to whoever makes SharpIt.
struct SteelOpinionPage: View {
    let back: String
    @State private var store: FeedbackStore
    @FocusState private var isWriting: Bool

    init(back: String, tokenProvider: @escaping () async throws -> String) {
        self.back = back
        _store = State(initialValue: FeedbackStore(tokenProvider: tokenProvider))
    }

    var body: some View {
        SteelLeaf(small: String(localized: "Donner un avis"), back: back) {
            if store.isSent {
                SteelSentence(String(localized: "Merci, c’est bien arrivé."), size: 30).padding(.top, 10)
                Text("Je lis chaque avis. Ce qui revient souvent passe en priorité.").steelProse().padding(.top, 8)
                SteelSoftButton(String(localized: "Écrire autre chose")) { store.startOver() }.padding(.top, 24)
            } else {
                SteelSentence(String(localized: "Dis-moi tout."), size: 30).padding(.top, 10)
                TextField("Ton avis", text: $store.message, prompt: Text("Ce matin, la proposition d’allègement…").foregroundStyle(SteelColor.prompt), axis: .vertical)
                    .font(SteelType.row).lineSpacing(3).lineLimit(5...14).focused($isWriting)
                    .padding(18).frame(maxWidth: .infinity, alignment: .topLeading)
                    .background { SteelSlot(isNext: isWriting) }
                    .padding(.top, 18)
                Text("Ton message part avec ton identifiant SharpIt et la version de l’app, rien d’autre.").font(SteelType.note).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
        } action: {
            if store.isSent {
                Spacer(minLength: 0)
            } else {
                Button("Envoyer") {
                    isWriting = false
                    Task { await store.send() }
                }
                .buttonStyle(.steelCold).disabled(!store.canSend)
            }
        }
        .animation(.smooth, value: store.isSent)
    }
}
