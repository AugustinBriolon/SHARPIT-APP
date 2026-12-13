# 58. The first run asks one question a screen

Date: 2026-12-13

## Status

Accepted. Changes the wizard's order set by `docs/adr/0057` (the race still comes first); builds on
`docs/adr/0035` (Clinique) and `docs/adr/0039` (the paywall's rising loop).

## Context

The athlete reviewed the first run on a design canvas on 2026-12-13, in three rounds of comments.

- **A screen asked several things.** « Ton objectif » held the three kinds of goal and, under them,
  the race's sport, distance, date, name, aim and place. « Toi » held four fields.
- **The sports did not fit one screen.** Seven sports in two columns, each with a subtitle, ran past
  the fold on an iPhone 17.
- **The account arrived unannounced.** « Continuer et créer mon compte » on Corps opened the sign-up
  drawer over the silhouette, with one line of reason.
- **Controls differed from line to line.** Confidentialité used three checkboxes, « Tout accepter » and
  two more checkboxes. Sources mixed switches and « Connecter » capsules.
- **The welcome was a static list**, while the paywall, which sells the same promise, shows its lines
  rising in a loop.

The athlete's rule: a screen is understood at a glance, answered fast, and left. The number of
screens does not matter.

## Decision

We ask one question a screen.

- **The path** follows `OnboardingStep.order`:
  1. Sports
  2. Objectif (the three choices)
  3. The goal's detail (the race's sport, distance and date, or the figure)
  4. Toi (first name, sex, birth date)
  5. Ta taille
  6. Ta semaine
  7. Ce que tu viens chercher
  8. Matériel
  9. Corps
  10. Compte (before sign-up only)
  11. Confidentialité (only when owed)
  12. Sources
  13. Première semaine
- **Three cases are added last** to the enum (`goalDetail`, `measures`, `account`), so the raw values
  stored in step memories and drafts stay valid.
- **The path is computed** (`OnboardingStore.path`). « Garder la forme » has no detail page and sends
  its goal from the choice. « Passer » on Objectif or on its detail leaves both.
- **Sports are three across**, a glyph and a name, so all seven show at once.
- **The identity is written once**, when Ta taille is left.
- **The account has a page.** « Garde tes réponses » reads the answers back (`OnboardingStore.recap`),
  and its button opens the sign-up drawer.
- **Confidentialité and Sources are switches.** Health is required, AI and Apple Intelligence are
  optional. The two documents are named above « Accepter et continuer », which accepts them. An OAuth
  source's switch opens its sign-in and unlinks when turned off.
- **The welcome is built like the paywall**: six lines rising in a loop (`ProPerkConveyor`).
- **The first week is kept, not applied.** Its button reads « Garder cette semaine », and a free
  athlete's way out reads « Continuer gratuitement ». No button asks for another generation.

## Options considered

### Option A — Keep ten screens, tidy each

- **Pros:** no change to the store or its tests.
- **Cons:** Objectif and Toi still ask several things, which is what the athlete refused.
- Rejected.

### Option B — One question a screen, the account before the consents (chosen)

- **Pros:**
  - Each screen holds one answer.
  - The account is asked on a page that says why.
  - No server change.
- **Cons:** twelve or thirteen dashes in the header instead of ten.

### Option C — The account and the paywall after the first week

This is the canvas's order: the athlete sees the week, then signs up to keep it.

- **Pros:** the value is shown before anything is asked.
- **Cons:** `/api/v1/coach/plan` writes the week and needs the account and the AI consent. The
  consents and the sources need the account too. It would take a week generated without an account,
  which the server does not offer.
- Rejected until the server can plan a week for a visitor.

### Option D — Ask the weight beside the height

- **Pros:** the canvas drew it, on a wheel with no good or bad zone.
- **Cons:** the profile holds `targetWeightKg` only, and `/api/v1/body-composition` is read-only. There
  is nowhere to write a typed weight.
- Rejected. A scale's reading comes through Apple Santé or Withings on Sources.

### Option E — Matériel as tiles

- **Pros:** closer to the canvas.
- **Cons:** the page already lists every item of the chosen sports, each with its drawing, what it
  changes for the coach and a switch, as the athlete chose on 2026-11-24. Tiles would drop the
  sentence that says what an item changes.
- Rejected: the page is kept as it is.

## Consequences

### Positive

- Sports, Objectif, Toi and Ta taille each fit an iPhone 17 screen without scrolling.
- The sign-up drawer no longer opens over Corps: a page with the athlete's own answers comes first.
- Confidentialité goes from five checkboxes and a capsule to two or three switches.
- Every control on Sources is a switch.

### Negative

- The header shows twelve dashes with an account and thirteen before one.
- An athlete who skips the goal and then goes back from Toi lands on the goal's detail page.
- The terms and the privacy policy are accepted by a button under their names, no longer by a
  checkbox each. Health data keeps its own explicit switch.
- Turning an OAuth source's switch off in the wizard unlinks it, which the capsule did not offer.
- 22 store tests walked the old order and were rewritten.

### Neutral

- The coach reads the same answers. The writes, their order and their routes are unchanged.
- No weight is asked.

## References

- Design canvas « Onboarding SharpIt — refonte sans scroll », comments of 2026-12-13
- `docs/adr/0057`, `docs/adr/0035`, `docs/adr/0039`; SHARPIT ADR-097 (coaching is Pro)
