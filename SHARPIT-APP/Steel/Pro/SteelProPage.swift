import StoreKit
import SwiftUI

extension EnvironmentValues {
    /// Where the athlete's next race is, for the one sentence that says what Pro is for.
    @Entry var steelRacePlace: String?
}

/// What one price is, in the App Store's own words for this Apple Account.
nonisolated struct SteelOffer: Equatable, Sendable {
    var id: String
    var name: String
    var price: String
    var note: String
    var terms: String

    static func monthly(price: String, first: String?) -> SteelOffer {
        SteelOffer(
            id: SharpitProProduct.monthly, name: String(localized: "Un mois"), price: price,
            note: first.map { String(localized: "\($0) le premier") } ?? String(localized: "Sans engagement"),
            terms: first == nil
                ? String(localized: "\(price) / mois, renouvelé automatiquement, résiliable à tout moment dans les réglages de ton compte Apple.")
                : String(localized: "Après le 1er mois, \(price) / mois. Renouvellement automatique, résiliable à tout moment dans les réglages de ton compte Apple.")
        )
    }

    static func yearly(price: String, perMonth: String) -> SteelOffer {
        SteelOffer(
            id: SharpitProProduct.yearly, name: String(localized: "Un an"), price: price, note: String(localized: "\(perMonth) par mois"),
            terms: String(localized: "\(price) / an, renouvelé automatiquement, résiliable à tout moment dans les réglages de ton compte Apple.")
        )
    }
}

/// SharpIt Pro: the knot, one sentence, three things it does, two prices side by side.
struct SteelProPage: View {
    let store: ProStore
    /// The week just written waits behind it.
    var isForFirstWeek = false
    /// Prices of a demo, without the App Store.
    var pretend: [SteelOffer]?
    var subscribed: () -> Void = {}

    @State private var chosen: String?
    @State private var canTakeFirstMonth = false
    @State private var hasAsked = false
    @State private var error: String?
    @State private var document: LegalDocument?
    @Environment(\.steelRacePlace) private var race
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    SteelKnot(size: 150)
                    Text(verbatim: "SharpIt Pro").font(SteelType.font(17, weight: .medium)).opacity(0.8)
                    SteelSentence(title, size: 30).multilineTextAlignment(.center).padding(.top, 2).accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: 10) { ForEach(SteelGain.all, id: \.name, content: gain) }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 24)
                    prices.padding(.top, 26)
                }
                .steelColumn()
                .padding(.top, 26)
                .padding(.bottom, 16)
            }
            .steelOverFoot()
            foot
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle) }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Fermer")
                .padding(.trailing, 24).padding(.top, 20)
        }
        .steelPage()
        .sheet(item: $document) { LegalDocumentSheet(document: $0) }
        .task { await ask() }
        .task { if pretend == nil { await store.notePaywallViewed() } }
        .task { if pretend == nil, store.pro == nil { await store.load() } }
    }

    private var title: String {
        if isForFirstWeek { return String(localized: "Ta semaine est prête") }
        return race.map { String(localized: "Arrive prêt à \($0).") } ?? String(localized: "Un plan qui suit ta forme")
    }

    private func gain(_ gain: SteelGain) -> some View {
        HStack(spacing: 14) {
            SteelEngraving(mark: .symbol(gain.symbol), ink: gain.ink, isLit: true, size: 38).frame(width: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(gain.name).font(SteelType.font(19, weight: .medium)).tracking(-0.5)
                Text(gain.note).font(SteelType.note).opacity(0.82)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Prices

    private var offers: [SteelOffer] {
        if let pretend { return pretend }
        guard let monthly = product(SharpitProProduct.monthly), let yearly = product(SharpitProProduct.yearly) else { return [] }
        let first = canTakeFirstMonth ? monthly.subscription?.introductoryOffer?.displayPrice : nil
        return [
            .monthly(price: monthly.displayPrice, first: first),
            .yearly(price: yearly.displayPrice, perMonth: (yearly.price / 12).formatted(yearly.priceFormatStyle)),
        ]
    }

    private func product(_ id: String) -> Product? { store.storeProducts.first { $0.id == id } }

    @ViewBuilder
    private var prices: some View {
        if !offers.isEmpty {
            HStack(spacing: 12) {
                ForEach(offers, id: \.id) { offer in SteelOfferKey(offer: offer, isChosen: chosen == offer.id) { chosen = offer.id } }
            }
        } else if hasAsked {
            VStack(spacing: 14) {
                Text("Les offres ne se chargent pas. Vérifie ta connexion, puis réessaie.").steelProse().multilineTextAlignment(.center)
                SteelSoftButton(String(localized: "Réessayer"), symbol: "arrow.clockwise") { Task { await ask() } }
            }
            .frame(maxWidth: .infinity, minHeight: 118)
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 118)
        }
    }

    private func ask() async {
        guard pretend == nil else { return chosen = pretend?.first?.id }
        async let account: Void = store.ensureAppAccountToken()
        await store.loadProducts()
        await account
        if let subscription = product(SharpitProProduct.monthly)?.subscription, subscription.introductoryOffer != nil {
            canTakeFirstMonth = await subscription.isEligibleForIntroOffer
        }
        hasAsked = true
        // The first month's price while this account may take it; else the year, which costs the least.
        if chosen == nil { chosen = canTakeFirstMonth ? SharpitProProduct.monthly : SharpitProProduct.yearly }
    }

    // MARK: - Foot

    private var foot: some View {
        VStack(spacing: 0) {
            if let error { Text(error).font(SteelType.note).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10) }
            Button { Task { await buy() } } label: { if store.isPurchasing { ProgressView().tint(.white) } else { Text("Commencer") } }
                .buttonStyle(.steelTempered)
                // Never a purchase without the account token: Apple would not know whom it is for.
                .disabled(offers.isEmpty || chosen == nil || (pretend == nil && !store.canPurchase) || store.isPurchasing || store.isRestoring)
            // What renews, and at what price, beside the button (App Review 3.1.2).
            Text(offers.first { $0.id == chosen }?.terms ?? String(localized: "Renouvellement automatique, résiliable à tout moment dans les réglages de ton compte Apple."))
                .font(SteelType.caption).opacity(0.86).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity).padding(.top, 10)
            SteelProLinks(store: store, document: $document) { Task { await restore() } }
        }
        .steelColumn()
        .padding(.top, 10)
    }

    private func buy() async {
        guard let chosen, pretend == nil else { return }
        error = nil
        if await store.purchase(productId: chosen) { close() } else { error = store.message }
    }

    private func restore() async {
        error = nil
        await store.restore()
        if store.isPro { close() } else { error = store.message }
    }

    private func close() {
        dismiss()
        subscribed()
    }
}

