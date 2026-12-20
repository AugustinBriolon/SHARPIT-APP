# 80. Three meal photos a week are free

Date: 2026-12-20

## Status

Accepted

Amends [ADR 0079](0079-a-meal-photo-is-sent-to-be-read.md) on one point: the meal photo is no longer Pro-only.
What is sent, the one-time notice and the redacted wait stand.

## Context

The meal photo shipped as Pro. A Free athlete tapping the camera met a teaser and never saw what a read looks like,
and a limit reached (the day's cap) was an error sentence at the end of an upload. The owner's decisions
(2026-12-20): a Free athlete reads three photos per rolling seven days, Pro keeps twenty per rolling day and gains a
deeper read; a limit is known before sending and never a dead end; reliability is shown on the screen — each
figure's source — and never claimed against another app.

## Decision

1. **The camera is open to everyone.** `MealPhotoEntry` and the « Pro » pill on the camera button are gone. Describing
   a meal in words stays Pro: below Pro the describe page still shows its teaser unless a photo is on its way, and a
   `403 pro_required` (read from `code`, or the older `error`) is the teaser, never an error line.
2. **The allowance is known before sending** (`MealPhotoAllowance`, `GET /api/v1/food-log/photo-quota`, read when
   the add sheet opens, refreshed from each describe answer's `photoQuota`). The app never counts: only a successful
   read moves the figure, because only the server's answer states it. The source dialog and the review say it
   quietly (`MealPhotoAllowanceReadout.remainingLine`): always below Pro (« 2 photos restantes cette semaine »,
   « 1 photo restante cette semaine »), with Pro only from three left today.
3. **A spent allowance opens no camera and sends nothing.** Below Pro the tap pushes `MealPhotoCapTeaser`
   (`SharpitProTeaser`, as the free week does), which names the day the next photo opens from `nextAt` in the
   athlete's calendar (`nextDay`: « aujourd'hui à 18:30 », « demain », else the weekday). With Pro an alert offers
   « Décrire en mots ». A `429 photo_cap` that arrives anyway carries the allowance (`FoodDescribeRefusal.photoQuota`)
   and ends the same way. An allowance that could not be read lets the camera open: the server decides.
4. **Pro reads deeper, on a photo.** « La lecture du coach » (`MealPhotoCoachReading`): the answer's
   `reading.sentences`, computed by the server's rules with no model call, in the bordered card of a coach reading.
   « Préciser » returns to the words with the photo kept, where the coach's dictation (`CoachDictation`,
   `DictationLevelDots`) writes them as they are heard. A food read `medium` or `low` says « à vérifier » on its
   source line and, opened, offers up to two alternatives: a tap swaps name, per-100 g values and source, keeps the
   grams, and puts the first read among the choices so it can be undone (`DescribedFoodLine.choose`).
5. **Every figure names its source, for everyone.** A food's second line reads `source` in plain words
   (`DescribedFoodSource`: Table Ciqual, Open Food Facts, Déjà mangé, Ton aliment, Donnée de l’enseigne, Estimation)
   where `match` says nothing; the earlier `match` words win when it is told (the catalogue's name, a chain's country). The review says « Chaque chiffre a sa source. Rien
   n'est enregistré sans toi. » No comparison with another app, no figure that is not computed.
6. **One Pro line, never a wall.** At the foot of a Free athlete's photo review, `MealPhotoProLine` names what Pro
   adds and opens the paywall; the paywall's perks gain `meal-photo-reading`, the app's own line.

Demos: `SharpitScreenDemo describe-photo` (Pro), `describe-photo-free`, `describe-photo-cap`.

## Consequences

- Every addition to the wire is optional: an older server answers as before (no count line, no reading, the
  `match` words), and a Free photo it refuses as `pro_required` shows the describe teaser.
- An alternative carries no product id: a food swapped for one is logged on its per-100 g values as an estimated
  food (`FoodQuickAdd`), without a health score.
- `ProPerkLine.all` now holds one id the server's `pro-perks.ts` does not list.
- The camera, the source dialog's count line and live dictation cannot be driven in the simulator's demos: check
  them on an iPhone.
