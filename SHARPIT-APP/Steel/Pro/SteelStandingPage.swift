import StoreKit
import SwiftUI

/// Where the athlete stands with SharpIt Pro: what it does, how it renews, and the way to stop it.
struct SteelStandingPage: View {
    let store: ProStore

    @State private var isManaging = false
    @State private var isRefunding = false
    @State private var isAsking = false
    @State private var document: LegalDocument?

    var body: some View {
        SteelLeaf(small: "SharpIt Pro") {
            SteelSentence(store.isPro ? String(localized: "Tu es Pro.") : String(localized: "Un plan qui suit ta forme."), size: 34).padding(.top, SharpitSpacing.xs)
            Text(ProReadout.status(store.pro?.subscription, isPro: store.isPro, detail: store.appleDetail).replacingOccurrences(of: " · ", with: ", "))
                .font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xxs)
                .redacted(reason: store.phase == .loading ? .placeholder : [])
            SteelKnot(size: 180, isStill: !store.isPro).frame(maxWidth: .infinity).padding(.vertical, 20)
            VStack(spacing: 6) {
                ForEach(SteelGain.all, id: \.name) { gain in
                    SteelItem(gain.name, note: gain.note, mark: .init(mark: .symbol(gain.symbol), ink: gain.ink, isLit: store.isPro, size: 30))
                }
            }
            if let message = store.message { Text(message).font(SteelType.font(16, weight: .medium)).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.md) }
            if store.isAppleSubscription, store.appleDetail != nil {
                SteelSoftButton(String(localized: "Demander un remboursement")) { isRefunding = true }.padding(.top, SharpitSpacing.lg)
            }
            Text("L'abonnement est géré par l'App Store et se renouvelle automatiquement, sauf résiliation au moins 24 h avant la fin de la période en cours.")
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.lg)
            SteelProLinks(store: store, document: $document, canRestore: !store.isPro || store.isAppleSubscription) { Task { await store.restore() } }
        } action: {
            if !store.isPro {
                Button("Commencer") { isAsking = true }.buttonStyle(.steelTempered)
            } else if store.isAppleSubscription {
                Button("Gérer") { isManaging = true }.buttonStyle(.steelCold).accessibilityLabel("Gérer mon abonnement")
            } else {
                Spacer(minLength: 0)
            }
        }
        .task {
            await store.load()
            if !store.isPro { await store.ensureAppAccountToken() }
        }
        .manageSubscriptionsSheet(isPresented: $isManaging)
        .refundRequestSheet(for: store.appleDetail?.transactionID ?? 0, isPresented: $isRefunding) { _ in Task { await store.load() } }
        .onChange(of: isManaging) { _, isShown in if !isShown { Task { await store.load() } } }
        .sheet(isPresented: $isAsking) { SteelProPage(store: store) }
        .sheet(item: $document) { LegalDocumentSheet(document: $0) }
    }
}
