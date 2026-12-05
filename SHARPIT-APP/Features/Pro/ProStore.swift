import Foundation
import Observation
import OSLog
import StoreKit
import WidgetKit

/// The App Store products of SharpIt Pro. They must exist under these identifiers in App Store
/// Connect (subscription group « SharpIt Pro ») and in `Config/SharpitPro.storekit`, which the
/// simulator uses to buy without App Store Connect.
nonisolated enum SharpitProProduct {
    static let monthly = "app.sharpit.pro.monthly"
    static let yearly = "app.sharpit.pro.yearly"
    static let all = [monthly, yearly]

    /// Which plan a product is, for the status line.
    enum Plan: Equatable, Sendable {
        case monthly, yearly

        init?(productID: String) {
            switch productID {
            case SharpitProProduct.monthly: self = .monthly
            case SharpitProProduct.yearly: self = .yearly
            default: return nil
            }
        }
    }
}

/// What this iPhone's App Store account says of the subscription, beside what the web stores: the
/// plan, the end of a grace period, and the transaction a refund would be asked for.
nonisolated struct ProAppleDetail: Equatable, Sendable {
    var plan: SharpitProProduct.Plan?
    var gracePeriodEndsAt: Date? = nil
    var transactionID: UInt64
}

/// SharpIt Pro on the phone (SHARPIT ADR-044): what the web says the athlete has, and every
/// StoreKit transaction handed to the web to verify.
///
/// The app never decides the tier. A purchase, a renewal seen on launch or a restore sends the
/// signed transaction to `/api/v1/billing/apple/verify`; the web checks Apple's signature,
/// stores the subscription, derives the tier and answers with `/api/v1/pro`. A transaction is
/// finished only once the web has it, so an interrupted round-trip is retried by StoreKit.
@MainActor
@Observable
final class ProStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    private(set) var pro: V1Pro?
    /// Carried by every purchase so Apple's notifications name this account.
    private(set) var appAccountToken: UUID?
    private(set) var isRestoring = false
    private(set) var message: String?
    /// True while a token fetch is in flight after a miss — the paywall stays hidden until set.
    private(set) var isFetchingAccountToken = false
    private(set) var storeProducts: [Product] = []
    private(set) var isPurchasing = false
    /// Read from StoreKit on this iPhone; nil for a subscription bought elsewhere (web, offered).
    private(set) var appleDetail: ProAppleDetail?

    private static let log = Logger(subsystem: "app.sharpit.ios", category: "pro")

    private let client: any ProServing
    private let tokenProvider: () async throws -> String
    private let events: any ProductEventServing
    private var listening = false

    init(
        client: any ProServing = ProClient(),
        events: any ProductEventServing = ProductEventClient(),
        tokenProvider: @escaping () async throws -> String
    ) {
        self.client = client
        self.events = events
        self.tokenProvider = tokenProvider
    }

    /// The paywall was shown: the step between a free athlete and a subscriber (web ADR-186).
    func notePaywallViewed() async {
        await ProductEventClient.send(.paywallViewed, client: events, tokenProvider: tokenProvider)
    }

    /// StoreKit must never purchase without this — Apple's notifications would not name the account.
    var canPurchase: Bool { appAccountToken != nil }

    var isPro: Bool { pro?.isPro ?? false }

    var proPerks: [V1ProPerk] { pro?.perks.filter { $0.status == .pro } ?? [] }
    var includedPerks: [V1ProPerk] { pro?.perks.filter { $0.status == .included } ?? [] }
    var plannedPerks: [V1ProPerk] { pro?.perks.filter { $0.status == .planned } ?? [] }

    /// Whether the subscription is managed through the App Store (and so from this iPhone).
    var isAppleSubscription: Bool { pro?.subscription?.source == "apple" }

    /// A subscription that will bill again: deleting the account does not stop an App Store
    /// subscription, only the athlete can.
    var hasRenewingSubscription: Bool { Self.renews(pro?.subscription) }

    static func renews(_ subscription: V1ProSubscription?) -> Bool {
        guard let subscription, subscription.willRenew else { return false }
        return ["active", "grace_period", "billing_retry"].contains(subscription.status)
    }

    /// The widgets read the tier from the snapshot: the extra ones are Pro.
    private func publishTier() {
        let isPro = isPro
        if WidgetSnapshotStore.update({ $0.isPro = isPro }) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func load() async {
        do {
            let token = try await tokenProvider()
            let fetched = try await client.pro(token: token)
            SharpitMotion.run {
                pro = fetched
                phase = .loaded
            }
            publishTier()
            await ensureAppAccountToken(using: token)
            if isAppleSubscription { await loadAppleDetail() } else { appleDetail = nil }
        } catch {
            if pro == nil { phase = .failed(String(localized: "SharpIt Pro est indisponible pour le moment.")) }
            await ensureAppAccountToken()
        }
    }

    /// Retries until the account token is known so the paywall never offers a purchase without it.
    func ensureAppAccountToken(using knownToken: String? = nil) async {
        guard appAccountToken == nil else { return }
        isFetchingAccountToken = true
        defer { isFetchingAccountToken = false }
        do {
            let token: String
            if let knownToken {
                token = knownToken
            } else {
                token = try await tokenProvider()
            }
            appAccountToken = try await SharpitRetry.run {
                try await client.appAccountToken(token: token)
            }
        } catch {
            // Paywall stays hidden; the athlete can pull to refresh or reopen the page.
        }
    }

    /// Hands a StoreKit result to the web, then finishes it. An unverified transaction — one
    /// StoreKit itself could not vouch for — is never sent.
    func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else {
            message = String(localized: "Achat non vérifié par l'App Store.")
            return
        }
        let renewal = await renewalInfo(for: transaction)
        do {
            let token = try await tokenProvider()
            let verified = try await SharpitRetry.run {
                try await client.verify(
                    signedTransaction: result.jwsRepresentation,
                    signedRenewalInfo: renewal,
                    token: token
                )
            }
            await transaction.finish()
            SharpitMotion.run {
                pro = verified
                phase = .loaded
            }
            publishTier()
            message = nil
        } catch SharpitAPIError.conflict {
            // Another account's purchase: finished so StoreKit stops offering it, never granted.
            await transaction.finish()
            message = String(localized: "Cet achat est rattaché à un autre compte.")
        } catch SharpitAPIError.badRequest {
            // Not finished: the web answers 400 for any verifier failure, a setting or Apple's
            // certificate check included, and a paid purchase finished here could never be
            // granted. It is offered again at the next foreground.
            message = String(localized: "Achat refusé par le serveur : transaction invalide.")
        } catch {
            message = String(localized: "L'abonnement sera confirmé dès que le serveur répondra.")
        }
    }

    /// Loads the available StoreKit products for SharpIt Pro.
    func loadProducts() async {
        guard storeProducts.isEmpty else { return }
        do {
            let loaded = try await Product.products(for: SharpitProProduct.all)
            storeProducts = SharpitProProduct.all.compactMap { id in loaded.first(where: { $0.id == id }) }
            let missing = SharpitProProduct.all.filter { id in !loaded.contains { $0.id == id } }
            if !missing.isEmpty {
                // An empty answer without an error: App Store Connect does not serve these ids yet.
                Self.log.error("App Store returned no product for \(missing.joined(separator: ", "), privacy: .public)")
            }
        } catch {
            Self.log.error("Product.products failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Purchases a SharpIt Pro subscription product, handling verification and account binding.
    @discardableResult
    func purchase(productId: String) async -> Bool {
        isPurchasing = true
        message = nil
        defer { isPurchasing = false }
        await ensureAppAccountToken()
        do {
            if storeProducts.isEmpty {
                await loadProducts()
            }
            let product: Product
            if let cached = storeProducts.first(where: { $0.id == productId }) {
                product = cached
            } else if let fetched = try await Product.products(for: [productId]).first {
                product = fetched
            } else {
                message = String(localized: "Offre introuvable dans l'App Store.")
                return false
            }
            var options: Set<Product.PurchaseOption> = []
            if let appAccountToken {
                options.insert(.appAccountToken(appAccountToken))
            }
            let result = try await product.purchase(options: options)
            switch result {
            case .success(let verification):
                await handle(verification)
                return isPro
            case .pending:
                message = String(localized: "Achat en attente de validation.")
                return false
            case .userCancelled:
                return false
            @unknown default:
                return false
            }
        } catch {
            message = String(localized: "Impossible de finaliser l'achat.")
            return false
        }
    }

    /// Unfinished StoreKit transactions left from a cut-off verify — drained on foreground too.
    func drainUnfinished() async {
        for await unfinished in Transaction.unfinished {
            await handle(unfinished)
        }
    }

    /// Asks the App Store for this Apple Account's purchases and sends each current one to the web.
    func restore() async {
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
        } catch {
            message = String(localized: "Restauration annulée.")
            return
        }
        var found = false
        for await entitlement in Transaction.currentEntitlements {
            found = true
            await handle(entitlement)
        }
        if !found { message = String(localized: "Aucun abonnement à restaurer sur ce compte Apple.") }
        await load()
    }

    /// Renewals, refunds and purchases made elsewhere (another device, Family Sharing, the
    /// App Store's own screens) arrive here while the app runs. Started once at launch.
    func listenForTransactions() async {
        guard !listening else { return }
        listening = true
        // Cancelled with the view that started it: the next one must be able to listen again.
        defer { listening = false }
        for await unfinished in Transaction.unfinished {
            await handle(unfinished)
        }
        for await update in Transaction.updates {
            await handle(update)
        }
    }

    /// The Pro subscription this iPhone's App Store account holds now: its plan, a grace period's
    /// end, and its transaction for « Demander un remboursement ». Only verified transactions.
    func loadAppleDetail() async {
        var found: ProAppleDetail?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  SharpitProProduct.all.contains(transaction.productID),
                  transaction.revocationDate == nil
            else { continue }
            var grace: Date?
            if let status = await transaction.subscriptionStatus, case .verified(let renewal) = status.renewalInfo {
                grace = renewal.gracePeriodExpirationDate
            }
            found = ProAppleDetail(
                plan: SharpitProProduct.Plan(productID: transaction.productID),
                gracePeriodEndsAt: grace,
                transactionID: transaction.id
            )
        }
        appleDetail = found
    }

    private func renewalInfo(for transaction: Transaction) async -> String? {
        guard let status = await transaction.subscriptionStatus else { return nil }
        return status.renewalInfo.jwsRepresentation
    }
}

