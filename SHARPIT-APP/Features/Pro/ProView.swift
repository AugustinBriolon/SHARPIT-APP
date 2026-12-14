import StoreKit
import SwiftUI

/// Paramètres → SharpIt Pro, drawn as the paywall is: where the athlete stands as the title,
/// everything Pro adds rising in a loop (`ProPerkConveyor`), and one docked action — the way to
/// `SharpitProPaywallSheet`, or the subscription's management once Pro. Every price is the
/// paywall's, from the App Store.
struct ProView: View {
    let store: ProStore

    @State private var managesSubscription = false
    @State private var asksRefund = false
    @State private var isShowingPaywall = false
    @State private var hasAppeared = false
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Where the athlete stands, as the paywall's title.
    private var heading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.isPro ? String(localized: "Tu es Pro") : String(localized: "Un plan qui suit ta forme"))
                .font(SharpitTypography.system(size: 30, weight: .semibold, relativeTo: .largeTitle))
                .tracking(-0.6)
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Text(ProReadout.status(store.pro?.subscription, isPro: store.isPro, detail: store.appleDetail))
                .font(SharpitTypography.system(size: 17, weight: .regular, relativeTo: .body))
                .foregroundStyle(SharpitColor.slate)
            if let message = store.message {
                Text(message)
                    .font(SharpitTypography.meta.weight(.semibold))
                    .foregroundStyle(SharpitColor.statusGoodForeground)
                    .transition(.opacity)
            }
        }
        .redacted(reason: store.phase == .loading ? .placeholder : [])
        .animation(SharpitMotion.reveal, value: store.message)
        .revealed(hasAppeared, index: 0)
    }

    /// The perks fill the page down to the dock, as on the welcome; a plain list that scrolls at
    /// the accessibility sizes.
    @ViewBuilder
    private var page: some View {
        if typeSize.isAccessibilitySize {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    heading
                    ProPerkConveyor(perks: ProPerkLine.all).revealed(hasAppeared, index: 1)
                }
                .padding(.horizontal, 24)
                .padding(.top, SharpitSpacing.md)
                .padding(.bottom, SharpitSpacing.lg)
            }
            .scrollIndicators(.hidden)
        } else {
            VStack(alignment: .leading, spacing: 20) {
                heading
                ProPerkConveyor(perks: ProPerkLine.all, fillsHeight: true)
                    .revealed(hasAppeared, index: 1)
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    var body: some View {
        page
        // The paywall's page, signed in or not (the athlete's call, 2026-12-14).
        .cliniqueSheet(wash: .coach, height: 220)
        .safeAreaInset(edge: .bottom, spacing: 0) { actionDock }
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.load() }
        .manageSubscriptionsSheet(isPresented: $managesSubscription)
        // Apple's own refund form, for the subscription this iPhone bought; the answer reaches the
        // web through the App Store's notification, then here on the next read.
        .refundRequestSheet(for: store.appleDetail?.transactionID ?? 0, isPresented: $asksRefund) { _ in
            Task { await store.load() }
        }
        .sheet(isPresented: $isShowingPaywall) { SharpitProPaywallSheet(store: store) }
        .onChange(of: managesSubscription) { _, isShowing in
            // Back from the App Store's sheet: the web has heard any change by now, or will.
            if !isShowing { Task { await store.load() } }
        }
        .onAppear {
            hasAppeared = true
            // Token may have failed on first load — retry so the paywall can appear.
            if !store.isPro, !store.canPurchase {
                Task { await store.ensureAppAccountToken() }
            }
        }
    }

    /// The paywall's dock: the one action, then restore, refund and the terms.
    private var actionDock: some View {
        SharpitBareActions {
            if !store.isPro {
                purchaseSection
            } else if store.isAppleSubscription {
                Button { managesSubscription = true } label: {
                    Text("Gérer mon abonnement").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
            }
            actions
        }
        .background {
            LinearGradient(
                stops: [.init(color: SharpitElevatedColor.sheet.opacity(0), location: 0),
                        .init(color: SharpitElevatedColor.sheet, location: 0.12)],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        }
    }

    /// Never offers the paywall until `appAccountToken` is known — a purchase
    /// without it would omit the account binding StoreKit requires.
    @ViewBuilder
    private var purchaseSection: some View {
        if store.appAccountToken != nil {
            Button { isShowingPaywall = true } label: {
                Text("Débloquer le coaching").frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
        } else if store.isFetchingAccountToken || store.phase == .loading {
            ProgressView("Préparation de l'abonnement…")
                .frame(maxWidth: .infinity, minHeight: 56)
        } else {
            VStack(spacing: SharpitSpacing.sm) {
                Text("Impossible de préparer l'achat pour le moment.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .multilineTextAlignment(.center)
                Button("Réessayer") {
                    Task { await store.ensureAppAccountToken() }
                }
                .font(SharpitTypography.meta.weight(.semibold))
                .foregroundStyle(SharpitColor.primary)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
        }
    }

    /// The paywall's footer: the renewal terms, then the small links on one line.
    private var actions: some View {
        VStack(spacing: SharpitSpacing.xxs) {
            Text("L'abonnement est géré par l'App Store et se renouvelle automatiquement, sauf résiliation au moins 24 h avant la fin de la période en cours.")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if store.isAppleSubscription, store.appleDetail != nil {
                Button { asksRefund = true } label: { Text("Demander un remboursement").underline() }
            }
            HStack(spacing: SharpitSpacing.md) {
                if !store.isPro || store.isAppleSubscription {
                    Button {
                        Task { await store.restore() }
                    } label: {
                        if store.isRestoring { ProgressView().controlSize(.mini) } else { Text("Restaurer un achat").underline() }
                    }
                    .disabled(store.isRestoring)
                }
                Link(destination: LegalDocument.terms.url) { Text("Conditions").underline() }
                Link(destination: LegalDocument.privacy.url) { Text("Confidentialité").underline() }
            }
        }
        .font(SharpitTypography.meta)
        .foregroundStyle(SharpitColor.slate)
        .frame(maxWidth: .infinity)
    }
}