/// « Restaurer », and the two documents.
struct SteelProLinks: View {
    let store: ProStore
    @Binding var document: LegalDocument?
    var canRestore = true
    let restore: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // One under the other once the words no longer fit side by side.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 18))
        layout {
            if canRestore { link(String(localized: "Restaurer"), action: restore).disabled(store.isRestoring || store.isPurchasing).opacity(store.isRestoring ? 0.4 : 1) }
            link(String(localized: "Conditions")) { document = .terms }
            link(String(localized: "Confidentialité")) { document = .privacy }
        }
        .frame(maxWidth: .infinity)
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).underline().font(SteelType.caption).opacity(0.86).frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain)
    }
}

/// What Pro does, in the athlete's words.
struct SteelGain {
    let symbol: String
    let ink: SteelInk
    let name: String
    let note: String

    static let all = [
        SteelGain(symbol: "calendar", ink: .copper, name: String(localized: "Ton plan suit ta forme"), note: String(localized: "Nuit courte, séance ratée : il s’ajuste.")),
        SteelGain(symbol: "bubble.left.fill", ink: .indigo, name: String(localized: "Un coach à qui parler"), note: String(localized: "Il connaît ton sommeil et ta fatigue.")),
        SteelGain(symbol: "waveform.path.ecg", ink: .plum, name: String(localized: "Chaque séance expliquée"), note: String(localized: "Ce qui a marché, ce qui a coûté.")),
    ]
}

/// One price, a key of steel: raised and polished once chosen, sunk in the plate otherwise.
struct SteelOfferKey: View {
    let offer: SteelOffer
    let isChosen: Bool
    let choose: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        Button { withAnimation(.spring(duration: 0.34, bounce: 0.12)) { choose() } } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(offer.name).font(SteelType.font(17, weight: .medium))
                    Spacer(minLength: 4)
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).opacity(isChosen ? 1 : 0).scaleEffect(isChosen ? 1 : 0.4)
                }
                Text(offer.price).font(SteelType.font(30, weight: .medium, relativeTo: .title)).tracking(-1.4).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 5)
                Text(offer.note).font(SteelType.note).opacity(0.86).lineLimit(2).minimumScaleFactor(0.8).padding(.top, 1)
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 118, maxHeight: .infinity, alignment: .leading)
            .background { metal(shape) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }

    private func metal(_ shape: RoundedRectangle) -> some View {
        let isDark = colorScheme == .dark
        let raised: [(CGFloat, UInt32)] = isDark
            ? [(0, 0x8D959E), (0.4, 0x555D66), (0.62, 0x737B84), (1, 0x434A52)]
            : [(0, 0xFFFFFF), (0.42, 0xE6E9EC), (0.62, 0xFAFBFB), (1, 0xD5DADE)]
        let sunk: [Color] = isDark ? [Color(steel: 0x14171A), Color(steel: 0x2A3037)] : [Color(steel: 0xB9BFC5), Color(steel: 0xD6DADE)]
        return ZStack {
            shape.fill(LinearGradient(colors: sunk, startPoint: .top, endPoint: .bottom))
                .overlay { shape.strokeBorder(LinearGradient(colors: [.black.opacity(0.36), .white.opacity(isDark ? 0.24 : 0.95)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2) }
            shape.fill(LinearGradient(stops: raised.map { .init(color: Color(steel: $0.1), location: $0.0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(isDark ? 0.6 : 1), .black.opacity(0.28)], startPoint: .top, endPoint: .bottom), lineWidth: 1.4) }
                .shadow(color: .black.opacity(isDark ? 0.6 : 0.3), radius: 7, y: 5)
                .opacity(isChosen ? 1 : 0)
        }
    }
}
