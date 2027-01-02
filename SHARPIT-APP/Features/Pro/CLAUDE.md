# SharpIt Pro

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**SharpIt Pro.** StoreKit 2, verified by the web (SHARPIT ADR-044). `ProStore` reads
`/api/v1/pro` (tier, the web's perks, the subscription), carries the web's `appAccountToken` on
every purchase, and hands every transaction — a purchase on `SteelProPage`,
`Transaction.unfinished` and `Transaction.updates` from launch, a restore — to
`/api/v1/billing/apple/verify`, finishing it only once the web has it. The app never decides the
tier. Products: `app.sharpit.pro.monthly` (12,99 €, first month −50 %) and `.yearly` (99,99 €) (`SharpitProProduct`), mirrored in
`Config/SharpitPro.storekit` for the simulator (preselected in the shared scheme's Run →
Options → StoreKit Configuration; `ProProductsTests` keeps the ids in sync). Those local
transactions are environment `Xcode`, unsigned by Apple: only a dev API (`next dev`) accepts
them, so run Debug against the local API (no `SHARPIT_API_ORIGIN` override in `Local.xcconfig`) to buy end to end.

Every amount is the App Store's `Product`. The monthly's intro offer shows only when `isEligibleForIntroOffer` says
the Apple Account can still take it, and is then preselected; otherwise the yearly is. Buying waits for `appAccountToken`.

**Hors Pro.** `SharpitProTeaser` is Clinique's « hors Pro » card everywhere it stands: the
feature's name over the Pro pill, what it does in a sentence, « Essayer Pro » in ink, a border in the
coach's tone. It states no price: only the paywall quotes the App Store's.

**Subscription detail and refund (2026-11-25).** For an App Store subscription, `ProStore.loadAppleDetail`
reads this iPhone's current entitlement (verified only): the plan, a grace period's end and the
transaction. Réglages › Pro and Paramètres then read « Annuel · Renouvellement le … » and, in grace,
« … maintenu jusqu'au … » (`ProReadout.status(_:isPro:detail:)`). « Demander un remboursement » opens
Apple's own form (`refundRequestSheet`) on that transaction; the answer reaches the web through the
App Store's notification and the page reads `/api/v1/pro` again. No offer-code entry (set aside).
