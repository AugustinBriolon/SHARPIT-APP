# Activité

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**The expanded map, Clinique.** It follows its mock-up (`docs/adr/0035`): a cross closes it; one glass
capsule at the top right stacks the map's style, « 3D » / « 2D » and, only once the camera has left
the route (`RouteFraming`: part of it out of view, or under 35 % of the map), the recentre; MapKit's
compass and scale sit under it. A coloured route
(`RouteIntensity`) is cut in five levels between the session's own 10th and 90th percentiles, so one
sprint does not flatten the rest, in the zones' scale (`SharpitZoneTone`, blue to red); the card then
names the signal and what the colours span (« 134 – 170 bpm », `rangeText`). The path and the samples
are both thinned evenly by the server from one recording, so a point takes the sample at the same
share of the session. It opens plain: a triathlon's legs keep their own colours. Not built: the
mock-up's tooltip under the finger (« km 6,2 · 4:11 /km · 162 bpm »). The map runs to the screen's
foot only while expanded; collapsed it keeps the height its route is framed for.

**History.** Activité reads the history a page at a time (`activityPage`, 60 sessions, the server's
`before` cursor) and the next page when the list's foot comes into view; a refresh asks the newest
page again and keeps the older ones read.

**History filters.** Activité filters what it has read in place (`ActivityFilter`): the search
field on the title and sport, and the bar's filter menu — a sport the athlete did (the most
frequent first) and a period; the list's foot keeps reading older pages, and an empty result offers
« Chercher plus loin » while more waits. Its glyph fills while a filter narrows the list; its pickers are inline, all at the menu's
first level, which draws in the app's `AccentColor` (ink, near-white in dark): a picker's own submenu
(`.pickerStyle(.menu)`) is drawn by UIKit in grey rows with tinted glyphs that no tint reaches;
a filter that empties it offers « Tout afficher ».

