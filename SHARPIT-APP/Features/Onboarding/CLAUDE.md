# Onboarding

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Onboarding.** A new account answers the first-login wizard before it sees the tabs, the race first —
what brought the athlete from the landing (journey audit 2026-12-11, `docs/adr/0057`):
Sports → Où tu en es → Objectif → Toi (first name, sex, height, birth date) → Ta semaine → Ce que tu viens chercher →
Matériel → Blessures → Confidentialité (only when owed) → Sources → Première semaine
(`OnboardingStep.order`; the raw values keep the declaration order, which step memories and drafts on
iPhones store). A held button says why (`OnboardingActionBar.hint`: the identity's missing fields, the
race's sport or distance). « Ce que tu viens chercher » says the coaching is SharpIt Pro, so the paywall
on the first week is no surprise. Back on the first step with an account signs out only after a
confirmation. A write that still fails holds « Terminer » once, then lets the athlete in and says what was
not saved in the toast. Finished, the gate shows Résumé at once — no scripted bootstrap, no second splash. The server
decides who owes it (`onboardingCompletedAt` present and `null` on `/api/v1/athlete-profile`); the
phone only remembers a "done" per Clerk user, so a finished athlete never waits on a profile read.
The gate's read is retried, a refusal included (right after sign-up Clerk can hand out no token
yet); if it still fails, a finished athlete is let in offline, a new one sees « Réessayer »
(`AccountGateModel.Status.unreachable`) — let in, nothing would ever reopen the wizard.
« Où tu en es » (`OnboardingPracticeStep`, SHARPIT-WEBAPP ADR-218) asks each endurance sport
chosen (a triathlete: the three) since when, how many sessions a week these four weeks and how long
without stopping today — behaviour, not a level label; « Continuer » waits for the first and the
last of each sport, strength or mobility alone skips the page, and leaving it writes
`trainingBackground`, which the week engine reads when nothing recorded the sport (a runner who
cannot hold twenty minutes gets run-walks). « Ce que tu viens chercher » (`OnboardingMotivation`) shows the coaching as always in (locked: the
plan and its generation are never switched off) and four rows ticked by their fill — santé, habitudes
(journal), nutrition, régularité — none ticked to start with; leaving it writes all four `featurePrefs`
at once (`AthleteProfilePatch.setFeatures`), so what stays unticked is out of the app from the first
tab, back through Paramètres › Pages et widgets. Sports accepts an endurance sport or strength alone (SHARPIT ADR-086,
`PracticedSportCatalog.isPlannable`); a strength-only athlete gets a palier goal only and no
Seuils row in Paramètres. Ta semaine asks the effort first (`TrainingIntensity`: Tranquille 2 · Régulier 3 · Soutenu 4 ·
Intensif 5 sessions), two `SharpitStepButton`s nudge the count (1…7), and the week arrives spread for recovery
(`V1TrainingAvailability.spread`) until the athlete taps a day: sessions are tokens, a chosen day a
lime disc with its number, free days fade once all are placed (`docs/adr/0032`). Objectif offers a
race, a figure or « Garder la forme » (`HABIT`, SHARPIT ADR-123). Corps draws the Santé silhouette
(the figure from the declared sex); a tap opens `OnboardingZoneSheet`, one question per page
(`ZoneQuestion`: what it is — douleur, blessure en cours, ancienne blessure encore fragile
(`MONITORING`, no pain questions) —, the side, already given by the tap, since when (a `NotchTrack`,
the note's `startDate`), pain 0–10 (a `NotchTrack` with the threshold at 5 and the pain-monitoring
rule under it, notches under the finger), what the athlete can still do (a five-rung ladder)), each
answer sliding the next page in, the answers lined up as chips that lead back, then a summary with
« Ajouter ». « Un terrain à ménager ? » lists `HealthGroundCatalog` (mirror of SHARPIT
ADR-124's catalog; cycle, pregnancy, postpartum for a woman only), each asking its stage on an
ordered track (`HealthGroundSheet`, sized to its content, a stethoscope on the stages owing a medical
go-ahead), sent as one set to `/api/v1/health-grounds`. Zones and grounds wait for the health consent. `AccountGateModel` owns the
`OnboardingStore`, so a session refresh that resolves the gate again never rebuilds the wizard, and
`OnboardingStepMemory` reopens the step reached after a quit. The answers and what was already written (the goal's id, the zones sent) are kept per account in `OnboardingDraftFile.account(userId)` until the wizard is finished, so a quit before the consent loses no zone and a reopened step creates no second goal; `LocalAccountData` erases it with the account's other data. Each step is written as the athlete
leaves it: the first name on the Clerk user, the body, practiced sports, equipment,
`trainingAvailability`, a first goal through `/api/v1/goals` (its place picked from MapKit
suggestions, `OnboardingPlaceField`; a triathlete picks the distance — Sprint, M, 70.3, Ironman,
`OnboardingTriathlonFormat`, worded as the web's triathlon predictor reads it — and any race may
name its aim), the injuries as physical notes (`/api/v1/physical-notes`, which
the coach reads as sensitive zones) and the consents. Injuries are health data: while the consents
are owed they wait on the phone and are written with the privacy step, before the week is planned.
A tap carries the step it was made on, so one delivered again after the page moved is dropped
instead of skipping a step. Once the consents allow AI, the store asks `/api/v1/coach/plan` for the
next seven days — towards the goal just created — while the athlete links their sources; « Ajouter
à mon plan » sends the week back whole to `/api/v1/coach/plan/insert`, which stores it through the
web generator's own mapping (the coach's strength and endurance prescriptions included) or refuses
it before writing anything; Plan's generator uses the same route. The generated week is kept
while the answers the coach reads (identity, sports, equipment, availability, goal, injuries, AI
consent — `PlanInputs`) stay the same: `startFirstWeek` called again does not ask twice, and a
changed answer drops the week and writes it again. Then `/api/v1/onboarding/complete`
finishes the wizard. Without AI consent the step says so and finishes without a week. Sources switches
Apple Health on — a switch per Clerk account (`AppleHealthSource.bind(userId:)`), so a new account
on the same iPhone starts off — and links Strava, Garmin, Withings and the calendars through the same OAuth
hand-off as Settings › Sources, but offers nothing for MyFitnessPal, which the app never links
(`docs/adr/0013`, `docs/adr/0010`). Debug builds open the wizard on in-memory
services with the `-SharpitOnboardingDemo` launch argument (`OnboardingDemoHost`).

The page is one page: the header's tick dial (`SharpitTickGauge`, animatable, so it sweeps from step
to step) and the step's title stay put, and only the content under them slides in from the side the
athlete is heading. The dial's thumb shows from the first step, at its start, with the position
(« 1 / 10 ») inside the arc. A choice is seen by its fill — no haptic, no symbol
animates (a wiggle on every tile read as unfinished); triathlon is the app's own symbol
(`triathlon.circles` in the asset catalog), SF Symbols drawing none. Toi uses the design system's
inputs: `SharpitFormField` (the label above a soft well, a ring while focused — no card),
`SharpitSegmentedChoice` for the sex, `SharpitRulerPicker` for the height (a tape measure settling
on each centimetre, firmer on the tens — `SharpitHaptics`, Core Haptics, prepared as the finger
lands — nil until moved) and `SharpitDateField` (the age beside it, the wheel in a
short sheet: opened in place it grew the page into a scroll).

