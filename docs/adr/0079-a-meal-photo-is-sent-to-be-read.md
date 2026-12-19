# 79. A meal photo is sent to be read

Date: 2026-12-19

## Status

Accepted

Supersedes [ADR 0055](0055-a-photographed-meal-opens-describe-and-lab-labels-stay-deterministic.md) on one point only:
« the image never reaches SharpIt ». Its lab-label decision and the Visual Intelligence path stand. Pairs with
SHARPIT-WEBAPP ADR-215 (a photo is read and never stored).

## Context

Describing a meal in words is the slow part of logging it. The coach already takes a photo (`CoachPhoto`, made small,
stripped of its metadata, never stored); the food counter did not, and ADR 0055 said a meal's pixels never leave the
iPhone. A review of the photo path found three things to settle before any picture is sent from Nutrition: the athlete
is never told that a photo goes to a third-party AI (App Review 5.1.2(i)), a weight guessed from a picture is shown as
if it had been weighed, and a coach question refused by a cap loses its photo.

## Decision

1. **A meal can be photographed from the add sheet.** A camera button beside the barcode's (`FoodAddSheet`,
   « Photographier mon repas ») offers the camera, where there is one, or the library. The picture is prepared by
   `CoachPhoto.prepared(_:longEdge:)` at 768 pt (`mealLongEdge`; the coach keeps 1 024) and handed to
   `FoodDescribePage(arrivingPhoto:)` — open since the pick, in its wait (`MealPhotoArrival`) — which sends it at once to `POST /api/v1/food-log/describe` as
   `photo: "data:image/jpeg;base64,…"` beside the optional `description` (`FoodLogClient.describeBody`). The answer
   is the describe answer, unchanged, so the review, the grams and the logging are the ones a described meal has.
2. **Sent once.** A photo estimate is never retried by the app (`attempts: 1`): a timeout may hide an estimate
   already paid for. « Réessayer » is the athlete's. The server's French sentence is shown for 400, 402, 403, 422
   (no meal on the photo), 429 (the day's photo cap) and 503. 422 and 429 are final (`FoodDescribeRefusal`): the
   page's button is then « Décrire en mots », not « Réessayer ».
3. **Never stored.** The JPEG lives in the page's state and goes with the page: no file, no cache, no outbox.
4. **The wait is the review, redacted.** While the photo is read the page shows the photo (96 pt) beside the total
   and the review's own sections over placeholder dishes, `.redacted(reason: .placeholder)`, the rows breathing
   (`sharpitPlaceholderPulse`); the meal and the hour, which are the athlete's, are live. The arrival rides
   `SharpitMotion.reveal`, the dishes come with `.revealed`, the energy rolls (`numericText`). A failure keeps the
   photo with the server's sentence, « Réessayer » and « Décrire en mots ».
5. **A guess reads as a guess.** On a photo result every weight is rounded to 5 g (`DescribedFoodLine.photoGrams`)
   and shown « ≈ 150 g » until the athlete sets it (`isPhotoEstimate`), the thumbnail stays beside the total, and one
   slate line says « Estimé d'après la photo — corrige les quantités si besoin ».
6. **One notice before the first photo, for the coach and for a meal** (`PhotoSendingNoticeSheet`,
   `PhotoSendingPreference`): the photo is sent to SharpIt and read by its AI provider, it is not kept, its location
   data is removed, with the privacy policy one tap away and an explicit « Envoyer mes photos ». Neither the camera
   nor the library opens before the yes (`photoPicking(_:onImage:)`, the one way both screens pick a photo). The yes
   is kept on the iPhone and wiped with the account (`LocalAccountData`); « Pas maintenant » keeps nothing.
7. **Pro, checked before any upload.** The entry opens the camera only for an athlete known to be Pro
   (`MealPhotoEntry.opensCamera`); otherwise it opens the describe page's teaser, and that page sends nothing below Pro.
8. **A coach question refused keeps its photo.** When a turn carrying a photo is refused (402, 413, 429) or never
   leaves, before any word of an answer, `CoachStore` takes it out of the thread and puts the photo, the words and
   the subject back in the composer.

Demos: `SharpitScreenDemo describe-photo`, `describe-photo-refused`, `photo-notice`, `food-add`.

## Consequences

- The camera's purpose string names meal photos (sent to be read, not kept). App Privacy already declares photos
  for the coach; the privacy policy must name meal photos before the next App Store submission.
- Visual Intelligence's « Décrire ce repas » still sends Apple's labels as words, never pixels.
- A transport failure of a coach turn is first waited out by the cut-answer recovery (ADR-156, up to 300 s when the
  conversation is stored): the photo comes back in the composer only after it.
- The notice is one-way: there is no switch in Confidentialité to take the yes back short of signing out. Add one
  if the athlete asks.
- The camera, the library picker and the « Pro » pill on the entry cannot be driven in the simulator's demos: check
  them on an iPhone.