/// How the subscription reads, in the athlete's words.
nonisolated enum ProReadout {
    /// The status, named by its plan when this iPhone knows it (« Annuel · Renouvellement le … »).
    static func status(_ subscription: V1ProSubscription?, isPro: Bool, detail: ProAppleDetail?) -> String {
        let line = status(subscription, isPro: isPro, gracePeriodEndsAt: detail?.gracePeriodEndsAt)
        guard subscription != nil, let plan = detail?.plan else { return line }
        let name = plan == .yearly ? String(localized: "Annuel") : String(localized: "Mensuel")
        return "\(name) · \(line)"
    }

    static func status(_ subscription: V1ProSubscription?, isPro: Bool, gracePeriodEndsAt: Date? = nil) -> String {
        guard let subscription else {
            return isPro ? String(localized: "Accès Pro offert") : String(localized: "Gratuit")
        }
        switch subscription.status {
        case "active":
            if subscription.willRenew, let renews = subscription.renewsAt ?? subscription.expiresAt {
                return String(localized: "Renouvellement le \(day(renews))")
            }
            if let expires = subscription.expiresAt {
                return String(localized: "Actif jusqu'au \(day(expires))")
            }
            return String(localized: "Actif")
        case "grace_period":
            if let gracePeriodEndsAt {
                return String(localized: "Paiement en attente. L'accès est maintenu jusqu'au \(day(gracePeriodEndsAt))")
            }
            return String(localized: "Paiement en attente. L'accès est maintenu")
        case "billing_retry":
            return String(localized: "Paiement refusé. Mets à jour ton moyen de paiement")
        case "revoked":
            return String(localized: "Abonnement remboursé")
        default:
            if let expires = subscription.expiresAt { return String(localized: "Expiré le \(day(expires))") }
            return String(localized: "Expiré")
        }
    }

    private static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).year().locale(AppLanguage.locale))
    }
}