**Clinique.** The wizard takes the sheet (`docs/adr/0035`): the header is back, the way done as
dashes — one per step, the current one in the coach's hue — and « 3 / 10 », or « Passer » where the
step can be skipped (the tick dial is gone); the title is the page's, the action a full-width ink
button. A sport is a bordered tile with its glyph in a data hue; chosen, it takes an ink border and a
check, never a fill (`SportChoiceTile`, shared with Paramètres › Matériel).

**Fields, Clinique.** The wizard's progress is ink (done and current dashes alike). Every input sits
in the shared well (`sharpitFieldWell`): the sheet's white inside a hairline that turns ink while it
is answered, under a quiet slate label (`SharpitFieldLabel`) — no grey fill, no uppercase. A motive
(`MotivationRow`) is a white tile lined in ink once chosen, as the sports' tiles are. Confidentialité
and Sources are lines split by hairlines, as the consent wall and Connexions draw theirs: « Tout
accepter » and « Connecter » are outline capsules, a linked source a status pill. Every step is
checked on screen: `-SharpitOnboardingDemo YES -SharpitOnboardingStep 4` opens the demo on a step
(`OnboardingStore.showForDemo`, Debug only).

**One question a screen (`docs/adr/0058`, the athlete's call, 2026-12-13).** This replaces the order and
the pages described above where they differ. The path is Sports → Objectif → its detail → Toi → Ta taille
→ Ta semaine → Ce que tu viens chercher → Matériel → Corps → Compte (before sign-up only) →
Confidentialité (only when owed) → Sources → Première semaine (`OnboardingStep.order`; the three new
cases — `goalDetail`, `measures`, `account` — are declared last, so stored raw values stay valid), and
`OnboardingStore.path` is computed: « Garder la forme » has no detail page and sends its goal from the
choice. Sports shows every sport at once, three across, a glyph and a name (`SportChoiceGroups(isCompact:)`).
Objectif is the three choices alone; the race's sport, distance and date, or the figure, are the next
page, and « Passer » on either leaves both. Toi asks the first name, the sex and the birth date; the
height has its own page on the ruler, and the identity is written once, as that page is left. No weight
is asked: the profile holds none to write, and a scale's reading comes through Apple Santé or Withings.
Compte reads the answers back (`OnboardingStore.recap`) under « Garde tes réponses », and its button
opens the sign-up drawer — the account is asked on a page that says why, never by a drawer rising over
Corps. Confidentialité is switches: health (required), AI, Apple Intelligence where offered; the two
documents are accepted by « Accepter et continuer », named and readable above it. Sources is switches
throughout: an OAuth source's switch opens its sign-in, and unlinks when turned off. The first week's
button reads « Garder cette semaine », and a free athlete's way out « Continuer gratuitement ». The
welcome shows what SharpIt does as the paywall's rising loop (`ProPerkConveyor`).

**The account last, a tap as an answer (`docs/adr/0059`, the athlete's call, 2026-12-13).** This
replaces what is above where they differ. The path ends … Corps → Confidentialité → Compte → Sources →
Première semaine: the consents are chosen before sign-up and kept in the draft
(`OnboardingDraft.consents`), the account's first writes are the consents then the health data they
allow, and the replay opens on Sources with the week already being written
(`OnboardingStore.accountSteps == [.sources, .firstWeek]`); a draft left before the consents opens the
signed-in wizard on Confidentialité. Objectif (« Ce que tu vises ») has no button and nothing chosen:
a tap shows the choice, then moves on (`OnboardingStep.advancesOnChoice`, `OnboardingStore.chosenGoal`,
cleared when the page is come back to). Its detail types nothing: a race is a discipline, a distance
and a day (chips, `OnboardingPickChip`, and the date field); a figure is one of
`OnboardingMetricPreset`'s seven, read from the sports practiced, and its value on the ruler — a name,
a place, an aim are set later in Objectifs. Ta semaine is a count (1…7) nudged around a flame
(`OnboardingWeekFlame`, still under Reduce Motion and Low Power Mode) and the days preferred, each a
lime key; the two are independent, the intensity stored follows the count
(`TrainingIntensity.matching(sessions:)`), the page proposes three sessions spread for recovery and a
skip drops an untouched proposal. Rows on Objectif, « Ce que tu suis aussi » and Confidentialité carry
their glyph on a tile in their pillar's hue, filled once chosen (`MotivationRow(hue:)`,
`OnboardingConsentCard`); Confidentialité's button is « Tout accepter et continuer », with « Continuer
sans le coach IA » under it once health is on. Corps shows the silhouette first, the declared zones as
chips under it (a tap reopens the zone's sheet, which removes it), then the health grounds. The sex is
chosen under a glass thumb that follows the finger (`SharpitSegmentedChoice(hasGlassThumb:)`), a date
field carries a calendar, a tap on the ruler's figure opens the number pad, and endurance's four sports
sit two by two. No weight is asked: the server has no route for a typed one. The demo opens a page past
the sports as for a runner who rides and lifts; `-SharpitOnboardingGoal metric` opens the detail on the
figure.

**One segmented control, a typed weight, no account page (`docs/adr/0060`, the athlete's call, 2026-12-13).**
This replaces what is above where they differ. « Tes mesures » holds the height's ruler and the weight's
wheel (`SharpitWheelPicker`, optional); a tap on either figure types it in place, no alert, no helper
line. The weight is health data: `OnboardingStore.writeWeight` sends it to `/api/v1/body-weight`
(`BodyWeightClient`) after the consents, with the injuries and the grounds. There is no « Garde tes
réponses » page: `.account` is never in `OnboardingStore.path`, Confidentialité's button opens the
sign-up drawer, and a draft left on `.account` reopens on the page before. The sex and Face / Dos are
the same `SharpitSegmentedChoice` (glass thumb, no flag). Ta semaine: one flame (the symbol as a mask,
its cut-out filled) that leaps on a count change, the page's parts arriving in turn, seven day keys in
one tray painted by a drag, no explanatory card. Corps: the grounds are chips like the zones; the zone
sheet shows dashes and a way back, a tap shows its choice before the next question, « Depuis quand ? »
is three rows. A shake during the wizard, and only there, asks « Réinitialiser le parcours ? »
(`SharpitShake`, `OnboardingStore.resetJourney()`): both drafts and the step memory are erased and the
first page opens; what an account already sent stays noted as sent.

**The account after the week (`docs/adr/0061`, the athlete's call, 2026-12-13).** This replaces what is
above where they differ. The path ends … Corps → Confidentialité → Première semaine → Compte → Sources,
« Terminer » on Sources (`OnboardingStore.accountSteps == [.sources]`). Before sign-up, « Tout accepter
et continuer » opens a guest athlete (`OnboardingGuestClient`, `POST /api/v1/onboarding/guest`,
SHARPIT-WEBAPP ADR-190), writes the answers to it — consents first, no first name — and the coach writes
the week there. « Garder cette semaine » and « Continuer sans ces séances » both ask for the account; the
week and the choice wait in the draft (`keptWeek`, `weekDecided`, `guestToken`). On sign-in the gate
claims the guest before any read (`AccountGateModel.claimGuest`): claimed, the wizard creates nothing
twice, saves the first name, adds the kept week and opens on Sources; refused (an account that already
has a profile), the draft forgets the guest and the answers are replayed onto the account. Without the AI
consent, or when no guest can be opened or written to, the account is asked on Confidentialité as before
and the signed-in wizard opens on the week. The Pro prompt shows only once signed in.
`-SharpitOnboardingDemo YES -SharpitOnboardingGuest YES` walks the pre-account pages.

**The week, the weight and a zone, redrawn (`docs/adr/0062`, the athlete's call, 2026-12-13).** This
replaces what is above where they differ. Ta semaine: one flame, no halo and no side flames, lit from
its foot, the steppers on each side of the figure; the days are seven discs with an initial, no tray,
the chosen ones written out beside the label. The weight's wheel has no card: five rows, the middle
one large, the others shrinking and fading as they turn. A zone is one page (`OnboardingZoneSheet`):
kind, side, then for a pain or an injury the staircase (`CliniqueScale`, compact), « Depuis quand » and
« Ce que tu peux encore faire » as chips; « Ajouter » needs the kind and the side only. `ZoneQuestion`
is gone.

**The first week, as the canvas draws it (`docs/adr/0063`, the athlete's call, 2026-12-13).** This
replaces what is above where they differ. The wait is four lines ticked in turn
(`OnboardingWeekReading`), the button held beneath; a session is its sport's tile, its name, the day
and the length, « Séance clé » for the key one (`OnboardingWeekRow`); no account hint, and a free
athlete's way out reads « Continuer gratuitement ». The written week is saved in the draft
(`generatedWeek`) as it arrives: a relaunch shows it without asking the coach again, and signed out it
opens the wizard on it rather than the welcome.

**The first week, second pass (the athlete's call, 2026-12-13).** This replaces what is above where
they differ. The wait's done lines take the ink button's pair (`primary` / `primaryForeground`: a fixed
black and lime vanished in dark mode), the line being read turns a spinner, and the lines are ticked
from `OnboardingStore.firstWeekStartedAt`, so the page left and come back to resumes where the wait
stands. The week opens on the coach's sentence, two lines at most — no flag line; « Séance clé » is
`SharpitInlineTag`. The button reads « Garder ma semaine », the way out « Plus tard » in every state.
`-SharpitOnboardingStep 9` now asks the demo's coach for the week.

**A zone in one tap (`docs/adr/0064`, the athlete's call, 2026-12-13).** This replaces what is above
where they differ. A tap on the silhouette opens a short sheet: the place, its side (answered by the
finger) and three tiles — Douleur, Blessure en cours, Ancienne blessure (`ZoneChoiceTile(isCompact:)`,
`Kind.shortLabel`). A tile adds the zone and closes the sheet; no « Ajouter ». The zone's chip opens the
same sheet with the staircase, « Depuis quand », « Ce que tu peux encore faire », « Enregistrer » and
« Retirer ». A zone left at one tap is written with the pain threshold as its severity.

**A zone confirmed, a refused claim keeps its week (`docs/adr/0065`, the athlete's call, 2026-12-13).**
This replaces what is above where they differ. The zone sheet has no side selector: the side is the one
touched, and a declared zone touched on its other side opens as « both »
(`OnboardingInjuryDraft.sideAfterTouch`). It holds the three tiles, then for a pain or an injury the
staircase and « Depuis quand », and a docked « Ajouter » (« Enregistrer » once declared); a tile no longer
adds and closes, and « Ce que tu peux encore faire » is gone. A refused claim forgets the guest and what
was sent to it (`OnboardingDraft.forgetGuest`) but keeps `keptWeek`, `generatedWeek` and `weekDecided`:
the account gets the week the athlete saw, never a second one.

**The sources before the week (`docs/adr/0066`, the athlete's call, 2026-12-13).** This replaces what is
above where they differ. The path ends … Corps → Confidentialité → Sources → Première semaine, the account
asked on the week (`OnboardingStore.guestSteps == [.sources, .firstWeek]`). The guest athlete is opened on
leaving Confidentialité and the wizard moves to Sources. There, before sign-up, Apple Santé's switch sends
six weeks to the guest (`AppleHealthSource.firstRunHistoryDays`, bound to `guestUserId`); the other
sources' switches open the sign-up, and the account comes back to Sources. « Écrire ma semaine » asks the
coach once the send is over, 30 s at most (`settleSources`). A claimed guest hands its switch to the account,
which sends the year (`handGuestSwitch`). With an account, « Garder ma semaine » and « Plus tard » end the
wizard. `-SharpitOnboardingDemo YES -SharpitOnboardingGuest YES -SharpitOnboardingStep 8` shows the page.
Without the AI consent (« Continuer sans le coach IA ») the guest is opened all the same: Sources follows,
then the week's page saying no week is written, and the account is asked there (the athlete's remark, 2026-12-14).

**A guest links its sources (`docs/adr/0067`, the athlete's call, 2026-12-14).** This replaces what is
above where they differ. Before sign-up, the switches of Strava, Garmin, Withings and Google Agenda open
the provider's sign-in for the guest, as Apple Santé's sends its history; only the Apple calendar asks
for the account. A source linked is pulled at once (`OnboardingStore.pullLinkedSources`,
`OnboardingServices.sync`) and « Écrire ma semaine » waits for that pull, 45 s at most
(`waitForSourcePull`). The links follow the profile to the account.

**Titles alone, a held button says why on touch (`docs/adr/0068`, the athlete's call, 2026-12-14).**
This replaces what is above where they differ. A page is its title and its answers: `OnboardingStep.intro`
is empty but for Confidentialité (« Tu les changes quand tu veux, dans Paramètres. ») and Sources (the
coach reads six weeks). No line above the button: a held « Continuer » touched anyway shows the
wizard's own toast, a few words without a full stop (« Il manque ta taille », « Choisis la distance
de ta course »), and VoiceOver reads the same words as the button's hint.

**A guest that cannot be reached is said, not turned into a sign-up (the athlete's remark, 2026-12-14).**
On leaving Confidentialité, only the server's refusal of a guest (429, its limit per address — thirty a
day since SHARPIT-WEBAPP ADR-190's amendment) asks for the account. A dropped request, a server error or
a write the guest refuses shows the error line and keeps the page; the button tries again — the account
would be refused the same write. A trail or a ride is sent as a named race (title, format's name, day):
the server takes them as structured races only with their climb (SHARPIT-WEBAPP ADR-082), which the
wizard does not ask; distance and climb are set in Objectifs.

**A source already linked elsewhere (the athlete's remark, 2026-12-14).** One Strava or Garmin account
feeds one athlete. Linked by an unclaimed guest (an earlier first run on any iPhone), it moves to the
profile linking it now; linked by a real account it stays there, and the toast says « Strava est déjà
relié à un autre compte SharpIt » (`ProviderOAuthConnectOutcome.linkedElsewhere`, the server's
`linked_elsewhere`) instead of « Connexion impossible ».

**Failures are toasts, a reset leaves the wizard (the athlete's call, 2026-12-14).** This replaces what
is above where they differ. No error line is drawn in a page: a failed write, a guest that cannot be
reached, a source that will not link or a calendar refused is said in the wizard's toast, in the error
tone, and the page keeps its layout. « Réinitialiser le parcours ? » erases the drafts and the step
memory, then leaves the wizard (`OnboardingStore.onExit`): the welcome before the account, a sign-out
with one. A source's whole line turns its switch, as every switch line in the app does.

**A Free athlete keeps the first week (SHARPIT-WEBAPP ADR-193, the athlete's call, 2026-12-14).** This
replaces what is above where they differ. « Garder ma semaine » adds the week for every athlete; the
Pro offer opens only when the server refuses it (`OnboardingStore.firstWeekNeedsPro`: the free week of
the month already spent), never before the tap.

**Where you are, by sliding; the features and the kit no longer asked (`docs/adr/0083`, the athlete's call,
2026-12-20).** This replaces what is above where they differ. The path is Sports → Où tu en es → Objectif → its
detail → Toi → Tes mesures → Ta semaine → Corps → Confidentialité (owed) → Sources → Première semaine.
« Où tu en es » is three compact `CliniqueScale` staircases per endurance sport (since when, sessions a week this
month, how long without stopping), slid across, a notch per step; two sports fit one screen. « Ce que tu viens
chercher » and « Matériel » are gone (`OnboardingMotivationStep`, `OnboardingEquipmentStep`, the store's motivations
and kit): every feature starts on, strength on the body's weight, both set in Paramètres; the `.motivation` and
`.equipment` cases stay for stored raw values and move on if a draft reopens on them.

**Where you are, one sentence a sport (`docs/adr/0084`, the athlete's mock-up A, 2026-12-20).** This replaces what is
above where they differ. « Où tu en es » is one sentence per endurance sport, each part a word to touch
(`OnboardingPracticeSentence`), and one staircase docked over « Continuer » (`OnboardingPracticeDock`, in the wizard's
bottom inset) sets the touched word; the page opens on the first word unanswered and moves on when the finger lifts
(`OnboardingStore.practiceFocus`). The intro line says a word is to be touched.
