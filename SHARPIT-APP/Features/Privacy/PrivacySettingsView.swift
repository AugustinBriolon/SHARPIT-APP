import ClerkKit
import Observation
import SwiftData
import StoreKit
import SwiftUI

/// The athlete's consents, read and changed one at a time — the web's privacy settings panel.
@MainActor
@Observable
final class PrivacySettingsStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
        case unauthorized
    }

    private(set) var phase: Phase = .loading
    private(set) var consents: V1PrivacyConsents?
    private(set) var isSaving = false
    private(set) var saveError: String?

    private let client: any PrivacyConsentServing
    private let tokenProvider: () async throws -> String

    init(client: any PrivacyConsentServing, tokenProvider: @escaping () async throws -> String) {
        self.client = client
        self.tokenProvider = tokenProvider
    }

    func load() async {
        do {
            let token = try await tokenProvider()
            consents = try await client.consents(token: token)
            phase = .loaded
        } catch SharpitAPIError.unauthorized {
            phase = .unauthorized
        } catch {
            if consents == nil { phase = .failed(String(localized: "Lecture de tes consentements impossible.")) }
        }
    }

    /// Writes one change and adopts what the server saved. Returns the saved consents, so the
    /// caller can hand a withdrawn health consent to the gate.
    @discardableResult
    func update(_ update: PrivacyConsentUpdate) async -> V1PrivacyConsents? {
        guard !isSaving else { return nil }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do {
            // Consents stay confirmed by the server before they show: the gate reads them.
            let saved = try await SharpitRetry.run {
                try await client.updateConsents(update, token: try await tokenProvider())
            }
            SharpitMotion.run(SharpitMotion.selection) { consents = saved }
            return saved
        } catch SharpitAPIError.unauthorized {
            saveError = String(localized: "Session expirée. Reconnecte-toi.")
        } catch {
            saveError = String(localized: "Enregistrement impossible. Réessaie.")
        }
        return nil
    }
}

/// Moi → Confidentialité: the documents, the required health consent and the optional ones.
///
/// Withdrawing the health consent asks first, then puts the wall back at once — Résumé and the
/// physiological processing stop until it is given again, as on the web.
struct PrivacySettingsView: View {
    @State private var store: PrivacySettingsStore
    @State private var assistants: ConnectedAssistantsStore
    @State private var confirmsRevoke: V1ConnectedAssistant?
    @Environment(AccountGateModel.self) private var gate: AccountGateModel?
    @Environment(Clerk.self) private var clerk
    @Environment(\.modelContext) private var modelContext
    @State private var openDocument: LegalDocument?
    @State private var confirmsHealthWithdraw = false
    @State private var confirmsDeletion = false
    @State private var managesSubscriptions = false
    @Environment(ProStore.self) private var pro: ProStore?
    @State private var isDeleting = false
    @State private var deletionError: String?
    @State private var isExporting = false
    @State private var exportError: String?
    @State private var exportedFile: SharpitSharedFile?
    private let accountDeletion: any AccountDeletionServing
    private let exporter: any PrivacyExporting
    private let tokenProvider: () async throws -> String

    init(
        client: any PrivacyConsentServing,
        accountDeletion: any AccountDeletionServing = PrivacyConsentClient(),
        exporter: any PrivacyExporting = PrivacyExportClient(),
        assistantClient: any ConnectedAssistantServing = ConnectedAssistantClient(),
        tokenProvider: @escaping () async throws -> String
    ) {
        _store = State(initialValue: PrivacySettingsStore(client: client, tokenProvider: tokenProvider))
        _assistants = State(initialValue: ConnectedAssistantsStore(client: assistantClient, tokenProvider: tokenProvider))
        self.accountDeletion = accountDeletion
        self.exporter = exporter
        self.tokenProvider = tokenProvider
    }

