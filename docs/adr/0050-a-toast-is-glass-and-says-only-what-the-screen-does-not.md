# 50. A toast is glass, and says only what the screen does not

Date: 2026-12-04

## Status

Accepted. Narrows `docs/adr/0008` on what earns the toast; widens `docs/adr/0046` to the toast.

## Context

The athlete asked for the in-app notifications to take Liquid Glass and for their wording to be
more relevant (2026-12-04).

Reading the 28 calls of `SharpitToastCenter` showed:

- The pill drew an opaque card at 96 % over a material, a hairline and a shadow: on iOS 26 the
  only floating surface on screen that was not glass, beside the tab bar and the coach's composer.
- About a third of its code, a rich notification (title, avatar, accent, action, `trigger`), was
  called by no screen; only its tests used it.
- Two toasts repeated what the screen already showed. « Synchronisé » closed every pull, although
  the toast's own comment said a settled sync is not news and the refreshed page shows it.
  « Vérification des sources… » covered Connexions on each visit, while the list drew its own
  placeholder and the pull its own spinner.
- Wording: « Séance liée avec succès » (filler), « Ressenti noté ✓ » (a check mark in the text,
  beside the check symbol), and two counts built from French letters glued in code
  (« \(count) séance\(s) ajoutée\(s) »), which read « 3 sessions addeds » in English.

## Decision

- The toast is the system's own shape (« Mode silencieux », « Copié »): a glyph and one line on
  a pill of interactive Liquid Glass (`sharpitGlassControl`), which floats over the content and
  answers the finger (tap, swipe up). Under Reduce Transparency, and before iOS 26, the opaque
  card. Its text is `.primary`, so glass keeps it legible on any content.
- **One line, never cut** (the athlete's call, 2026-12-04): a toast says the fact a message opens
  on — its first sentence, without its full stop (`SharpitToastCenter.brief`): « Pas de connexion
  internet », where the page says « Pas de connexion internet. Vérifie ton réseau, puis
  réessaie. ». Toast-only texts are written short (« Hors ligne : Garmin reste relié »). Only a
  long name may shrink the line, to 80 %.
- It arrives from under the status bar, a touch scaled up from 96 %, and leaves by the same path
  in 0.18 s: faster than it came, since it is no longer being read.
- The rich notification is removed; the toast carries a message, a symbol and a tone.
- A toast says only what the screen does not: an action that left the screen (a sheet closed
  on « Séance liée », « Ressenti noté », « 3 séances ajoutées au plan »), a background job in
  progress (« Synchronisation… »), or a failure. Never the end of a sync, never a read the page
  already shows loading.
- A count in a toast has a singular and a plural key, chosen in code — never letters glued on.

## Options considered

### Option A — Glass pill, fewer toasts, plural keys (chosen)

- Matches the system's floating chrome; the code shrinks.
- Glass over a busy page (a map, a photo) is less contrasted than the old card; checked on screen.

### Option B — Keep the card, reword only

- No visual risk.
- The toast stays the one floating surface that is not glass on iOS 26, against the athlete's ask.

### Option C — A toast for every outcome, success included

- The athlete is told everything.
- Every pull of every page would end on « Synchronisé »: the noise `docs/adr/0008` warned of.

## Consequences

### Positive

- Opening Connexions or pulling Résumé no longer shows a toast that the page itself already says.
- Counts read correctly in French and in English (« 1 séance ajoutée au plan », « 1 session added »).
- About 180 lines of unused notification code and its three tests are gone.
- Every toast reads in one glance: one line, the fact first.

### Negative

- A toast drops the advice its message carried (« réessaie… »); the page keeps the long form, and
  a server's message is cut to its first sentence.

- A sync that ends gives no word of its own: the athlete reads the refreshed page.
- Glass contrast depends on what scrolls under it; Reduce Transparency is the fallback.

### Neutral

- The toast's slot, token and swipe stay as they were.

## References

- `SHARPIT-APP/DesignSystem/SharpitToast.swift`, `SharpitGlass.swift`
- `docs/adr/0008`, `docs/adr/0046`
