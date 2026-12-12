# 57. The first run opens on the race the landing sold

Date: 2026-12-12

## Status

Accepted. Changes the wizard's order described in `SHARPIT-APP/Features/Onboarding/CLAUDE.md`;
builds on `docs/adr/0031` (effort first) and `0035` (Clinique).

## Context

A journey audit on 2026-12-11 followed a stranger from sharpit.app to Résumé. It compared each screen
with the positioning: a race triathlete, a plan that repairs itself, plan adherence in weeks 1–4.

- **sharpit.app promises a plan.** It sells « Tu rates une séance, ton plan triathlon se recale. Une
  décision chaque matin. »
- **The app opened on something else.** Its welcome said « L'intelligence de ton entraînement. »,
  followed by four promises: nights, a session, nutrition and a coach.
- **The race came late.** The wizard opened on an identity form (« Construisons ton coach »). The race
  only came at step 6 of 10.
- **The first value came last.** It was the generated week, at step 10. For a free account that week
  is behind the paywall, and nothing before step 10 said that the coaching is Pro.
- **Waits with nothing behind them.** After sign-up there were two splashes in a row. After the last
  step there was a scripted bootstrap of about 6 s, commented « no real work ».
- **Day 1 had nothing.** The week starts tomorrow, so on the first day Résumé was empty and asked for
  a watch again.
- **Notifications were asked unannounced.** iOS's prompt fired during Résumé's arrival, with no
  explanation first.

## Decision

We open the first run on the race and say what sharpit.app said.

- **The race comes first.** The wizard follows `OnboardingStep.order`:
  1. Sports
  2. Objectif
  3. Toi
  4. Ta semaine
  5. Ce que tu viens chercher
  6. Matériel
  7. Corps
  8. Confidentialité
  9. Sources
  10. Première semaine

  The enum's raw values keep their declaration order, because step memories and drafts on iPhones
  store them. Corps stays the last step before the account.
- **The welcome repeats the landing.** It uses the landing's headline, and its four lines are:
  - a plan built toward the race,
  - a decision each morning,
  - the plan repaired after a missed session,
  - reasons shown.
- **Pro is said before the account.** The coaching row of « Ce que tu viens chercher » says it comes
  with SharpIt Pro and that the athlete's data stays free.
- **No wait without work.** The wizard's loading phase draws no splash, and a finished wizard goes
  straight to Résumé.
- **Day 1 shows the plan.** Résumé's empty day shows the next planned session.
- **Notifications are announced first.** A one-time primer explains them before iOS's own prompt.

## Options considered

### Option A — Keep the order, reword only

- **Pros:** no test or navigation change.
- **Cons:** the race stays at step 6, after equipment and the weekly template.
- Rejected.

### Option B — Race first through a separate order list (chosen)

- **Pros:**
  - The race arrives on screen 2.
  - The raw values, and so the stored step memories and drafts, stay valid.
- **Cons:** the declaration order no longer reads as the path, so the order lives in `order`.

### Option C — Move every skippable step after the first week

- **Pros:** the shortest path to value.
- **Cons:** it needs post-onboarding prompts (« affine ton plan ») that do not exist yet. The coach
  would also write the first week without equipment and injuries.
- Deferred.

## Consequences

### Positive

- The first two screens after the App Store name the race and the self-repairing plan.
- The paywall on the first week is announced at the motivation step.
- About 6 s of scripted pacing and one splash are gone from every new account's path.
- Day 1 on Résumé shows the first planned session instead of an empty card.

### Negative

- About 25 store tests walked the old order and had to be rewritten.
- A draft saved under the old order reopens on the same step, but its position in the dashes
  changes.
- The identity's four fields still come before the account. Making them optional remains open.

### Neutral

- The coach still reads the same answers. Only the order in which they are asked changes.

## References

- Journey audit, 2026-12-11 (`journey-audit-2026-12-11.md`, kept beside the repositories)
- `docs/adr/0031`, `docs/adr/0035`; SHARPIT ADR-097 (coaching is Pro)