    var body: some View {
        Group {
            switch store.phase {
            case .unauthorized:
                SharpitStateMessage.sessionExpired()
            case .failed(let message):
                SharpitStateMessage.failed(message) { Task { await store.load() } }
            case .loading, .loaded:
                list
            }
        }
        .navigationTitle("Confidentialité")
        .navigationBarTitleDisplayMode(.large)
        .task { await store.load() }
        .task { await assistants.load() }
        .sheet(item: $openDocument) { LegalDocumentSheet(document: $0) }
        .alert(
            String(localized: "Retirer le consentement santé ?"),
            isPresented: $confirmsHealthWithdraw
        ) {
            Button("Retirer", role: .destructive) {
                Task {
                    var update = PrivacyConsentUpdate()
                    update.healthDataConsent = false
                    if let saved = await store.update(update) {
                        gate?.consentsChanged(saved)
                    }
                }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Résumé et les traitements physiologiques seront bloqués immédiatement. Tu pourras réactiver le consentement sur l'écran dédié.")
        }
        .alert(
            String(localized: "Supprimer ton compte ?"),
            isPresented: $confirmsDeletion
        ) {
            if renewsSubscription {
                Button("Gérer mon abonnement d'abord") { managesSubscriptions = true }
            }
            Button("Supprimer définitivement", role: .destructive) { Task { await deleteAccount() } }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text(deletionMessage)
        }
        .alert(
            confirmsRevoke.map(ConnectedAssistantReadout.confirmationTitle) ?? "",
            isPresented: Binding(get: { confirmsRevoke != nil }, set: { if !$0 { confirmsRevoke = nil } }),
            presenting: confirmsRevoke
        ) { assistant in
            Button("Retirer l'accès", role: .destructive) { Task { await assistants.revoke(assistant) } }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("L'assistant ne pourra plus lire tes données SharpIt. Pour le reconnecter, il faudra l'autoriser à nouveau.")
        }
        .manageSubscriptionsSheet(isPresented: $managesSubscriptions)
        .sheet(item: $exportedFile) { file in
            SharpitShareSheet(file: file)
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
    }

    /// Fetches the whole export, writes it to a temporary file, then hands it to the share
    /// sheet. A transient failure is tried again (`SharpitRetry`); a refusal is said under the row.
    private func exportData() async {
        guard !isExporting else { return }
        isExporting = true
        exportError = nil
        defer { isExporting = false }
        do {
            let data = try await SharpitRetry.run {
                try await exporter.exportData(token: try await tokenProvider())
            }
            let url = try PrivacyExport.write(data)
            exportedFile = SharpitSharedFile(url: url)
        } catch {
            exportError = SharpitErrorGuidance.message(for: error, subject: String(localized: "L'export de tes données"))
        }
    }

    private var exportSection: some View {
        Section(
            eyebrow: String(localized: "Tes données"),
            footer: String(localized: "Un fichier JSON avec ton profil, tes consentements, tes activités, ton plan et tes mesures. Tu choisis où l'envoyer : Fichiers, AirDrop, e-mail.")
        ) {
            Button {
                Task { await exportData() }
            } label: {
                HStack {
                    Label {
                        Text(isExporting ? String(localized: "Préparation de l'export…") : String(localized: "Exporter mes données"))
                            .font(SharpitTypography.bodyEmphasis)
                            .foregroundStyle(SharpitColor.foreground)
                    } icon: {
                        SharpitRowIcon.tile("square.and.arrow.up")
                    }
                    Spacer(minLength: 0)
                    if isExporting { ProgressView().controlSize(.small) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(isExporting)
            if let exportError {
                Label(exportError, systemImage: "exclamationmark.triangle")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.signalRisk)
            }
        }
        .sharpitListRows()
    }

    /// « Assistants connectés » (SHARPIT ADR-167): who reads the athlete's data through the MCP
    /// connector, each one revocable after a confirmation.
    private var assistantsSection: some View {
        Section(eyebrow: String(localized: "Assistants connectés")) {
            switch assistants.phase {
            case .loading:
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
            case .failed:
                Label(String(localized: "Lecture des assistants connectés impossible."), systemImage: "exclamationmark.triangle")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.signalRisk)
            case .loaded where assistants.assistants.isEmpty:
                consentLabel(
                    String(localized: "Aucun assistant connecté."),
                    detail: String(localized: "Ajoute le connecteur https://api.sharpit.app/mcp dans ton assistant.")
                )
            case .loaded:
                ForEach(assistants.assistants) { assistant in
                    assistantRow(assistant)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            SharpitSwipeDeleteButton(title: String(localized: "Retirer")) {
                                confirmsRevoke = assistant
                            }
                        }
                }
            }
            if let revokeError = assistants.revokeError {
                Label(revokeError, systemImage: "exclamationmark.triangle")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.signalRisk)
            }
        }
        .sharpitListRows()
    }

    private func assistantRow(_ assistant: V1ConnectedAssistant) -> some View {
        HStack {
            Label {
                consentLabel(assistant.name, detail: ConnectedAssistantReadout.lastUsed(assistant))
            } icon: {
                if let logo = ConnectedAssistantReadout.logo(assistant) {
                    ProviderLogo(provider: logo)
                } else {
                    SharpitRowIcon.tile("link")
                }
            }
            Spacer(minLength: 0)
            if assistants.revokingId == assistant.id {
                ProgressView().controlSize(.small)
            } else {
                Button { confirmsRevoke = assistant } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(SharpitColor.foreground)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(ConnectedAssistantReadout.confirmationTitle(assistant))
                .disabled(assistants.revokingId != nil)
            }
        }
    }

    private var renewsSubscription: Bool { pro?.hasRenewingSubscription ?? false }

    private var deletionMessage: String {
        let erased = String(localized: "Ton compte sera désactivé immédiatement et tes connexions Strava, Withings et autres révoquées. Tu auras un délai de grâce de 14 jours pour changer d'avis et réactiver ton compte en te reconnectant avant la suppression définitive de toutes tes données.")
        guard renewsSubscription else { return erased }
        return erased + String(localized: "\n\nTon abonnement SharpIt Pro continue de se renouveler : supprimer ton compte ne l'arrête pas. Annule-le d'abord pour ne plus être facturé.")
    }

    /// Deletes server-side — data and sign-in identity — then signs out on this iPhone.
    private func deleteAccount() async {
        isDeleting = true
        deletionError = nil
        defer { isDeleting = false }
        do {
            try await accountDeletion.deleteAccount(token: try await tokenProvider())
            LocalAccountData.erase(context: modelContext)
            try? await clerk.auth.signOut()
        } catch {
            deletionError = SharpitErrorGuidance.message(for: error, subject: String(localized: "La suppression du compte"))
        }
    }

    private var deletionSection: some View {
        Section(
            eyebrow: String(localized: "Compte"),
            footer: String(localized: "Désactive ton compte immédiatement. La suppression définitive de tes données interviendra après un délai de grâce de 14 jours.")
        ) {
            Button(role: .destructive) {
                confirmsDeletion = true
            } label: {
                HStack {
                    Text("Supprimer mon compte")
                    Spacer()
                    if isDeleting { ProgressView().controlSize(.small) }
                }
            }
            .disabled(isDeleting)
            if let deletionError {
                Label(deletionError, systemImage: "exclamationmark.triangle")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.signalRisk)
            }
        }
        .sharpitListRows()
    }

