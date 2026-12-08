# Private Cloud Compute — entitlement request draft (lot 3)

Form: https://developer.apple.com/contact/request/private-cloud-compute/ (signed in as the account
holder). Entitlement: `com.apple.developer.private-cloud-compute`. Without it,
`PrivateCloudComputeLanguageModel` traps at the first call (seen 2026-12-08, `probe.swift`).

## Prerequisite: App Store Small Business Program

PCC is offered with no cloud API cost to developers enrolled in the Small Business Program with fewer
than two million first-time App Store downloads (program page, read 2026-12-08). Enrol first, as the
Account Holder, after accepting the latest Paid Apps agreement in App Store Connect:
https://developer.apple.com/app-store/small-business-program/enroll/ — then request the entitlement.
Enrolment also lowers Apple's commission on Pro to 15 %.

## Draft answers (to adapt, then submit by hand)

**App.** SharpIt (iOS, `app.sharpit.ios`), a training coach for endurance athletes and triathletes.

**Use case.** The athlete asks their coach a question about their own training (« Can I do my
threshold run today after a short night? »). Today the answer comes from a third-party model through
our server, with the athlete's explicit AI-processing consent. We want to answer short, single-turn
coaching questions with `PrivateCloudComputeLanguageModel` instead, passing a compact summary of the
athlete's own day (sleep, readiness, planned session) that the app already holds, so the question
and its health context stay within Apple's Private Cloud Compute rather than reaching a third party.

**Why the on-device model is not enough.** Measured on 2026-12-08: the on-device model classifies
short notes well (9/10) but misreads structured health text (it took serum iron for ferritin and
invented a lab value on a date line). Coaching answers need the larger model.

**Volume.** One to three questions per active athlete per day; the app reads `quotaUsage` and falls
back to the existing server coach when the quota is reached.

**Data.** Only the athlete's own data, sent per request, never stored by us on Apple's side, never
used for advertising. HealthKit-derived values are sent only with the athlete's consent for this
use (a separate consent line in Réglages › Confidentialité).

## Before any code (once granted)

1. Measure the context size (`contextSize`) and French support (`supportsLocale`) on device.
2. Re-run the coach evaluation set against it: same questions, compare with the server coach on
   adherence to the plan, invented figures (regex diff as in `facts.swift`) and tone.
3. Decide the routing: PCC first with server fallback, or PCC only for Free (see below).

## Decision owed by the owner: AI for Free?

ADR-097 makes every AI coaching feature Pro. PCC costs SharpIt nothing per call, which removes the
cost reason behind that rule, not the product reason (Pro sells the coach). Options:

- **Keep ADR-097**: PCC only lowers Pro's cost. Simplest; no pricing change.
- **A small Free coach on PCC**: a few questions a day for Free, the full coach (memory, plan
  changes, tools) stays Pro. Needs a new ADR, paywall copy, and a measure of conversion.

**Decided 2026-12-08 by the owner: keep ADR-097.** PCC, once granted, only lowers the cost of Pro's coach; Free gets no AI coaching.
