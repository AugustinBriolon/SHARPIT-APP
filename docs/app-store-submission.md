# App Store submission — SharpIt 1.0

Where SharpIt stands before its first App Store review, and what only the account holder can do in
App Store Connect. Order follows the launch plan: legal → iOS compliance → payment and infra → beta.

## Done in code

| Item | Where |
|---|---|
| Privacy manifest, app (collected data, required-reason APIs: UserDefaults `CA92.1` + `1C8F.1` app group, file timestamp `C617.1`) | `SHARPIT-APP/PrivacyInfo.xcprivacy` |
| Privacy manifest, widget extension (UserDefaults through the app group, no collection) | `SharpItWidgets/PrivacyInfo.xcprivacy` |
| No iCloud entitlement: health data never leaves for iCloud | no `com.apple.developer.icloud-*` in any `.entitlements` |
| No WeatherKit and no location: weather is the server's forecast on each session | iOS ADR 0041 |
| Export compliance: `ITSAppUsesNonExemptEncryption = NO` (HTTPS only) | build settings, app target |
| Usage strings: Health read/write, camera, microphone, speech, calendars, Bluetooth | build settings `INFOPLIST_KEY_NS*` |
| Account deletion in the app | Paramètres › Confidentialité |
| Garmin through its Connect Developer Program only: in-app OAuth, data by push (guideline 5.2.2) | iOS ADR 0024 (supersedes 0013, 0023) |
| SharpIt Pro: StoreKit 2 paywall (`SharpitProPaywallSheet`, App Store prices and intro offer from `Product`) with `appAccountToken`, restore, manage, auto-renew notice, Terms + Privacy links | `Features/Pro/SharpitProPaywallSheet.swift`, `Features/Pro/ProView.swift` |
| Every transaction verified by the server (JWS against Apple's roots), tier derived server-side | SHARPIT ADR-044, `/api/v1/billing/apple/verify` |
| App Store Server Notifications V2 (renewal, expiry, grace, billing retry, refund, revoke) | `/api/billing/apple/notifications` |
| French + English: String Catalog (`SharpItShared/Localizable.xcstrings`, `SHARPIT-APP/InfoPlist.xcstrings`), Paramètres › Langue, English for any other device language; server copy, pushes and coach follow | iOS ADR 0019, SHARPIT ADR-096 |
| Local StoreKit testing: `Config/SharpitPro.storekit`, preselected in the shared scheme; a dev API accepts its `Xcode` transactions, a production build never does | `ProProductsTests`, `apple-verifier.test.ts` |

## Subscription metadata (proposal)

Mirrors `Config/SharpitPro.storekit`. The product ids are fixed in code (`SharpitProProduct`).

| Field | Monthly | Yearly |
|---|---|---|
| Subscription group | SharpIt Pro | SharpIt Pro |
| Product id | `app.sharpit.pro.monthly` | `app.sharpit.pro.yearly` |
| Reference name | SharpIt Pro Monthly | SharpIt Pro Yearly |
| Duration | 1 month | 1 year |
| Price (France, base) | 12,99 € | 99,99 € (≈ 35 % off 12 months) |
| Display name (fr) | SharpIt Pro — mensuel | SharpIt Pro — annuel |
| Description (fr) | Bilan hebdomadaire, analyse de séance et lecture coach du journal. | same |
| Display name (en) | SharpIt Pro — Monthly | SharpIt Pro — Yearly |
| Description (en) | Weekly summary, session analysis and the coach's reading of your journal. | same |
| Group display name (en) | SharpIt Pro | |
| Group display name (fr) | SharpIt Pro | |
| Family Sharing | off | off |
| Introductory offer | Pay as you go, 1 month at 6,49 € (−50 %), all territories (SHARPIT ADR-097) | none |

Review screenshot of the paywall: Paramètres › SharpIt Pro on a free account.

**The paywall sells what the app does** (guidelines 2.3.1, 3.1.2(c)). Since 2026-11-24 it lists the
perks of `pro-perks.ts`, one sentence each (`ProPerkLine.all`). Checked against the app on
2026-11-25:

- « Envoi vers la montre » exists for a Garmin watch and for run, ride and swim sessions only
  (`WatchPushState.canSend`); the sentence says so.
- « Accès anticipé » had no mechanism in the app: it was removed from `pro-perks.ts`, the help
  article and `ProPerkLine.all` on 2026-11-25. The list is ten perks.
- The paywall changed on 2026-11-24: the review screenshot of the subscription in App Store Connect
  and the App Store screenshots that show the paywall or the Coach tab are to be shot again.

## Localization (App Store Connect)

The app ships in French and English (iOS ADR 0019). App Store Connect lists a language for each
localization added to the version; the primary language decides the fallback in every other
storefront.

- **Primary language: English (U.K. or U.S.)**, so storefronts outside France read English, and add
  **French** as a second localization. Keeping French primary would show French metadata worldwide.
- **App name**: SharpIt (both). **Subtitle** (30 chars): fr « Ton coach triathlon et endurance »,
  en “Your triathlon & endurance coach”.
- **Promotional text** (en): “A coach that reads your night, your load and your plan every morning,
  and tells you what today's session should be.”
- **Description** (en), first lines: “SharpIt reads your sleep, heart rate, HRV and training from your
  watch through Apple Health, and turns them into one decision each morning: train, go easy or rest.
  Your plan adapts when life gets in the way, and the coach answers questions about your own data.”
  Then the same feature list as the French description, translated.
- **Keywords** (en, 100 chars): `triathlon,training plan,endurance,coach,HRV,recovery,running,cycling,swim,ironman`
- **What's New** (en): “First release.”
- **Screenshots**: one set per language. Shoot English with Paramètres › Langue › English (or a
  simulator in English), same screens as listed below.
- **Subscriptions**: add the English display names and descriptions above to both products and the
  group, or English storefronts show the French ones.
- **Privacy policy / Terms**: `sharpit.app/privacy` and the terms are French only. Apple accepts
  that, but an English version (or a translated summary) is worth adding before marketing abroad.
- **Review notes**: add “The app follows the device language (French or English); Settings ›
  Langue / Language switches it.”

## App Privacy answers (App Store Connect › App Privacy)

Matches the manifest. Tracking: **No**. For every type below: linked to the user, not used for
tracking, purpose App Functionality.

- Health & Fitness: Health, Fitness
- Location: Precise Location — an Apple Health workout's route goes up with it (`HealthWorkout.latlng`). Added for 1.1 (2026-12-05): it was collected since 1.0 but not declared.
- Identifiers: User ID
- Contact Info: Email Address, Name
- Purchases: Purchase History
- User Content: Other User Content (journal, coach questions, food log)
- Diagnostics: Crash Data (Sentry, no personal data)

## Review notes (App Review Information)

Update `docs/beta-testflight.md` « Beta App Review notes » with the demo account and add:

> Compte de démonstration : <email> / <mot de passe> — athlète « Athlète Démo », plan et
> historique déjà remplis. SharpIt Pro se teste depuis Paramètres › SharpIt Pro avec un compte
> Sandbox ; l'achat est vérifié par notre serveur (App Store Server API) puis le palier passe Pro.
> Apple Santé est optionnel et en lecture/écriture limitée (journal alimentaire, poids). Les données
> de santé ne sont jamais synchronisées sur iCloud.

## Version 1.4 — App Review gate (2026-12-26)

`MARKETING_VERSION` is 1.4: Apple closed the 1.3 train once 1.3 was approved, and refused every upload
from 2026-12-23 on. Checked for TestFlight, from the last accepted build (`bc6b6672`, 2026-12-18).

| Change | Verdict | Guideline |
| --- | --- | --- |
| A photo of a meal, or joined to a question for the coach, is read by the AI provider | risk — notice and explicit yes before the first one, purpose string and manifest say it, and the privacy policy since 2026-12-26 | 5.1.1(i), 5.1.2(i) |
| The new design replaces the first one for everyone, without a switch (`docs/adr/0103`, 2026-12-28) | pass — same consents, purchases, restore, export and account deletion, checked page by page; screenshots of 1.4 to be redone | 2.3.3, 2.3.7 |
| Onboarding, sore zones, coach composer and data cards, iOS 26 at least | pass — no new permission, background mode or purchase | 2.1, 2.5.1 |

Second pass the same day, from build `202612261103`:

| Change | Verdict | Guideline |
| --- | --- | --- |
| Exercises are shown on a scanned body, in the shipped pages too | pass — BodyParts3D, CC Attribution 4.0, credited at the foot of each exercise's page and of the muscles page | 5.2.1 |
| Exercise programmes for a sore place | risk, accepted by the owner on 2026-12-28 — no diagnosis, signs that call for a doctor stand first; no physiotherapist has reviewed them | 1.4.1 |
| The day's ring coloured by heart rate, steps and energy (`Steel/`) | pass — types already read and declared, read on the iPhone and not sent | 5.1.1, 5.1.3 |
| Supersets, « Vitesse », starting strength from Semaine | pass — no new permission, background mode or purchase | 2.1, 2.5.1 |
| The figures redrawn: hands, joints, equipment, the camera of the exercise page | pass — no new data, permission or network call; the scan is still credited where it is shown | 2.1, 5.2.1 |

**Before the App Store submission**, in order:

1. The pain programmes ship as they are, shown to everyone: the owner's decision, 2026-12-28, without waiting for a
   physiotherapist's review.
2. App Privacy: check that Photos is published.
3. All the screenshots redone, iPhone and iPad, French and English (list under « Screenshots »): the
   ones online show the first design (2.3.3).
4. The new design looked at on an iPad, portrait and landscape: the store page promises it.
5. A purchase and a restore with a Sandbox account on the TestFlight build.
6. Clerk Device Trust off, then the `review-sign-in` workflow green (see below).
7. Version 1.4 created in App Store Connect with `metadata/version/1.4`, a build attached, and the
   athlete's clear yes before « Submit for Review ».

1.4 asks for iOS 26; 1.3 ran on iOS 18. An iPhone that stays on an older system keeps 1.3, whose
server routes must therefore stay. What's New says it.

The description no longer counts the rules: « 18 contrôles » dated from 1.0, there are more since,
and the week is written by rules, not by the coach (SHARPIT ADR-201).

Pass of 2026-12-29, from build `202612281710` (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Jour shows the day's battery, steps and stress; « Body Battery » is the watch's own, received through the Connect Developer Program | risk — a Garmin name, used only for Garmin's own measure; explained in the review notes below. Garmin's brand rules for it are still to be checked before an App Store submission | 5.2.1, 5.2.2 |
| Without it, « Énergie » is computed from the heart and the night | pass — said to be computed under the curve, no accuracy claimed, never read by the training advice | 1.4.1 |
| A check and a score on sessions done, trips over kept on their week, pictures of a described meal | pass — no new permission, background mode, purchase or kind of data sent | 2.1, 2.5.4, 5.1.1 |

Second pass of 2026-12-29, the two commits since `c1eee3fb` (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Semaine: a failed « Je suis fatigué » can be asked again or left, it was a dead end | pass — same request, same consent, nothing new sent | 2.1, 5.1.2 |
| Without Pro, the same place opens the app's own subscription page | pass — in-app purchase only, no outside link | 3.1.1, 3.1.2 |
| Coach: a question whose answer failed can be sent again | pass — same question to the same coach, behind the same AI consent | 2.1, 5.1.2 |

Third pass of 2026-12-29, the one commit since build `202612291132` (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Jour's ring and the week's rail stay round and in place when an iPad turns or opens its sidebar, seen on an iPad mini | pass — a drawing fixed with public APIs, nothing new asked, sent or sold | 2.1, 2.5.1 |

Fourth pass of 2026-12-29, the sources' grid and sheet (guidelines and the HIG's Privacy page read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| « Tes sources » and « Relie tes applis » are a grid; a tile opens a sheet that links the source or lets it go | pass — same sources, same permissions, same data as before; consent is withdrawn from the same sheet | 2.1, 5.1.1 |
| A page before iOS's own window for Apple Santé and the calendar | pass — one button, « Continuer », that opens the window; nothing to close, cancel or imitate it | HIG Privacy |
| What each source reads and writes is said before it is linked | pass — checked against the scopes the server asks for; « Lecture seule » said of Strava and Withings only | 2.3, 5.1.1, 5.1.3 |
| The providers' own marks, larger than before | pass — unaltered, only to name the service linked | 5.2 |

Fifth pass of 2026-12-29, the meals' page while it is read (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Nutrition: a day still loading, or that failed, shows blanks instead of « rien de noté » and zeros | pass — display only, nothing new asked, sent or sold | 2.1 |

Pass of 2026-12-29 on the order of the sources (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| « Ordre des sources »: a page of lists to drag replaces the roles given in menus | pass — the same choice given another way; nothing new asked, sent or sold | 2.1, 5.1.1 |
| Strava ranked first reads « Fait foi si elle arrive d’abord » | pass — says what the server does, and no Strava measure takes a watch's place where the coach reads | 2.3, 5.1.2 |

Pass of 2026-12-29 on the pages of « Toi » (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| « Tes objectifs » and « Tes aliments » are pages of their own, opened from « Toi » | pass — the same goals and foods, arranged; nothing new asked, sent or sold | 2.1, 5.1.1 |

Pass of 2026-12-29 on the day's decision, the coach and Garmin's credit (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Today's change of plan is settled in the coach's sheet over Jour, at a length the athlete chooses, and can be taken back | pass — nothing new asked, sent or sold; the coach answers behind the same AI consent and never writes the plan itself | 2.1, 5.1.2(i) |
| The effort a length leads to is shown against the athlete's zone | pass — a training load of the app's own, no health measure nor accuracy claimed | 1.4.1 |
| Two buttons on the morning's notification | pass — they name no length, direction nor health figure, ask for the unlock, and the same choice stands in the app | 4.5.4, 2.5.16 |
| Answers given while the coach still writes are carried out; the mark only counts messages | pass — a dead end removed | 2.1 |
| « Garmin » and the watch's model beside its measures | pass — the credit Garmin's API Brand Guidelines ask for, only on what a Garmin watch measured | 5.2.1, 5.2.2 |
| « Body Battery » as the name of the watch's own measure | risk, unchanged — to be asked of Garmin before an App Store submission; no bar to TestFlight | 5.2.1 |
| Maps, rings, texts and lines on iPad and iPhone | pass — display only | 2.1 |

Second pass of 2026-12-29 on the day's decision, the one commit since `9d0a86f2` (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| The proposal names its cause, with the morning's recovery score | pass — an index of the app's own, already shown on Jour; no accuracy nor medical claim | 1.4.1 |
| A session's check is green or gold, with « Comme prévu », in place of a percent; softer haptics under the grip | pass — display only | 2.1 |
| The morning notification's buttons are reworded | pass — still no health figure in them | 4.5.4 |

Pass of 2026-12-30 on gaps, corners and row arrows, the one commit since build `202612292106` (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Gaps, corners, row arrows and two touch targets follow the design system | pass — display only, nothing new asked, sent or sold | 2.1 |
| The subscription page moves by a few points | pass — prices, renewal terms, « Restaurer », terms and privacy still shown, seen on screen | 3.1.2 |

Second pass of 2026-12-30, the one commit since build `202612301301` (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| « Donner un avis » shows an envelope in place of a pencil | pass — same page, nothing new asked, sent or sold | 2.1, 2.3 |

Third pass of 2026-12-30, one more commit since build `202612301301` (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| « Ton état », back to « Actif », offers « Adapter ma semaine » | pass — opens the adjustment page already there, no new data | 2.1, 5.1.1 |
| The push asking for the next goal opens the season | pass — follows the session reminders' switch, carries no measure | 4.5.4 |

Fourth pass of 2026-12-30, one more commit (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Jour says « Reste facile, allège ta séance. » when the verdict asks for less than a hard session | pass — reads a verdict already sent, opens pages already there, training advice and not medical | 2.1, 1.4.1 |

Pass of 2026-12-30 on the page of a done session, since `cc362d28` (guidelines read the same day, last updated 2026-10-16):

| Change | Verdict | Guideline |
| --- | --- | --- |
| The page of a session is laid out in cards under four names | pass — display only, our own components, colours and drawings; no other app's asset, name or text | 2.1, 4.1, 5.2.1 |
| « Récupération du cœur »: the biggest drop of the heart in one minute, worked out on the iPhone from the recording already read | pass — the card says how it is worked out and that it is no medical advice; nothing shown when the recording is too sparse; not judged | 1.4.1 |
| « Effort modéré » and its ring, « Répartition estimée » | pass — the share of time behind the word is shown, the muscles are said to be estimated | 1.4.1, 2.3.1 |
| Nothing new is collected or sent | pass — no App Privacy change | 5.1.1, 5.1.3 |

Pass of 2026-12-31, the two commits since build `202612302155` (guidelines read the same day, last updated 2026-10-16):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Text has six sizes, the subscription page included | pass — display only; prices, renewal terms, « Restaurer », terms and privacy still shown, seen on screen | 2.1, 3.1.2 |
| The day is read without waiting for Apple Health | pass — the same Health reads, nothing new asked, sent or kept | 2.1, 5.1.3 |

Second pass of 2026-12-31, one more commit since build `202612302155` (guidelines read the same day):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Garmin's sync waits 20 seconds at most for Apple Health's | pass — the same data under the same consents, nothing new asked, sent or kept | 2.1, 5.1.3 |

Third pass of 2026-12-31, the session to come and the done one, since `8eec883c` (guidelines read again the same day, last updated 2026-10-16):

| Change | Verdict | Guideline |
| --- | --- | --- |
| A session to come is read in cards (« La séance », « Te préparer », « Muscles »…) | pass — the same data and actions as before, laid out again; the demo account reaches it from Semaine | 2.1, 2.3.1 |
| « Conformité au plan » opens what it is made of | pass — what was asked against what was measured, the score said to be the coach's estimate | 1.4.1 |
| The muscles on the body, front and back | pass — said to be estimated or asked for; the scan's CC BY credit stands on the card | 1.4.1, 5.2.1 |
| The goal a session prepares | pass — the season's own forecast, already shown on the goal's page | 2.1 |
| The layout of the cards | pass — our own drawings, words and components | 4.1 |
| Nothing new is collected, sent or asked for | pass — no App Privacy change, no permission | 5.1.1, 5.1.3 |

Fourth pass of 2026-12-31, two cut texts and the store pictures, since `febb1d22` (guidelines read again the same day, last updated 2026-10-16):

| Change | Verdict | Guideline |
| --- | --- | --- |
| A week's dates and a sensitive area's name shrink instead of being cut, in English on iPhone | pass — display only | 2.1 |
| The store pictures are taken again on the current pages | pass — the app in use, a made-up athlete, nothing the build does not show | 2.3.3, 2.3.9 |

Pass of 2026-12-31 on the bricks, since `22dd4b7e` (guidelines read the same day, last updated 2026-10-16):

| Change | Verdict | Guideline |
| --- | --- | --- |
| Sports done one after the other are read in cards, to come and done | pass — the same data and answers as before, laid out again; reached from Semaine | 2.1, 2.3.1 |
| The muscles of a chain, each sport for its own load | pass — said to be estimated or asked for, the scan's credit on the card | 1.4.1, 5.2.1 |
| A triathlon's sign, missing at the head of its page | pass — a drawing put back | 2.1 |
| Nothing new is collected, sent or asked for | pass — no App Privacy change, no permission | 5.1.1, 5.1.3 |

Pass of 2026-12-31 on the corrections of the session pages, since `d0f74ccc` (guidelines read the same day, last updated 2026-10-16):

| Change | Verdict | Guideline |
| --- | --- | --- |
| An answer that could not be saved is sent again; a forecast, an end and a load are only said when they are true | pass — faults put right | 2.1, 2.3.1 |
| A session changed after it was sent offers to update the watch | pass — the same sending, on a touch | 2.1 |
| The largest text sizes and small iPhones | pass — nothing cut, seen on screen | 2.1 |
| Nothing new is collected, sent or asked for | pass — no App Privacy change, no permission | 5.1.1, 5.1.3 |

Pass of 2026-12-31 on the session pages without boxes and on Jour, since `d56ae734` (guidelines read the same day, last updated 2026-10-16):

| Change | Verdict | Guideline |
| --- | --- | --- |
| A session, done or to come, is read on one ground, its sections set apart by the gap and by large figures | pass — the same data and actions, laid out again; our own drawings and components | 2.1, 4.1 |
| « Garmin » under Jour's gauges becomes « Source : Garmin », under the ring | pass — the credit stays on screen, beside the measures, and says what it is | 5.2.1, 5.2.2 |
| The App Store picture of a run's page showed the old layout | pass — taken again and replaced the same day in the 1.4 listing, iPhone 6.9" and 6.1" and iPad, French and English | 2.3.3 |
| Nothing new is collected, sent or asked for | pass — no App Privacy change, no permission | 5.1.1, 5.1.3 |

Review notes to add for 1.4:

> Nouveautés 1.4 : Nutrition › « + » › appareil photo : une photo du repas est envoyée pour en estimer
> les aliments ; Coach › « + » : une photo peut être jointe à une question. Avant la première photo, un
> écran dit qu'elle est lue par notre fournisseur d'IA, qu'elle n'est pas conservée et que sa localisation
> est retirée, et demande un accord explicite.
> Toute l'app a un nouveau design : Jour, Semaine, Saison, Santé et le coach. Les réglages, l'abonnement, l'export et la
> suppression du compte sont dans « Toi », ouvert par la photo de profil en haut de Jour.
> Jour, sous les quatre mesures : une courbe de la journée. « Body Battery » est la mesure de la montre Garmin de
> l'utilisateur, reçue avec son accord par le Garmin Connect Developer Program. Sans elle, la courbe s'appelle
> « Énergie » : une estimation calculée d'après la fréquence cardiaque et le sommeil, indiquée comme telle, sans
> valeur médicale. Semaine : une séance faite porte une coche et, si elle était prévue, sa
> conformité au plan. Jour, certains matins : le coach propose d'alléger ou de renforcer la séance ; la proposition se règle dans
> une feuille, ou par deux boutons sur la notification du matin.

## Version 1.1 — App Review gate (2026-12-03)

Scope: the 22 commits on `main` after build `202612010630` (the last upload before 2026-12-03).
They reached TestFlight before this check was run: other sessions pushed `main` while the work
was in progress. Guidelines read on 2026-12-03 (page last updated 2026-10-16).
`MARKETING_VERSION` is 1.1: create version 1.1 in App Store Connect before submitting.

| Change | Verdict | Guideline |
|---|---|---|
| Journal turns the day at once; activity place and temperature line; read/write failures kept (Apple Health marker, coach memory, availability, onboarding duplicates) | pass | 2.1 |
| Nutrition: add sheet in place, food page, scanner aiming frame, lamp, typed barcode, camera-refused page opening Réglages | pass — camera already declared with its purpose string; the lamp needs no permission | 2.5.14, 5.1.1(ii) |
| « Décrire un repas » marked Pro before the tap | pass — SharpIt Pro is bought in-app | 3.1.1 |
| Coach: a pain told to the coach declares a Santé zone; check-ins asked a question a page; memory restyled | pass — the health consent wall already precedes it | 5.1.1(ii) |
| Notifications reworded, water and caffeine switches, journal reminders silenced while hidden | pass | 4.5.4 |
| Connected assistants: list and revoke (Confidentialité, Connexions), Claude and ChatGPT offered with the connector address | pass, with the review note below — the share is disclosed in the app before the address is copied, consented on the OAuth screen, named in the privacy policy (section 8) and revocable; HealthKit-derived data goes only to the athlete's own assistant, for their own health management (5.1.3(i)) | 5.1.2(i), 5.1.3(i) |
| Strava-only compliance, zones in bpm or watts, settings tiles | pass | — |
| A threshold test proposed on Semaine (accept, another day, not now), race forecast on Saison, aimed time per sport | pass — proposals the athlete accepts, estimates named as such, no new data, permission or purchase | 1.4.1, 2.1 |
| Exercise programmes: every sign to see a doctor shown before starting, the next phase asked and never assumed | pass for TestFlight; **a physiotherapist's review is still owed before the App Store** (the review received 2026-12-26 is AI-assisted and unsigned) | 1.4.1 |
| Saison: one sentence at the top, the forecast and what the week cannot hold written at their race on the line, the question on the race page | pass — same facts moved, no new data, permission or purchase | 2.1 |
| A session done: every figure and kilometre on the page, one choice for the line, no more change of sport from its menu (still in the correction sheet) | pass — same data shown openly, nothing new collected | 2.1 |
| A session done: map at its head, the line under the open map, all lines together, its name edited in place, posters to share | pass — a poster leaves only through the system share sheet, on the athlete's touch; Apple's map keeps its name on the picture; no new data, permission or purchase | 2.1, 5.1.1, 5.2.5 |
| Welcome: an endless made-up plan that repairs itself, dragged and touched; sign-in sheet shorter, same ways in | pass — an illustration of what the plan does, Apple's button first and drawn by Apple, no data read before an account | 2.1, 2.3.1, 4.8 |
| Exercise animations: planted hands keep their heading, forearms no longer wind, elbows of the push-up and upright rows corrected | pass — same demonstrations, drawn more exactly; no new claim, data, permission or purchase | 1.4.1, 2.1 |
| First questions: three ways to aim side by side, a day of the race asked rather than shown, sources named for what they are, an empty week that says why and lets the answer be corrected | pass — same data asked, consents before any health data leaves the iPhone as before; Apple Health asked by the system sheet on the athlete's touch; no diagnosis, a doctor is advised | 1.4.1, 2.1, 5.1.1, 5.1.3 |
| A declared condition asked about after a session, and corrected in « Ta santé » | pass — health data under the health consent, kept with the account, exported and deleted with it; no diagnosis, each sign sends to a doctor or to emergency services | 1.4.1, 5.1.1, 5.1.3 |

The connector, as decided (the athlete's call, 2026-12-03): it stays as it is, like the coach's own
model — a third-party AI reading the athlete's data for their health management, with explicit
consent.
- The invitation row says what the assistant can read and that its own policy then applies,
  before the address is copied. Consent is given on the sign-in screen the assistant opens.
- Data that came from Apple Health is not filtered out (ADR-167 filters Strava-only activities and
  blood tests only); 5.1.3(i) allows it « for the purpose of improving health management […] only
  with permission ».
- Not checked: whether Clerk's consent screen says health data; the Garmin developer agreement's
  clause on third-party AI.
- App Privacy: Health & Fitness is already declared as collected. Whether data sent to an
  assistant at the athlete's request is « shared with a third party » in App Store Connect's sense
  is not settled here; check Apple's App Privacy definitions before publishing.

Found on 2026-12-05 by diffing the 1.0 build (`2e2425e`) against 1.1, not from these notes:

- **App Privacy** must add Location › Precise Location (linked, not tracking, App Functionality):
  workout routes read from Apple Health are uploaded. The manifest declares it since 1.1.
- **Calendar purpose string** said « SharpIt ne touche à aucun autre calendrier » while the app
  already sent busy times of every calendar (1.0) and now reads events to spot trips (1.1).
  Rewritten (5.1.1(i)); the privacy policy names the iPhone calendar and drops the Apple Weather
  location line left from before ADR 0041.
- **Review sign-in** is checked by `.github/workflows/review-sign-in.yml`: the demo account from
  this version's App Review Information signs in from a fresh runner. Run it before submitting.

Review notes to add for 1.1 (2.3.1 asks for specificity):

> Nouveautés 1.1 : Nutrition › « + » : le scanner vise un cadre, propose la lampe et la saisie du
> code à la main. Coach › Mémoire › « + » › « Programmer un point » : le coach écrit à l'heure
> choisie (SharpIt Pro). Réglages › Connexions › Assistants : l'athlète peut relier son propre
> assistant (Claude, ChatGPT) à ses données SharpIt par un connecteur en lecture seule
> (`https://api.sharpit.app/mcp`), après avoir consenti sur l'écran de connexion ; il le retire
> depuis la même page ou Confidentialité. Les analyses de sang n'y sont jamais lues.

## Before every review submission — Clerk Device Trust

Version 1.0 was rejected on 2026-11-15 (guideline 2.1(a)): the reviewer typed the demo password on
a fresh iPad and Clerk answered `needs_client_trust`, asking for a code sent to a mailbox App Review
cannot read. Device Trust (formerly Client Trust) challenges every password sign-in from an unknown
device, and no per-user exemption exists.

1. **Before submitting** (first version and every update): turn Device Trust off on the production
   Clerk instance (Dashboard › Protections).
2. Delete the app from a simulator, reinstall, sign in with the demo account: the password alone
   must open the app.
3. Submit. Keep it off until the review is over.
4. **Once approved**: turn Device Trust back on.

The app handles `needs_client_trust` for real athletes (`SignIn.Status.awaitsClientTrustCode` in
`Auth/SharpitAuthDrawer.swift`), but that screen asks for the e-mailed code, so it does not let a
reviewer in.

## Screenshots

The app ships on iPhone and iPad (`TARGETED_DEVICE_FAMILY = "1,2"`, iOS ADR 0076): App Store Connect
asks for both sets, in French and in English.

Set for 1.4, each from a Debug build with `-SharpitSteelDemo <name>` and `-AppleLanguages "(fr)"` or
`"(en)"`, status bar at 09:41:

| # | Page | Demo | iPad |
|---|---|---|---|
| 1 | Jour, the morning's sentence and the ring | `day` | yes |
| 2 | Semaine | `week` | yes |
| 3 | Saison, the line to race day | `season` | yes |
| 4 | Coach, an answer on the athlete's own data | `talked` | |
| 5 | A session done, its map and its figures | `ran` | yes |
| 6 | Sleep | `slept` | yes |
| 7 | Meals | `fuel` | yes |
| 8 | An exercise in 3D | `exercise` | |

iPhone 6.9" is 1320 × 2868. The review screenshot of the subscription (`offer`) is redone too.

## Only the account holder can do this — in order

1. **Agreements, Tax and Banking**: sign the Paid Apps agreement, enter bank account and tax forms.
   Products stay « Missing Metadata » and cannot be bought until this is active.
2. **Subscriptions**: create the group « SharpIt Pro » and both products with the ids, durations,
   prices and localizations above, plus a review screenshot of the paywall.
3. **App Store Server API key**: Users and Access › Integrations › In-App Purchase, generate a key
   (only needed if we later call the App Store Server API; verification of JWS needs no key).
4. **Vercel (production)**: set `APPLE_APP_APPLE_ID` to the app's numeric Apple ID (App
   Information › Apple ID). Without it, every production purchase is refused.
5. **Server Notifications V2**: check the Production and Sandbox URLs are
   `https://api.sharpit.app/api/billing/apple/notifications`, then « Request a Test Notification ».
6. **Demo account**: create a sign-in for the demo athlete and put it in the review notes.
7. **App Privacy**: answer as listed above. **Age rating**: complete the questionnaire.
8. **Version page**: primary language English plus a French localization (see Localization),
   screenshots per language, description, keywords, support URL, privacy policy URL
   (`https://sharpit.app/privacy`), subscriptions attached to version 1.0.
   Before an English build reaches testers, apply the `20261019120000_athlete_locale` migration in
   production (the server stores the athlete's language there).
9. **Sandbox check**: on TestFlight, buy with a Sandbox account, confirm Paramètres › SharpIt Pro
   shows Pro and that the subscription row exists on the server.
10. **Upload the build**: the `TestFlight` workflow (`.github/workflows/testflight.yml`) archives and
    uploads after CI passes on main, or by hand from Actions › TestFlight › Run workflow. It signs
    with an App Store Connect API key (Admin role, secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`,
    `ASC_KEY_P8`) and stamps the UTC minute as the build number. Xcode Organizer still works.
11. **Submit for Review** with the subscriptions included in the same submission.