    private var list: some View {
        List {
            Section(eyebrow: String(localized: "Documents"), footer: documentsFooter) {
                ForEach(LegalDocument.allCases) { document in
                    Button {
                        openDocument = document
                    } label: {
                        HStack {
                            Label {
                                Text(document.title)
                                    .font(SharpitTypography.bodyEmphasis)
                                    .foregroundStyle(SharpitColor.foreground)
                            } icon: {
                                SharpitRowIcon.tile(document.symbol)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(SharpitTypography.meta.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .sharpitListRows()

            Section(eyebrow: String(localized: "Données de santé (requis)"), footer: PrivacyCopy.healthDisclaimer) {
                Toggle(isOn: healthBinding) {
                    consentLabel(
                        String(localized: "Sync et traitements physiologiques"),
                        detail: String(localized: "Données de santé / physiologiques (art. 9). Sans ce consentement, l'accès à Résumé est bloqué.")
                    )
                }
            }
            .sharpitListRows()

            Section(eyebrow: String(localized: "Traitements optionnels")) {
                Toggle(isOn: binding(\.hasAIConsent) { on in
                    var update = PrivacyConsentUpdate()
                    update.aiProcessingConsent = on
                    return update
                }) {
                    consentLabel(
                        String(localized: "Traitement par IA"),
                        detail: String(localized: "Coach et bilans rédigés. Sans ce consentement, les moteurs déterministes restent disponibles.")
                    )
                }
                Toggle(isOn: binding(\.hasUnofficialProvidersAck) { on in
                    var update = PrivacyConsentUpdate()
                    update.unofficialProvidersAck = on
                    return update
                }) {
                    consentLabel(
                        String(localized: "Fournisseurs non officiels"),
                        detail: String(localized: "J'ai pris connaissance que certaines intégrations sont non officielles / « en l'état ».")
                    )
                }
            }
            .sharpitListRows()

            assistantsSection

            exportSection

            deletionSection

            if let saveError = store.saveError {
                Section {
                    Label(saveError, systemImage: "exclamationmark.triangle")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                }
                .listRowBackground(Color.clear)
            }
        }
        .sharpitGroupedList()
        // The page's words are known before the server answers: only the switches wait, never a
        // greyed page.
        .disabled(store.phase != .loaded || store.isSaving)
        .refreshable {
            async let consents: Void = store.load()
            async let connected: Void = assistants.load()
            _ = await (consents, connected)
        }
    }

    private var documentsFooter: String {
        let accepted = store.consents?.privacyVersion ?? "—"
        let current = store.consents?.currentPrivacyVersion ?? "—"
        return String(localized: "Version acceptée : \(accepted) · actuelle : \(current). Contact : augustin.briolon@gmail.com")
    }

    private func consentLabel(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
            Text(detail)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Turning health on writes at once; turning it off asks first.
    private var healthBinding: Binding<Bool> {
        Binding(
            get: { store.consents?.hasHealthConsent ?? false },
            set: { on in
                if on {
                    Task {
                        var update = PrivacyConsentUpdate()
                        update.healthDataConsent = true
                        await store.update(update)
                    }
                } else {
                    confirmsHealthWithdraw = true
                }
            }
        )
    }

    private func binding(
        _ keyPath: KeyPath<V1PrivacyConsents, Bool>,
        update: @escaping (Bool) -> PrivacyConsentUpdate
    ) -> Binding<Bool> {
        Binding(
            get: { store.consents?[keyPath: keyPath] ?? false },
            set: { on in Task { await store.update(update(on)) } }
        )
    }
}