*Both forms wait for the server, whose figures the page shows; every change bumps
`ShellRouter.activitiesRevision` (and the calendar's), so the list and the plan read again. The
compliance sheet's « … » adds « Réanalyser » (`/api/v1/planned-sessions/[id]/analyze`): the
server answers at once and writes the reading behind, and the page looks for it a few times.

*No border, no corner, no rank
list. Running's reference distances (`runBests`) are a strip under its cells; cycling's power curve,
in the expert reading only (`docs/adr/0006`, the web's `ExpertOnly`), a line under its. The loading state is
the board redacted over `RecordsReadout.placeholder`. Every figure is the server's `displayValue`; a record
with an `activityId` pushes its session. Arrays decode through `LossyRecordArray`, so one malformed
record never blanks the page.

**Activity cache.** The list (`ActivityView`) is one scroll view for every phase, holding the
refresh control: swapping the scroll view with the phase left the control stuck pulled down. An activity's detail and streams are kept on disk as the raw JSON the server
answered (`ActivityDiskCache`, Application Support), because the in-memory cache died with each
screen's client and the heaviest read in the app reloaded on every open. `ActivityClient` reads
memory, then disk, then the network: a stream is kept for good once the server said it was
available (a recorded session's samples do not change), a detail for 12 h
(`ActivityCachePolicy`) and any age when the network fails. The app's own edits keep it true — a
generated narrative rewrites the detail, a subjective rating drops it. A planned session's breakdown, which Today's
payload does not carry, is kept there too: the drawer opens on the last one read and asks the
plan again behind it, since a plan is edited where a recorded session is not.

*The mock-up's « Critère par critère » table (duration, intensity, structure, heart
rate, each with a status) is not built: the analysis carries sentences, not a score per criterion. Records, the technical analysis and the race analysis open
their sections on titles, without cards.

*The technical analysis
reads its figures plainly and each zone as a line: its name, its range over a gauge filled to its
share in the zone's hue, its time.

**Conformité, visible (2026-11-15).** The verdict pill in a session's head is no longer the way
in: under the figures a bordered card reads « Conformité au plan · 72 / 100 · Voir le détail » and
opens the compliance sheet. « Statut d'activité » is a titled sheet with its cross: the mode held,
until when as a pill, the modes as lines (a check on the one held), « Durée ».

**Back swipe.** The page follows the finger back, so a control the swipe started on used to fire
on the page returned to.

**Back swipe, for good (2026-11-15).** A full-width row kept its press through a horizontal swipe
and fired when the finger lifted: the pop gesture's delegate let every gesture run with it.

*« Conformité au plan » follows its mock-up: titled sheet with its cross, the score
beside the verdict pill, the coach's sentences as hairline lines, « En parler au coach » and
« Réanalyser » docked; « Délier » closes the scroll. The mock-up's « Critère par critère » pills are
not built: the analysis carries sentences, not a status per criterion. On the activity page the
compliance block sits on the sheet (title, pill, score, summary, a line into the reading), no card.

**Goals on a session (2026-11-15).** « Lier à un objectif » is a titled sheet of hairline rows and
lists only races not yet run on the session's day, plus the one linked (`ActivityGoalCandidates`).
`Activity.goalId` means *raced for*: the server records a race result on it, so a training session is
never auto-linked that way. A session done from a goal's plan reads « Prépare l'objectif » from its
planned session's goal (`V1ActivityPlannedSession.goal`, web `plannedSessionSummarySelect`).

**Logging strength as it is done (2026-11-15).** In « Saisir une séance » a strength session's
exercises are entered in the guided session's own view (`GuidedStrengthLogging`: no clock, rest or
heart rate), opened from « Saisir les exercices » and handed back as lines; the form keeps the day,
the duration and the feeling. A new session left unsaved is kept on the iPhone
(`ActivityDraftLocalStore`, protected, wiped with the account) and reopens as typed; « Fermer »
keeps it, « Effacer la saisie » drops it. « Zones à réévaluer » follows its mock-up: a line per zone
with where it stood, « Faire le point » as an outline button.

*The score stays on the session's page. « Calcul en cours… » is
said only while the reading can still be on its way (`awaitsAnalysis(sessionDate:duration:)`: half an
hour after the session's end, read in wall clock as the date is; the athlete's call, 2026-11-17):
after that the row reads « Conformité au plan · Analyser » and asks for it (`reanalyze`), and the
detail is cached again. A session Strava alone recorded (`V1ActivityDetail.isStravaOnly`, the
payload's `source`) reads « Non analysée : séance Strava » at once: the coach never reads it
(SHARPIT ADR-126). The server asks again by itself for a reading that failed
(`plannedSessionsAwaitingAnalysis`, on each read of today and each scheduled sync). Seen on the
simulator: Plan's pill; the « Analyser » and Strava rows were not.

**Why a session came by Strava alone (read in production, 2026-11-17).** The athlete's Zwift rides:
Zwift sends them to Strava and to Garmin Connect, and Garmin's push never passes on a session
another app recorded (no `activities` push for them in `GarminPushInbox`; every ride since Garmin's
developer programme is `strava`). It is not the order of arrival: a Garmin push that lands after
Strava's merges into the same row (`garminEnrichmentUpdate`) and the reading is then asked. The
row « Non analysée : reçue de Strava seul » opens a notice that says so (`stravaOnlyNotice`).

**Séance libre (2026-11-23).** Activité's « + » is a menu where the guided session dock exists:
« Démarrer une séance de muscu » (« muscu », as its toast says) starts an empty strength session followed live — clock, rest,
heart rate, « Réduire » — run by `GuidedWorkoutDock` like a planned one; it opens on the exercise
picker, the athlete adding exercises as they go; saved, it is a STRENGTH activity linked to nothing (`GuidedStrengthFinishContext.linker`
nil). « Saisir une séance passée » is the hand log as before.

**Colour per sport (the athlete's call, 2026-11-29, `docs/adr/0043`).** A session's glyph takes its
sport's hue on a tile of the same hue at 14 % (`CliniqueSportTile(sport:)`) in the list, the records
board and the session's head; the route is drawn in it, and the sheet's wash is the sport's until a
verdict takes it. Text stays ink. Opening a session paints the detail and streams kept on disk on the
first frame (`ActivityClient.storedActivity` / `storedStream`), the first five sessions of the list read
ahead; a planned session's preview from Résumé is built whole from the plan kept on disk.

*Then « Ta séance », the coach's analysis, splits and curves, each a card. The
rings and bars fill on arrival (none under Reduce Motion). Not built: the heart-rate curve coloured by
zone.

**Flat, full width (the athlete's call, 2026-11-29, later that day).** The tinted tiles and bordered
cards are gone: the sport's colour stays on the glyphs only. The head puts the sport's tile on the
leading side, the title beside it with the day, hour and weather under it, then the verdict's pill. The curves follow: the same head (the moment under the finger on its
trailing side), the measures as pills tinted by their hue when drawn, the first one on a wash of its
hue, a solid rule under the finger, and each measure's average and best as a line between hairlines. The exercises lead
with their mannequin (or the strength glyph) on a 54 pt tile, no ordinal, their volume trailing, and
the section's head carries the count and total. The body map sits under the muscle ring at its own
height. The save line is said only while saving or
refused. A zone's « Ce que tu as pu faire » answers are rows with a round tick, ink when chosen.

**A pool swim, length by length (the athlete's request, 2026-11-29; the curves, 2026-11-30).** Garmin's
push gives a pool swim's heart rate and nothing else per second (speed, distance and cadence are 0
throughout). The server reads the session's FIT file (SHARPIT `garmin-fit-swim.ts`): each length — its
time, its strokes, its stroke, or a rest — stored on `swimMetrics.lengths` with the sets and swolf it
gives. The app lays the lengths over the recording (`SwimReadout.samples`): the curves gain « Allure »
(per 100 m, faster higher) and « Swolf » beside the heart rate, and open on « Allure et FC » (the
selection follows the measures as they land, `reconcile(previous:)`). A separate per-length chart was
tried first and dropped on the athlete's word: hard to read. « Séries » keeps one row a set — distance
and stroke, time, pace per 100 m, swolf, the rest after it. The watch misfires (a 1 s « length », a
50 m length cut in two): a set under 10 s is noise, a length faster than 40 s/100 m counts in the
distance only. Nothing shows without lengths (Strava, Apple Health, open water).

**A session's page always asks the server (the athlete's remark, 2026-11-30).** The page paints the
copy kept on the iPhone on its first frame, then reads the server whatever that copy's age
(`ActivityServing.freshActivity`): a 12-hour-fresh copy hid a swim's lengths written after it.
The list's read-ahead still uses the kept copy (`activity(id:token:)`).

**The question after a session (web ADR-153, 2026-11-30).** « Séance dans la boîte » carries one
question under its title — an open zone owed a reading after the session, else the session's feeling
— with four buttons (`PostSessionCheckIn.swift`): « Rien senti / Légère gêne / Gêne nette / Douleur »
(0, 2, 5, 8 on the zone's scale) or « Bien / Correct / Difficile / Très dur ». The categories are
registered in `SharpitAppDelegate`; a button answers in the background (`POST /api/v1/post-session-check-in`)
without opening the app. When the server's `adaptFocus` says the answer calls for it, a local
notification « On allège la suite ? » opens « Ajuster le planning » with the reason said
(`/plan/adapt`, `ShellRouter.pendingAdaptFocus`); a press that could not be sent posts « Ta réponse
n'est pas passée », which opens the session. The page reads the same status for a session of the
last week and after each answer given on it (zone check-in, feeling): « Après ta réponse · Alléger la
suite » under « Zones à réévaluer » opens the adapter the same way.

**The next-morning check (web ADR-181, 2026-12-04).** After the morning verdict, a zone read at 3/10
or more yesterday is asked again by a push titled « Genou droit » ce matin, with the post-session
pain buttons. Follows its mock-up, white and ink, the pill
the one colour.

*Question sheets open at their content's height
(`sharpitFittedDetents()`); one that saves on each answer says « Enregistré » in its own toast. « Comment s'est passée la séance ? » has no emoji beside the effort and no save line; the morning pain
marks last evening on the bars (« hier ») and says the night's change opposite « Douleur »
(`MorningZoneReadout.overnight`), the bordered evening line is gone.
