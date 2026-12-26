# Plan

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Plan generation and weekly review.** « Remplir ma semaine » is generated on the server in the
background (`/api/v1/coach/plan/jobs`, `PlanJobServing`): the app starts the job, follows its
drafts while in front, and picks it back up on its return (`PlanGenerationStore.resume`); the
server pushes « Ta semaine est prête » (`/plan/generator`, which opens Plan's generator through
`ShellRouter.isShowingPlanGenerator`), app open or not. The plan horizon (SHARPIT ADR-095) uses the
same job: when a running training plan is three days from its last planned session, the server
writes the next week itself, Résumé shows « Ta semaine est prête » (`PlanHorizonCard`, from
`/api/v1/today`'s `planHorizon`) and the generator picks it up as the latest job; untouched, the
server adds it the day before it starts. The weekly review ends with « Préparer ma semaine », which
closes the review and then opens the generator (one sheet at a time). The store is owned by `PlanView`. The
sessions appear one by one on their day (the onboarding's first week has its own view and still
streams `/api/v1/coach/plan`). The server's Gate takes out what it rejects before the week
is shown, so « Ajouter » (`/api/v1/coach/plan/insert`) is never refused for safety.
The generator is one view on Plan's rail (`docs/adr/0071`): `GeneratedWeekTimeline` draws every day
asked for, and the sessions land on theirs. While the coach writes, `GeneratingWeekView` shows the
server's own `stage` and the `facts` it read (SHARPIT ADR-198), never a timed script; done,
`ProposedWeekView` opens on the week's shape and the figures of the sessions kept.
A proposed session
opens on `ProposedSessionPage`, pushed inside the generator's sheet (HIG: one sheet at a time) and
the system's own transitions: a zoom from the row, tried, read as
the sheet vanishing. It shares `PlannedSessionSummary` with `PlannedSessionDrawer`, fed by
`PlannedSessionPreview(generated:)`: the steps (`breakdown`, resolved server-side like a planned
session's) and the coach's one-line rationale — no prose instruction, the coach writes none.
An endurance breakdown also carries `routines` (SHARPIT ADR-114, ADR-115): `PlannedSessionSummary` shows « Mobilité avant » above the steps and « Étirements ciblés » below, as `SessionRoutinePanel` lines folded by default (a tap opens the moves), tagged « Sur mesure » when the coach wrote them or « Facultatif » for the stretches, and « Au total » (`SessionSequenceBar`) adds them to the session's duration; a routine with no move (the stretches after a recovery session) shows no panel. The server resolves and doses them (library by intensity + declared zones, or the coach's); the strides before hard work are steps of the prescription, so they reach the watch. From the session's day on, where the plan can be written, the open panel asks « Fait / Raccourci / Sauté » (`PlanEditor.markRoutine`, PATCH `warmupStatus` / `cooldownStatus`), which the coach reads beside the session's first block. The summary's order (`docs/adr/0027`): header and figures on the canvas, the coach's reason, the screen's actions, the total, then the steps — the one open panel. `SharpitScreenDemo session` shows the drawer on `PlannedSessionPreview.demo`.
The row opens the session; its check is a button of its own.
A brick (legs sharing `brickGroupId`) is one entry in Plan (`PlanEntry.brick`, `PlanBrickCard`) and one
line in Résumé (`brickLegs`), and opens `BrickSessionDrawer`: the chain, the legs with their steps and the
transition between them; a leg pushes the single session's drawer (`isEmbedded`) for the watch and linking.
Done, it stays one entry (`PlanEntry.doneBrick`, `PlanDoneBrickCard`) when two legs or more were recorded
against it, and opens `DoneBrickDrawer`. One leg left is a plain session, as the web demotes it. A breakdown's repeated steps are gathered by their
server `group` (`PlannedStepSet`) under one « N fois » well — the block and its recovery, N times.
« Ajuster le planning » (`PlanAdapterSheet`, its `PlanAdjustmentStore` owned by `PlanView`) is laid
out as the generator — `CoachWorkingHeader`, `SharpitActionDock`, `SharpitPrimaryButton`, rows with
`SharpitSportBadge` and `SharpitKeepToggle` — and never shows the model's reasoning. The server
takes out the changes its Gate rejects; the ones kept go back whole (`V1AdaptChange.applyBody`) to
`/api/v1/coach/adapt/apply`, which stores them through the web adapter's own mapping, the coach's
steps included. A session (or a brick) missed in the last seven days carries « Rattraper ma
semaine » under its card in Plan (`PlanCatchUp`, read by the rows through the `planCatchUp`
environment action): it opens the adapter with the miss already said and starts it — one tap to
the coach's proposal for the rest of the week. Two or three sessions a week are key (SHARPIT
F2, `isKey`: a race, the hard sessions, the long outing, a brick — chosen by the web's rule, marked
on the proposal in `ProposedWeekView` and stored on « Ajouter »): « Clé » (`SharpitInlineTag`,
shared with « Brick ») in Plan, Résumé, the proposal, and the session drawer's header — the coach
marks it, and the athlete may set it on the session's edit page (`docs/adr/0051`). The rest is optional: « Dommage pour hier » speaks
of a missed key session only, and a week with none marked counts every session as key.
« Bilan de la semaine » (Plan's « … »): `WeeklyReviewView` reads the latest review
from `/api/v1/coach/weekly-review` and, for a Pro athlete, writes the current week's on demand. The
coach's text is SharpIt Pro; a Free athlete (or one without the AI consent and no review) gets the
week's figures with no text (`V1WeeklyReview.computedReason`, SHARPIT-WEBAPP ADR-196): « Tes chiffres,
sans lecture du coach », no « … », and for Free a `SharpitProTeaser` under the figures. A 403 from an
older server still shows the teaser alone. `-SharpitWeeklyReviewDemo -SharpitWeeklyReviewFree` shows it. It is laid out like Health's summary: « Faits marquants »
(what went well, what to watch — split from the markdown's fixed headings by
`WeeklyReviewSections`), the week's figures as metric cards with quiet day bars and the average
dashed, next week, and the full text on its own page. `-SharpitWeeklyReviewDemo` shows it on a
fixed week in Debug builds.

**Trips in the week.** The coach's trips (Mémoire du coach, `/api/v1/coach-memory`, type `TRAVEL`) that fall in the week
shown are a stretch of the week's rail (the athlete's call, 2026-11-21, replacing the grey band of
2026-11-16, itself replacing the chip beside the status): the trip opens on a stop of its own above
its first day shown (`PlanTripStop`: its glyph on the rail, the place and the days over its name as a
day stands over its session, what training becomes as a pill, the sports when it narrows them), and
the rail runs in ink, 3 pt, down the days away (`PlanRail`), back to a hairline at home. A trip under
way before the week comes in from the top, one going on after it leaves by the last day
(`PlanTravel.overflow`). Nothing is filled: the sheet stays white, every row keeps its hairline.
`PlanTravel` compares calendar days — a trip's days are UTC
midnights on the server, the week's are local — and the label opens `PlanTripsView` as a sheet. Plan's « … » →
« Déplacements » opens the same list (trips and constraints, under way then ahead); injuries, preferences and notes
stay in the coach's memory. `CoachMemoryEntryForm` is pushed inside either list. `TripTraining` holds the choice:
the server derives the constraint from the sports as soon as any are sent (`resolveTrainingFields`), so « Allégé »
carries no sports, and the sentence under the choice says what will really happen. The server sends a trip's
days as `yyyy-MM-dd`; `CoachMemoryEntry` reads them as UTC midnights and refuses a day it cannot read (it once
fell back to today, showing every trip as starting today). Saving opens nothing: a trip the sessions ahead no
longer fit shows on Résumé (`TravelConflictCard`, `docs/adr/0029`), whose tap sets
`ShellRouter.pendingTravelConflict`; Plan then opens « Ajuster le planning » with the trip said
(`PlanTripAdaptation.focus(for:)`) through `startAdapter(focus:catchUp:)`, as « Rattraper ma semaine » does.

**Editing the plan by hand.** Plan's « + » opens « Nouvelle séance » (`PlannedSessionCreateSheet`);
a session's drawer carries « … » (`SessionActionsMenu`: Envoyer sur ma montre when it is not docked, Lier à une séance
réalisée, then Modifier, Déplacer to one of the next seven days, Supprimer after a confirmation —
each group only where the screen offers it, and no « … » when none is). « Modifier » is pushed inside the drawer, one sheet at a
time. `PlanEditor`, owned by `PlanView`, writes them: an edit, a move and a deletion show on the tap
(`PlanStore.show` / `showRemoved`) and go out behind through `SharpitRetry`, kept in
`SharpitOutbox` when the network stops them (`docs/adr/0070`); a creation waits for
the server's id. Every write bumps `calendarRevision`, and that reload is what puts a refused change
back. `PlannedSessionDraft` sends only what changed (`PlannedSessionFields`: an absent key leaves a
field, `null` clears it); the day goes as its local noon, as the web's form sends it. The server
checks the déroulé (or a strength session's exercises) on a creation or a change of sport only, so a
coach's session with structured steps and no prose stays editable; a change of sport clears those
steps. A strength exercise keeps the keys the form does not show (rest, the watch's exercise), and a
rename drops the two that name the old one. A brick is the coach's chain and is not edited by hand.
Since `docs/adr/0051` the edit page is the session's page written in place (`SharpitSessionEditor`:
the sport's tile as a menu, the title typed in place, day / hour / « ⭐ Clé » as chips, the duration
with its wheels and − +, the six intensities as a 3 × 2 grid with their zone's dot), and the coach's
steps are edited (`EnduranceStepsDraft`, `EnduranceStepsEditor`): a repeat's count, a step's kind
and length in its sheet, a step added or removed, the prescription written back whole with what
the page does not edit kept; a creation with steps and no prose sends the steps in words as its
déroulé. `SharpitScreenDemo session-edit` / `session-edit-stress` show it.
A done session's « Conformité au plan » sheet can delink the activity (`link` with
`activityId: null`): the session is to do again and its analysis is gone.

**Sending to the watch.** A run, ride or pool session not done carries « Envoyer sur ma montre » docked at the bottom of its
drawer (`docs/adr/0025`, `0027`; « Lancer la séance » takes the dock for a strength session the phone follows) when Garmin is linked — `PlanView` reads
`/api/v1/sync-status` with its extras. It posts `/api/v1/garmin/workouts/from-planned-session`
(`GarminWorkoutClient`); the server resolves the targets and schedules the workout on the session's
day. The entry reads the receipt the plan carries (`garminWorkoutId`, `garminWorkoutScheduledDate`,
kept through a local edit by `applying`): « Renvoyer sur ma montre » once sent (`WatchPushState`),
asked before replacing unless the day moved. Pro-only: a Free athlete's tap opens the paywall. A Garmin refusal is a 403 or
429 in the server's words, shown in the toast, never a sign-out.

**A superset in the guided session (2026-12-25).** Exercises sharing the prescription's `group` letter
(SHARPIT ADR-233) and standing side by side are a pair (`GuidedStrengthSession.partners`): one card with
their sets round by round (`setsInTurn`), each row opening on its exercise's picture; in the strip the two
pictures overlap under a link badge, the one whose turn it is in front. A tick turns the figure, the name
and the strip to the partner, never the card: the only turn the page makes by itself. Both figures stay
mounted. The strip rests on its own stops (`StripStopBehavior`), a pair's being closer than the others.
A lone exercise's page is unchanged. Demo: `-SharpitScreenDemo strength-pair`.

**Guided strength session.** « Lancer la séance » closes the drawer and hands the session to
`GuidedWorkoutDock` (`RootView`'s, in the environment; `docs/adr/0030`): the same
`GuidedStrengthWorkoutView` is mounted over the tabs (`GuidedWorkoutDockHost`) as a sheet — rounded top,
a grabber, the app dimmed behind — and « Réduire la séance » is its header dragged down (past 140 pt or
flung, `GuidedWorkoutSheetDrag`; VoiceOver keeps the action and the escape gesture). It is a view that
slides, not a system `.sheet`, which would destroy the running session when closed. The « … » carries
« Terminer la séance », « Mettre en pause » / « Reprendre » (the clock and the rest stop, an « En pause »
line with « Reprendre » under the title, the Live Activity says it, the saved length leaves the pause
out: `GuidedStrengthSession.pausedSeconds`), « Réordonner les exercices » (`ExerciseReorderSheet`, a
list held in edit mode; `moveExercises` moves each exercise's sets together) and « Abandonner ». Ending the session ends every guided-session Live Activity, and a launch with no
session running ends any left by an earlier one (`endOrphans`): one stayed on the lock screen. No
« Terminer » button or « Séries faites » bar at the page's foot (the athlete's call, 2026-11-28). Reduced, it only slides away — sets, rest, clock and heart rate keep running — while the tab
bar's bottom accessory (« Push day · 12:34 », a glass capsule before iOS 26.1) brings it back. One
session at a time: a second launch reopens the running one. The summary offers « Reprendre la séance ».
A hold set has a ▶ that pushes `GuidedHoldPage` (`GuidedHoldClock`): « Mets-toi en place » (5 s), then
the hold, or for a `perSide` set « Côté gauche », « Change de côté » (5 s), « Côté droit » (one set covers
both sides), the whole sequence shown from the start and the next step always named; no sound (the app plays
none), VoiceOver told, screen kept awake; ticked at the end. Set lines say
« /côté » after the unit and never show a 0 kg load; the server shapes the sets (SHARPIT ADR-121: no load on
mobility, a one-rep stretch becomes a 30 s hold, `perSide` from the coach or the taxonomy).
`SharpitScreenDemo strength` shows it in a two-tab shell, dock included.

**Clinique.** Plan's week follows its mock-up (`docs/adr/0035`). Each week is a sheet: « Plan » as
the page's title with « Adapter » (the adapter, opened empty) in glass beside it, how the week
stands as a status pill (`PlanWeekReadout`: « Dans les clous », « 2 à rattraper », « Semaine
bouclée », « Semaine libre ») whose wash the sheet takes, then three rings — Séances, Volume,
Charge — each what was done over what the week holds (`PlanWeekTotals`, counted from the entries the
list shows; a done session counts for what was recorded). « Semaine du … » opens the calendar; a
swipe turns the week. The days run down a rail (`PlanTimeline`): each session is its sport's tile
on the rail (`PlanSportNode`, the athlete's call, 2026-11-29 — the sport seen before it is read) —
the hue filled with a white glyph once done, light ahead, ringed in ink today, grey when missed — and
a rest day a small hollow dot. The day sits above the session's own name, without the sport the tile
already shows (`PlanTimelineReadout.name`), and at the end a status pill once behind, the length
while ahead. No tag is added for the sport. The week strip and the
focus card are gone. `SharpitScreenDemo plan` shows the week on fixed prescriptions around today.

**Chrome, phase, countdown.** The bar is its buttons only — « … » (add a session first) and
« Adapter » — with no fill and no fade; « Plan » heads the week's page level with them and scrolls
away with it (the athlete's call, 2026-11-14). Under it, beside the status pill, the week's place in the plan (« Spécifique · sem. 3
sur 6 », `PlanPhaseReadout.line`, from the active plan's weeks) and, right of the week's name, the
days to the race (`PlanPhaseReadout.countdown`). A line reads « Lun. 10 » over « Technique 2 400 m »
beside the swim tile. The screen has one wash, under the bar too, following the week shown.

**Séance prévue, Clinique.** The drawer follows its mock-up (`docs/adr/0035`): « Clé » as a pill,
the sport's tile beside « Sport · Titre » (`PlannedSessionReadout.title`) and the day, the sheet
washed in the sport's hue, the figures two to a row with their glyphs in that hue (`ActivityHeroCard`,
as a done activity opens — 2026-11-29),
then « Météo prévue » when the server's forecast asks something of a session still to do
(`SessionConditionsSection`: heat, an earlier slot, drink more, indoor option, recovery, rain, cold —
`docs/adr/0041`; `SharpitScreenDemo session-weather`), then « Déroulé » as a table (`PlannedStepTable`: how long, what with its note, the target; a repeated
set named once — « 5 fois » — over its lines, held by a rule), the coach's reason and the instruction
after the steps. The actions sit in one glass bar: the one that readies the session in ink (watch or
« Lancer la séance »), « Déplacer » (the next seven days) where the plan can be written, and the coach's
bubble; « … » keeps edit, link and delete. The mock-up's intensity blocks are not drawn: a step carries
no zone. « Ajuster ton plan » (`PlanAdapterSheet`) is a titled sheet with its cross: each change a
bordered card — day, what it does as a pill, the session and why, « Appliquer ce changement » — and
« Appliquer les N changements » (`PlanAdapterReadout.apply`).

**Bilan, générateur, renfo, semaine vide — Clinique.** `WeeklyReviewView` follows its mock-up
(`docs/adr/0035`): how full the week was as a pill (`WeeklyReviewReadout.standing`), « Bilan du 3 au
9 novembre », sessions / volume / load between hairlines (`strip`), the time by sport as a table (the
payload has no planned time or reading per sport, so the columns are sessions and time), « À retenir »
as lines behind a bar in their tone, the figures as rows, « La semaine qui vient » in a bordered card,
« Préparer ma semaine » docked. The generator's proposal (`PlanGeneratorSheet`) opens on « Ta semaine
est prête », « Semaine du … » and its total (`GeneratedWeekReadout`), each session a line — day,
« Sport · Titre », length and load, « Clé », its check — and docks « Ajouter N séances » with
« Refaire » in glass; the mock-up's « jours disponibles » chips are not built (the request does not
take them). The guided strength session keeps its flow and takes the sheet: exercises and sets as
lines, « Exercice 1 sur 4 », a check per set. The set in hand (`GuidedStrengthSession.nextSet`: the
exercise's first neither done nor skipped, a hold aside) is the mock-up's ink-lined card — its
number, repetitions and load each stepped in place (`stepReps`, `stepWeight` by 2,5 kg, unset rather
than « 0 kg ») — with « Série terminée » docked at the foot; the other sets stay lines typed in
place. The rest has no page of its own (the athlete's call, 2026-12-04): a bar under the list shows the
time left, the next set, −15 s / +15 s / « Passer », so the next set is typed while it runs; the lock screen
and the Island keep the full clock. « Ça fait mal » is not built. A week read, not over and holding nothing shows
« Ta semaine est vide » with « Remplir ma semaine » and « Ajouter une séance à la main » instead of
empty rings. `SharpitScreenDemo generator` shows the proposal's lines.

**Plan macro, déplacements, Clinique.** The macro plan (`MacroPlanSheet`) follows its mock-up: how
long and when, the phases as a rail — each as wide as its weeks, in its hue (`MacroPlanReadout.hue`),
the current one ringed in ink — then « Les semaines » as one table (Monday, what the week works, its
load, this week in bold) and « Archiver ce plan macro » as an outline button. No card per phase, no
ink hero. Déplacements is a large-titled list with « Ajouter » in the bar. The mock-up's « Générer à
nouveau » dock and « Ce que ça change cette semaine » card are not built: the plan is archived then
generated again, and the trips carry no reading of their effect.

**Forme, Clinique.** The expert reading's « Forme » (`TrainingLoadCard`) is a section of Plan, not a
card: net form read big with « Dans ta zone » / « Hors zone » as a pill, chronic form and acute
fatigue as two figures, the six-week curves in blue and orange with net form dashed, « Charge par
semaine » as bars, the current week in ink. `SharpitScreenDemo forme` shows it. The mock-up's
acute / chronic ratio is not shown here: Effort already carries it.

**Second pass (the athlete's call, 2026-11-15).** Plan's « ⋯ » only acts on the week (add a
session, fill the week, talk to the coach); goals, macro plan, trips and the weekly review are
lines at the foot of every week (`PlanAroundSection`, « Autour du plan », each with what is known —
the phase, « 2 déclarés »). « Trajectoire » is two lines (`PlanTrajectoryCards`: name, reading as a
pill, figure, chevron). « Ajuster ton plan » and « Remplir ma semaine » open at part of the screen
while they only ask, and take all of it once the coach works. The macro plan says where the athlete
stands (« Semaine 3 sur 12 », the phase and what it is for, `MacroPlanReadout`), then each phase as
a line that opens onto its weeks — the current one open — each week's load a bar against the plan's
heaviest. Déplacements docks « Déclarer un déplacement »; a trip's line carries its glyph; the form
asks questions (« Où vas-tu ? », « Quand ? », « Tu t'entraînes ? ») and docks « Ajouter au plan ».

**Bar, two glyphs (2026-11-15).** Plan's bar holds « Remplir ma semaine » and « Adapter » as icons,
each its own glass button; the « ⋯ » is gone. « Ajouter une séance » opens « Autour du plan ».

**Déroulé, routines (2026-11-15).** A session opens at full height wherever it is tapped. The
déroulé keeps one width for the dose column and a slot for the exercise's picture on every line
(a glyph where none exists), so names and doses line up. « Consigne » is gone: the déroulé says
what to do. A routine is a hairline block with « Fait / Raccourci / Sauté » on the line itself
(where the session's day has come); a done session answers the same questions from its activity
(`ActivityRoutinesSection`, read from the linked plan session), so a forgotten mobility can still be said.

**Routines drawer (2026-11-15).** Mobility and stretches left the déroulé: the session's « ⋯ »
opens « Échauffement et étirements » (`SessionRoutinesSheet`): the whole in time, then each routine
laid open with its answer. Plan's « Autour du plan » no longer adds a session — that is done from
Activité.

**Guided session, exercises and history (2026-11-15).** The set in hand is validated in its own card
(« Valider la série »): a button docked at the foot sat under the tab bar, the view being mounted over
the tabs. The overview shows a mark per set and « En cours » / « Terminé » instead of « 2/4 séries »,
and no longer lists the exercises under the title. « Ajouter un exercice » (`ExercisePickerSheet`)
searches the athlete's own exercises first — each with « Dernière fois … · Meilleur … » — then the
bundled catalog; a name found in neither is created once its zone is named, kept as a note on its
sets (« Zone travaillée : … »: the server has no column for it), and found again once saved. It is
offered in a programmed session too: better noted than left out. `/api/v1/strength-exercises`
(`StrengthLibraryStore`, read once a launch and after a save) gives each exercise's last session and
best, computed from the logged sets; a set opens on the last load or hold only where the plan gives
none (`applyHistory`). The coach's generator reads these figures (SHARPIT `formatStrengthHistoryBlock`).

**Strength session into Apple Santé (2026-11-15).** A session followed on the phone and saved is
also written to Apple Santé as a traditional strength workout — its start, its end, its name, the
activity's id as external UUID (`HealthKitWriter.saveStrengthWorkout`), behind the save and never
blocking it. The right to write workouts is asked the first time. No energy is written: the app
measures none. Read back, SharpIt's own workouts are left out of the upload
(`StrengthWorkoutMirror.isOwn`), or the session would be logged twice. A session logged by hand is
not mirrored.

**Turning a week (2026-11-16).** « Plan » and the status pill are held still across a swipe and swap
at its middle; the rings stay in place too and dissolve over the first quarter of the turn. Both are
drawn outside their page meanwhile, so a week's `ScrollView` is not clipped (`scrollClipDisabled`) and
the header is framed to the page's width — the swap is measured against it. Checked on a screen
recording, frame by frame: clipped, the title vanished for the second half of every swipe.

**A set's line names both figures (2026-11-16).** « 15 × 10 kg » left the first figure unnamed: the
athlete typed a load there, it was stored as repetitions (25 reps at 10 kg for 10 at 25), and the
coach, who reads the last session, prescribed it back the next day. The line reads « 15 rép. × 10 kg ».
The history code was read end to end and swaps nothing.

**Exercise figures (2026-11-16).** An exercise's page shows « Dernière
fois », « Meilleur » and « Volume » as one strip of named columns between hairlines
(`ExerciseFiguresStrip`): the volume's column is there from the start, « — » until a set is done —
it used to appear with the first set and push the sets down.

**Standing exercise notes (2026-11-23, SHARPIT ADR-146).** Under an exercise's name its page shows
« Ma note » — the athlete's note that holds for every session of that exercise (a cue, a setting, a
pain to watch) — or « Ajouter une note »; either opens `ExerciseNoteSheet`, whose save waits for the
server (`PUT /api/v1/strength-exercises`, an empty note removes it). `StrengthLibraryStore` keeps the
notes by exercise key (`athleteNote(of:)`), a note written this launch on an exercise never logged
included. The picker shows it under the history line. The plan generator reads it beside the history.
A session's own set notes are unchanged.

**Exercise progression (2026-11-23).** An exercise already logged carries « Voir la progression »
under its figures, which pushes `ExerciseProgressionPage` (`Route.progression`): « 50 kg → 65 kg
depuis le 20 sept. », the best load of each day as a line (the longest hold for an exercise never
loaded; the Y axis does not start at zero), then every day's sets, newest first. Read from
`/api/v1/strength-exercises/progression?name=` (the last 60 days the exercise was done, folded name).
`SharpitScreenDemo exercise-progression` shows it on fixed days.

**A done session stands where it was done (2026-11-23).** A strength session planned for Monday and
launched on Sunday stayed on Monday, in Plan and in the calendar. The server's link now moves the
session to the activity's day and time (SHARPIT-WEBAPP `done-schedule.ts`; a brick's leg and the
same-day auto-link are left alone). The calendar copy (`AppleCalendarSync`) is kept right seven days
back as well (`PlanCalendarPlanner.lookbackDays`), a done session's event lasts what the activity
took, and an event is read as moved by the athlete only when it left the slot the app last wrote
(`writtenStartsKey`, `AppleCalendarPull.eventWasMoved`): before, any gap between plan and event sent
the session back to the event's slot, undoing a move made in the app.

**The exercise picker browses (the athlete's request, 2026-11-24).** With nothing typed,
`ExercisePickerSheet` lists « Tes exercices » (one line per key, most recent first: two spellings of
one exercise shared an identity and vanished from the lazy list; the five latest, then « Voir tous mes
exercices (N) »; `StrengthLibraryStore` opens on the list kept on disk) then, under « Tous les
exercices », the whole catalog from A to Z
(`ExercisePickerReadout.browseSections`, a letter pinned over its exercises, « # » after Z), and
`ExerciseIndexBar` stands at the trailing edge — ★ for the athlete's own, then the letters: a tap or
a finger sliding on it jumps to the letter, a notch at each one crossed. The field is no longer
focused on arrival, so the list and the index are whole; typing searches as before. The catalog's
names are the dataset's — English for most, French only where an alias exists.

**The catalog is searched in French (the athlete's call, 2026-11-25).** Its names are English; a
query is read through `ExerciseFrenchGlossary` — about a hundred and sixty French gym words and
phrases with their English names, phrases before words, plurals as their singular — so « pompes »
finds « push up » and « curl haltère incliné » the incline dumbbell curls. The names listed stay the
dataset's. A French word the glossary lacks finds nothing: add it there. Exercise thumbnails are
dimmed in dark mode, as Matériel's tiles.

**Exercises as cards, a sheet per exercise (the athlete's call, 2026-11-28; supersedes the set in
hand's card of « Bilan, générateur, renfo » and « Guided session, exercises and history »).** The
session's page lists each exercise as a bordered card holding its sets: its picture (or the strength
glyph) and its name with a chevron (« 1 sur 3 séries » left the card on the athlete's call,
2026-11-28: the ticks say it), a « … » (the sheet, « Compter en durée / en répétitions » for the sets
still to do, « Retirer la dernière série », « Remplacer l'exercice » — the sets kept, the name, picture
and note changed —, « Ajouter un exercice au-dessus / en dessous », « Supprimer l'exercice » after an
alert), then each set as a line — its number in a ring, « 12 rép. » and « 10 kg » each in a hairline
capsule typed in place (« 45 s » and a ▶ for a hold, « /côté » for a set covering both sides), the
tick; a line slides left to reveal « Supprimer » (`SharpitSwipeToDelete`, a UIKit pan that only
begins sideways, so the page still scrolls and the tick it starts on never fires), asked in an alert
before the set goes, and never on an exercise's last set — and at its foot « Évolution » (whenever signed in: its page reads the days from the server and says when there are none) and « Ajouter une série ». No
stepper card, no « Valider la série », no per-exercise page to type the sets on. The name opens
`ExerciseGuidePage`: « Guide » — the catalog's GIF, « Voir l'exécution sur YouTube » (a search for
« <name> technique », `ExerciseGuideReadout`), the figures strip (last time, best, today's volume:
the load lives here), « Consigne du coach », « Note épinglée » (the standing note, ADR-146) — then
« À propos » and « Évolution » (below). The catalog carries no written instructions, so the sheet
has none. A list of exercises (the picker) says
« Dernière fois 3 × 8 » without the load (`StrengthHistoryReadout.lastSets`). The « … » ends on
« Abandonner », one word with its glyph drawn red (a menu renders a template image in its own tint).

**Progression under every spelling (2026-11-28).** The server reads an exercise's days under its name
folded its own way (`exerciseKey`: accents, case and spaces, punctuation kept), the app under
`normalize` (punctuation too): « Traction (lestée) » showed « Dernière fois » and an empty progression.
`StrengthLibraryStore.progression` asks under every name of the library that folds to the same key
here and merges the days (`StrengthProgressionMerge`). Aligning `exerciseKey` with `normalize` on the
server would make it one request.

**More exercises get their picture (2026-11-28).** An exercise whose name no alias spells is matched
to the catalog by its words (`ExerciseMediaCatalog.closestCatalogId`): each read through the glossary,
filler words dropped (« poids du corps », « de »…), an English phrase counted as one unit, the name
covering at least 60 % of both kept — the web resolver's threshold. « Abdos jackknife » finds the
jackknife sit-up, « Pont fessier » the glute bridge. The coach still writes free names: making the
generator name exercises from the catalog is a server task.

**Brackets, « tirage face », the wall (the athlete's remarks, 2026-11-29).** A name is read outside its
brackets first, then each bracket's words, then whole (`ExerciseMediaCatalog.nameCandidates`), an exact
name on any of them before a near one: « Gobelet Squat (Tempo lent) » is the goblet squat, and
« Oiseau avec élastique (Band Pull-Apart) » no longer lands on a band Romanian deadlift. The motions'
aliases spell the coach's French (« tirage face », « chaise contre un mur », « étirement pectoraux au
mur »…). An « oiseau » with a band is pulled apart standing (`band-pull-apart`, the band held between
the hands: `grip: "hands"`). What is done at a wall draws it, a tall `block`: the calf stretch, the wall
sit, and now the chest stretch (the wall on the far side, so it does not hide the body), the wall
push-up and high knees against a wall (« marche contre un mur ») — the catalog's wall exercises,
drawn on a mat or as a run before, point at them.

**À propos, Évolution, the end of a session (the athlete's call, 2026-11-28).** The sheet's tabs are
« Guide », « À propos » and « Évolution ». « À propos » names the target muscle (« Principal »), its
zone and the equipment, in French (`ExerciseAnatomy`), from the dataset's words the web's catalog
carries, copied into the bundled index by `scripts/exercise-details.py`; the equipment also stands
under the name. No body map: the catalog draws none. « Évolution » (`ExerciseProgressionContent`)
draws one figure a day, chosen for the exercise (`ExerciseProgressionReadout.measure`): the
estimated one-rep max for a loaded exercise (Epley, load × (1 + reps / 30), the day's best set), so
a day of 80 kg × 3 reads below a day of 70 kg × 12 — the best load alone drew noise; the best set's
repetitions for an exercise never loaded; the longest hold for a hold. « Séances » lists the days'
sets under the curve. Ending a session asks « Comment s'est passée la séance ? »: the effort on a dial
(`GuidedEffortDial`: 270°, cool to warm, the level big in its centre, a notch per step under the
finger), its word and what the level means in repetitions left
(`GuidedStrengthReadout.effortMeaning`), then ressenti on a `CliniqueScale` track, with
« Enregistrer la séance » docked. Saved, the session shows its recap (`GuidedStrengthRecap`): the
« Séance enregistrée » seal arriving once, the name and when, duration / sets / reps / volume /
effort two a row between hairlines, each exercise with its sets folded (« 3 × 8 · 20 kg »), and
« Voir l'activité » (closes, then `ShellRouter.openActivity`) beside « Terminé ». The screen behind
is told (its toast, its refresh) only when the recap closes. The recap opens under a
one-time fall of confetti (`GuidedConfetti`, 3 s, none under Reduce Motion). The dial and the
confetti are the athlete's exception to the root rules (2026-11-28).


**The exercise shown by a 3D mannequin (the athlete's call, 2026-11-28; docs/spikes/exercise-animation-spike.md).**
The catalog's GIFs are 180 px (a condition of the dataset's licence) and their licence for SharpIt is
not settled (`docs/adr/0037`); buying Gym Visual's originals is out of budget. Where an exercise has a
motion, `ExerciseGuidePage` shows `ExerciseMannequinView` instead of the GIF: a mannequin the app
builds from RealityKit primitives (`MannequinRig`: cylinders, spheres, boxes — no model file, no
licence), the worked segments in ink, the rest grey, the equipment drawn with it (bench, mat, barbell,
dumbbells, kettlebell, rings, bars), turned with a finger (`.realityViewCameraControls(.orbit)`),
framed from the repetition's own bounds (`Mannequin.bounds`), still at its hardest point under Reduce
Motion. A motion (`ExerciseMotion`) is a few key poses — the pelvis and each segment's direction, the
right side mirroring the left unless written with « R » — in `Resources/exercise-motions.json`
(`ExerciseMotionLibrary`: catalog id → motion, one motion for every variant drawn alike), about 2 KB
each, shipped in the bundle. `scripts/exercise-motions.py` writes that file and checks every pose with
the same kinematics: nothing under the floor, planted feet and hands solved key by key (two-bone IK)
so they do not slide — those motions are sampled and marked `linear`. The first 26 motions cover the
catalog ids the French aliases name (the athlete's own exercises). `SharpitScreenDemo exercise-3d`
(`-SharpitMotion <name> -SharpitMotionPhase 0…1`) shows one; `exercise-motions` all of them.
Second pass the same day (the athlete's remarks on the iPhone): limbs of one thickness ending round, no
hands or feet (`Mannequin.limbRadius`); the scene's own frame clock (`SceneEvents.Update`) moves the
figure — driven by a SwiftUI `TimelineView` it stood still on the device; equipment that does not move
holds the hands, not the reverse (`planted(hand_target:)` in the script: the pull-up bar and the dip
bars stay put and the body moves, the head passing behind the bar; a bar on the back or the hips is
held all the way); and a list's picture is the mannequin too, still at the exercise's hardest point
(`ExerciseThumbView`), the catalog's drawing only where no motion exists.
The stills have a dark twin (`exercise-thumb-<motion>-dark.heic`, 301 more, ~0.6 MB): rendered on the dark tile by
`scripts/exercise-thumbs.sh <udid> <app> dark` (the simulator put in dark appearance, `-SharpitThumbDark YES`), and
picked by `ExerciseThumbView` from the colour scheme (`ExerciseMotionLibrary.thumbName(_, dark:)`, `ExerciseThumbCache`);
`everyMotionHasItsBundledPicture` checks both.

**The picker ticks several, and shows the exercise first (the athlete's call, 2026-11-28).** In
`ExercisePickerSheet` a line opens the exercise's sheet inside the picker (`ExerciseGuidePage`, « Retour »,
« Sélectionner » docked); its « + » at the end ticks it (a check in ink once ticked) — beside the
alphabet index, which the lines now clear, the athlete's request outweighing the HIG note of 2026-11-24.
Once one is ticked the cross becomes the confirmation (« Ajouter », « Ajouter 3 », « Remplacer » —
`ExercisePickerReadout.confirmTitle`), the only way anything is added: a sheet swiped away adds nothing.
`insertExercises` keeps the order ticked; replacing takes a single tick. Pictures are 56 pt there.
The sheet is pushed in the picker's own `NavigationStack` (a plain page transition, swiped back; the
in-place fade read as odd — the athlete's remark), carries the athlete's history (`tokenProvider`:
« Dernière fois », « Évolution ») but not the pinned note (`allowsNote: false`), and shows the
confirmation in its bar. Second batch of motions the same day: 49 motions for 72 catalog ids, plus the
motions' own `aliases` (folded French names the catalog does not spell — « développé militaire »,
« soulevé de terre roumain »…), read before the catalog id in `ExerciseMotionLibrary.motion`.

**Poses worked out ahead (docs/adr/0090, 2026-12-25).** What follows describes the intent only: `scripts/exercise-motions.py`
now writes `scripts/animation/intent.json`, and `scripts/animation` (its README) solves the poses the app plays —
`exercise-clips.bin`, indexed by `exercise-motions.json`. The app has no key pose and no kinematics of its own beyond
`MannequinSkeleton`; a movement is changed in the scripts, never in Swift.

**Motions checked, pictures rendered ahead (the athlete's remarks, 2026-11-28).** `scripts/exercise-motions.py`
now refuses a motion that passes through something (`collisions`): a bar, a plate, a dumbbell, a
kettlebell or a dip bar against every body capsule, a limb sunk in a bench, a hand inside the head,
the trunk or a thigh, a loop that does not close, a joint that jumps — 25 samples a repetition. It
found the held equipment drawn inside the thighs: a bar now follows a path in front of the legs
(`hanging`, `held`), dumbbells hang handles forward beside them (`grip: "neutral"`), and the arms are
solved to it. Lime is the load, what is lifted (plates, dumbbells, a kettlebell); what is held or
stood on — bars, rings, benches — is the frame's grey. A list's picture is no longer a live scene
(49 of them made the picker's scroll stutter) but a still rendered by the same mannequin
(`scripts/exercise-thumbs.sh`, the `exercise-thumbs` demo's grid, `Resources/exercise-thumb-<motion>.png`,
192 px, dimmed in the dark); `everyMotionHasItsBundledPicture` fails when one is missing. The picker
keeps one navigation bar on its list and on the sheet pushed over it (close or confirm in the bar):
hidden on the list, the bar appeared during the push and shoved the sheet down. « Voir l'exécution sur
YouTube » carries YouTube's mark (`YouTubeMark`, drawn), and the sheet read from the picker drops
today's volume.

**The whole catalog, and how to do it (the athlete's request, 2026-11-28).** `scripts/exercise_coverage.py`
reads all 1,324 catalog exercises by English name and equipment and files each under a motion
(ordered rules, the specific first: « upright row » before « row », a stretch only under a stretch),
excludes what the figure cannot draw — cardio machines, balls and rollers, gymnastics holds, Olympic
lifts, wrist curls (no hands) — and `exercise-motions.py` writes its answer into `catalog`, the
hand-picked ids first: 92 motions now draw 995 exercises (`python3 scripts/exercise_coverage.py`
prints the count). New equipment: a bench or block tilted (`angle`: the incline press, the 45° back
extension), `block` for a machine's seat, pad, box or wall, `cable` (a pulley on its column, its cable
to the hands or to a bar; off the middle it stands twice, a crossover) and `footplate` (a pad that
moves with the feet: the leg press's plate, the leg curl's roller). A shrug raises the shoulders with
the key's `lift`. Smith-machine and lever variants reuse the free-weight motion. Every motion has its
« Comment faire » in the Guide tab (`ExerciseHowTo`, `Resources/exercise-guides.json`, French and
English, our own text): the start position, three or four steps, the breathing and two mistakes with
their fix — so every exercise a motion draws has its instructions.

**Motions held to invariants, a body map (the athlete's remarks, 2026-11-28).** A segment now turns
about its joint (`Mannequin.arc`, slerp, the same in the script), so a limb sweeps an arc. A bar is
rigid: `exercise-motions.py` refuses a motion whose hands change width on a bar or leave its line
(the bench press slid 77–100 cm), and the bars are solved on a path (`bar_path`, a J for the bench, round
the chin for the press); the cable handle, the pulley's column, a foot plate and an elastic are checked
against the body too. A dumbbell turns with the forearm holding it (`Mannequin.handleAxis`: across the
forearm, along the body in a hammer grip). Each exercise gets its own equipment and arms: an elastic
(`band`, stood on or tied where the pulley was) for a band exercise, the arms half a repetition apart for
an alternating one, one arm and one dumbbell for a one-arm one (`-band`, `-alternating`, `-one-arm`
variants, sharing their movement's « Comment faire »). « À propos » opens on a body map, face and back
(`MuscleMap`, our own outlines): the catalog's target in red, what the movement also recruits paler
(`MuscleSecondary`). « Comment faire » closes the Guide tab, under YouTube and the figures.

**Motions reviewed as a body (the athlete's call, 2026-12-26; `docs/adr/0088`).** `exercise-motions.py` ends on
`exercise_biomechanics.py`, which reads every frame the app shows (60 a second), not only the keys, and fails the
run on any finding: joint ranges that depend on the neighbouring joints, what is planted sliding, the
zero-moment point (load included) leaving the feet, a flight that does not fall at g, a joint that jolts, a
medicine ball the hands do not hold. The body itself (`exercise_body.py`) is shared by the two scripts and must
match `Mannequin.bones`. A new motion that leaps or steps is written in seconds with `by_frame`; a held one with
`planted`. Never widen a limit to let a motion through: the limits say why they are what they are. A bar on the
back rides the trunk (`MannequinRig`), as the scripts assume. What it cannot see: joint torques, a spine that
bends (the trunk is one block), hands and feet (not drawn). After changing a motion, re-render its pictures.
This review reads the intent only: the app plays poses solved from it (`docs/adr/0090`, `scripts/animation`). A motion
changed here reaches the app once it is solved again; all 301 were, from these corrected intents, on 2026-12-26.

**Every catalog exercise drawn (the athlete's call, 2026-11-28).** All 1,324: `exercise_coverage.py` reads
its `FIRST` rules (the equipment and skills added last) before the general ones, and files the few it
cannot name under the plain motion of the muscle the catalog says they work (`FALLBACK`, 11 of them, 6
nameless in the dataset). Added: a written « hand » bends the wrist and carries what is held (wrist
curls); a gym ball (`ball`, fixed, or rolling under the feet with `grip: "feet"`), a medicine ball, an ab
wheel, a pole (a flag, a rope climb), battling ropes (`band` with `grip: "rope"`); motions on the ball
(press, fly, pullover, crunch, back extension, pull-in, leg curl, seated curl, push-up), the Olympic lifts
(power clean, push jerk, thruster, snatch — the bar round the chin, 97 samples so the hands stay on it),
gymnastics (handstand and its push-up, planche, front lever, muscle-up, human flag, rope climb), cardio
(run, skater, jump rope, bike, ropes, ski erg, sledgehammer, bear crawl, farmer's walk), shoulder
rotation, woodchop, Pallof press, windmill and the stretches left. 194 motions with their variants.

**No third-party picture, and the exercise data read cheaply (the performance pass, 2026-11-28).** The
dataset's GIFs, its thumbnails, the CDN and the « © Gym visual » notice are gone from the code
(`ExerciseMediaCatalog` keeps ids, names and what each works; « Évolution » shows the mannequin). Measured
first: the poses file was decoded whole on the main thread at the first picture of a list. Now
`exercise-catalog.json` (32 KB: which motion draws an exercise) is read apart from
`exercise-motions.json` (the poses, 2.6 MB since every motion is sampled, 0.3 MB compressed), which `ExerciseMotionLibrary.warmUp` decodes off the main
thread once the first screen is up, with the « Comment faire » texts. The pictures are HEIC (2.57 MB of
PNG → 0.41 MB), decoded once each off the main thread and kept ready to draw
(`ExerciseThumbCache`, `preparingForDisplay`); a row shows its tile until then.
`aListsPictureNeedsOnlyTheSmallCatalogFile` holds the budgets. A destructive line in a menu goes through
`SharpitDeleteMenuButton` (its glyph in the system's red, as its title: the house red beside it read as
two reds); « Retirer la dernière série » is gone (a set is swiped away), and the swipe reveals a small
bin on a round tile, not a red slab (`SharpitSwipeToDelete`).


**Fixes of 2026-11-28, late.** A swiped set reveals the bin alone. « Évolution » opened again shows the
days already read on its first frame and reads behind them (`StrengthLibraryStore.cachedProgression`).
« Terminer la séance » is never greyed out: ended before a first set, the session just closes. The
bundled index is `exercises-index.json`, without the dataset's media ids (`docs/adr/0042`).

**A changed session says so, and the forecast gives its figures (the athlete's remarks, 2026-11-29).**
A session rewritten by an accepted morning recalibration (endurance → tempo) carries the server's
`change` (SHARPIT `session-change.ts`): its page says « Modifiée ce matin » under the date and
nothing more (`docs/adr/0074`). What changes is drawn before the answer, on the morning's proposal:
`SessionCompareChart` (the new session over the old one; width time, height cost, area load) and
`SessionChangeSheet`. Demos: `morning-detail`, `morning-detail-low`, `morning-easing`. « Météo prévue » opens on the window's figures (`environmentContext.weather`,
`SessionWeatherReadout`: « 4–5 °C », « 70 % · 1,4 mm », the wind) above its advice, and shows even when
the forecast asks nothing. Rain was never said: the server's `RAIN_RISK` needed 1.5 mm in one hour;
it now also fires on 2 mm over the window or a 60 % chance (`isRainExpected`), the chance read from
Open-Meteo's `precipitation_probability`. `SharpitScreenDemo session-weather` shows both.

**A planned exercise opens its sheet (the athlete's call, 2026-11-29).** In a planned session's
déroulé, a line naming an exercise the app knows (`PlannedExerciseLink`: a motion or a catalog id)
carries a chevron and pushes `ExerciseGuidePage` (read only, the coach's note as its instruction) in the
drawer's stack, or a brick's for a leg, through the `openPlannedExercise` environment action. Its
actions: one alone stands bare, two or more share the glass capsule (`SharpitGroupedActions`).

**Bilan, second pass (the athlete's remarks, 2026-11-29; supersedes the bilan of « Bilan, générateur, renfo »).**
« Séances » counts the plan: the planned sessions marked done over those planned (`sessionsCompleted`,
`WeeklyReviewReadout.sessions`), so a session done the day before still counts; an older review
without it falls back to every activity. The time by sport is a line a sport — its tile in its hue,
« 3 séances », the time (`ReviewSportShares`, `WeeklyReviewReadout.sport` reads a key or the
server's French word). « Bien joué » and « À surveiller » are two titled lists, each fact led by a
glyph in its status hue (`ReviewHighlightGroup`) — no coloured bar. « La semaine qui vient » reads the
coach's « Focus » paragraph and « Une action » as « À faire en premier » (`WeeklyReviewSections.actions`):
before, the focus was a paragraph the screen dropped and the action landed in « À retenir ». The
server counts every session in the figures (SHARPIT ADR-126 amendment); the model's copy leaves out
Strava-only ones and is told the volume is incomplete. `-SharpitWeeklyReviewDemo` shows it.

**Every exercise drawn with its own equipment (the athlete's audit, 2026-11-30).** « Tirage horizontal aux
anneaux (Rowing) » showed a barbell row: the bracket's « rowing » matched the barbell row's alias exactly.
An audit of the athlete's 263 names and the 1,324 catalog exercises found about 30 names drawing another
exercise and 283 exercises drawn with other equipment (a cable as dumbbells, dumbbells as a barbell…).
Now: a name that states its equipment (`ExerciseGear`: « aux anneaux », « avec élastique », « haltère »,
« barre » but not « barre de traction », « poulie », « kettlebell », « poids du corps »; none when it offers a
choice) only matches a catalog exercise done with it; a name a motion's alias spells resolves to the catalog
exercise that motion stands for (`exercise-catalog.json` `exercises`, written by the script: drawn with the
same equipment first), or to none, so « À propos » names what the picture shows. A plain « Squat » or
« Fente » is the body-weight movement, as the home sessions mean it. `exercise-motions.py` gives each catalog
exercise its equipment's variant (`-cable`, `-kettlebell`, `-dumbbell`, `-barbell`, `-bodyweight`: the load
swapped, a pulley placed where it clears the body — below the hands, then to the sides, behind, above), kept
only when it passes the collision checks; it prints what is still drawn otherwise (`EXERCISE_MISMATCHES=1`
lists them) and, since the leftovers below, fails on any (`catalogExercisesAreDrawnWithTheirOwnEquipment`: none).
A cable may run to one hand (`hand`), a band to the ankle (`grip: "ankle"`), and a band tied off the floor
hangs from a post. New motions for the athlete's own exercises: the half-kneeling hip flexor stretch, bird
dog, quadruped hip extension, thoracic rotation, single-leg glute bridge, seated hamstring stretch,
Bulgarian split squat with dumbbells or a barbell, overhead lunge, seated hip internal rotation with a band,
band shoulder dislocates, the lateral lunge without a bar. The dips hang higher (the feet nearly touched the
floor) and the ring row keeps its elbows in.

**The audit's leftovers (2026-11-30).** The quad stretch's hand holds the foot, the standing hamstring
stretch folds from the hips with the hands sliding down the shins, and the Bulgarian split squat's
picture is its bottom. New motions: L-sit on parallettes and hollow body (French aliases « équerre »,
« position creuse », and their guides). A band on a bridge, a squat or a seated abduction is a loop above
the knees (`band` with `grip: "knees"`). The last 43 exercises drawn with other equipment now have their
own: a bar the free hands drifted on is put back at one width (pullovers, overhead extensions), cleans and
snatches with a dumbbell or a kettlebell in each hand, a dumbbell deadlift, chop and kettlebell high pull,
a bar on the back for the step-up, the sumo squat and the side bend, and the landmine (`barbell` with
`grip: "landmine"`: one end in a pivot at `at`, the loaded end in the hands) for the 180, the skier and the
lateral raise. A key's `twist` turns the shoulders about the trunk, in radians, the hips staying square
(the barbell twists, the landmine 180); a bar on the back turns with them.

**Ajuster le planning asks first (web ADR-154, 2026-11-30).** The adjustment may come back with
questions and no changes (`V1AdaptPlanResult.questions`): `PlanAdjustmentStore` goes to `.asking`, the
sheet draws `CoachQuestionsCard` under the coach's summary, and the last answer picked asks the coach
again with `answers` — it never asks twice. « Passer » sends « Je préfère ne pas répondre » for each.
« Recommencer » forgets the answers.
Since SHARPIT-WEBAPP ADR-210 (2026-12-19) the server adjusts by rules — the engine's week minus the plan in
place, answered in well under a second — and never asks: the `.asking` path stays for an older server.

**L'effort par exercice (SHARPIT ADR-158, 2026-11-30).** The guided session's last page asks, under
the feeling, how each exercise's last sets were — « Tes exercices », a menu of five words
(`StrengthSetEffort`: Sans effort, Facile, Juste bien, Dur, À bloc), each stored as the block's RPE
(5, 6, 7, 9, 10). The muscle freshness reads it; an exercise left unrated sends none.

**Blocks as done, set types (SHARPIT ADR-162, ADR-163, 2026-11-30).** A guided session saves one
`StrengthSet` row per run of identical sets, in the order done (`activityExercises`): a warm-up at
40 kg then two sets at 60 kg are two blocks, no longer three sets at 60 kg. A logged session reopened
reads an exercise's blocks as one, its sets numbered through. A set's ring opens a menu of its kind
(`StrengthSetKind`: normal, Échauffement, Série dégressive, Jusqu'à l'échec), shown in the ring as
É / D / F in ink; a change of kind starts a new block. The server leaves a warm-up out of volume,
muscle freshness, compliance, the last load and the bests; « Records » and « Évolution » skip it and
list it as « · échauffement ».

**Set kinds in colour (the athlete's call, 2026-11-30, an exception to « no control takes a hue »).**
A set's ring takes its kind's status family (`StrengthSetKind.status`): warm-up amber (watch), to
failure red (alert), drop set blue (protect) — the tint as fill, the dark tone for the ring and the
letter. Measured: the dark tone reads ≥ 5:1 on its tint and ≥ 3:1 on the card in both appearances,
where amber's `mark` gave 2.46:1 on white. Under deuteranopia amber and red come close, so the letter
É / D / F stays: the colour helps, the letter decides.


**Scroll pass on the guided session (the athlete's remark, 2026-12-04).** Two costs read in the code,
neither measured on a device. The Bluetooth heart-rate monitor was a `@StateObject` of
`GuidedStrengthWorkoutView`: each beat it published redrew the whole page — every exercise card —
once a second, under a scrolling finger. It is now held in `@State` and read only by
`GuidedHeartRateChip` and the picker. The live mannequin asked `Mannequin.bones` (dictionaries and
arrays) on every frame of the scene's clock: `MannequinRig.play` cuts a repetition into sixty poses
a second (`MannequinLoop`), skips a frame that falls on the pose already shown (every other one at
120 Hz), reads a pose of an earlier repetition back instead of computing it, and holds still while
scrolled out of sight (`onScrollVisibilityChange`). Left as it is, unmeasured: the dock's sheet is
drawn under a full-screen `.mask` (`GuidedWorkoutDockHost`), a likely offscreen pass per frame.

**One exercise at a time (the athlete's mock-up, 2026-12-05; supersedes the list of cards of
« Exercises as cards » — what a card holds and its « … » are unchanged).** The guided session's page
shows one exercise: its mannequin moving on the sheet's wash, no tile (`exerciseHero`,
`ExerciseMannequinView(showsStage: false)`; none for an exercise no motion draws), then the session's
exercises as a strip of round pictures — the shown one larger in an ink ring, a done one ticked,
centred while they fit and scrolled otherwise (`exerciseStrip`; hidden for a single exercise) — then
that exercise's card. The card opens on the exercise's name in slate (it still opens the sheet) over
the set in hand, « Série 2 sur 4 », « 4 séries faites » at the end
(`GuidedStrengthReadout.setInHand`); this brings back the count the card had lost on 2026-11-28. A
figure sits in a tile capsule (an ink line while typed), the tick is a disc — ink once done, a tile
waiting — and the set in hand (`GuidedStrengthSession.setInHand(ofExercise:)`) has its number on an
ink ring; a set's kind keeps its colour. Ink, not the mock-up's green and blue: a check is ink. The
page opens on the session's next set to do, then stays on the exercise shown (`selectedExercise`,
pinned by the first tick): it never turns by itself, not even on an exercise's last set (the athlete's
call, 2026-12-05); only the strip turns it. A turn slides the hero and the card in from the side it
was pressed on, 16 pt and a fade (`turnTransition`), the leaving one only fading, `SharpitMotion.selection`.
The hero's slot is always 220 pt: an exercise no motion draws shows its glyph on a tile there, and its
strip picture shows its initials, so the page never jumps between exercises; the mannequin is drawn whole, with no fade at
the top and no soft edge under the bar (`ScrollUnderGlass(hidesTopEdge: true)`; the athlete's call, 2026-12-05). A picture carries an ink arc for the sets done of an exercise
half done, a check once it is whole; the strip fades at its edges when it scrolls. An exercise added or
put in another's place is shown at once; « Ajouter un exercice » under the sheet adds right after the
exercise shown, not at the session's end (the athlete's call, 2026-12-05).
Second pass, closer to the mock-up (the athlete's call, 2026-12-05, over the ink-only rule for this
screen): the wash covers hero and strip; the strip's pictures sit on their grey tile (opaque: the strip scrolls over the hero), one size, all the same size — no picture scales;
the blue ring (`statusProtectMark`) stays fixed in the strip's middle and the exercise shown comes into it — the strip is a dial
(`scrollTargetBehavior(.viewAligned)`, `scrollPosition`): it rests with a picture in the ring, the ring is drawn outside the picture's edge — at rest it sits on the circle, never over the picture (it hid a
pull-up's head) — and widens (×1.16) only under the finger (a drag, its fling; a programmatic scroll may never
report idle); after a finger's scroll the strip re-centres the picture nearest the ring, since the aligned target
sometimes left it between two, a notch is felt at each one
entering it, and the page turns when the strip comes to rest, not at each picture crossed (the athlete's call, 2026-12-05); a finished one receding into the page (a veil of the card's colour, 84 %) with one thin green check
(`statusGoodMark`) in its middle — no badge, no fill; in the dark the pictures that are not shown wait at 60 %
and the ring is 3.5 pt instead of 2.5, the blue ring on the picture's own edge — no gap,
no second (green) ring for a half-done one; the strip (a `LazyHStack`, as the reorder column is a `LazyVStack`: forty exercises build only what is on screen —
`SharpitScreenDemo stress-strength-many`) is an arc, its ends 30 pt lower than its middle, always scrolled with half its width as margins so the first and the last exercise reach the screen's middle
(in two parts: at rest a laid-out offset from the picture's place in the dial, so the reorder flight starts
where it is drawn, its check with it — plan 008; while the strip turns, a `visualEffect` adds the change frame by
frame, with no state — a state-driven arc trembled, one frame late); an exercise no motion draws shows the hero's glyph in the strip too. Under them, with no gap, one
white sheet rises over the wash (32 pt top corners) holding the card — no bordered card — and « Ajouter
un exercice ». The name is one line, cut at its end. All sets done, the title keeps its shape: « Série 4
sur 4 ». A done set's tick is green. The bar carries no title on this page, only « … »: the heart rate
(a tap picks the sensor), the clock (one tap pauses or resumes, no menu; paused, its glyph is ⏸ and only the sets' ticks grey out —
repetitions and loads stay editable, `completeSet` refuses a tick, the Live Activity's too — no « En pause » pill,
no « Reprendre » button). Each foot figure holds the width of its widest value (`widest`: « 0:00:00 », « 000 »,
« 000/000 »), so the row never moves as the clock, the heart rate or the count changes and the sets done out of all — never the
volume, which ran to six digits — stand at the page's foot as three figures on round tinted tiles (`sessionStats`, `GuidedSessionStat`), under the rest
bar when one runs — no calories: the app measures none. A session logged by hand keeps
`sessionFigures` in the sheet. No rest bar in the page (the athlete's call, 2026-12-05; supersedes « The rest has
no page of its own » of 2026-12-04): during a rest the foot's clock counts it down, an hourglass on its tile
ringed by what remains; − 15 s, + 15 s and « Passer » live in the Live Activity (lock screen, Island). « Terminer » left the menu for the bar's right; « … » sits on the left (the athlete's call, 2026-12-05).
« Réordonner les exercices » no longer opens a sheet (`ExerciseReorderSheet` is gone): in the page, the hero,
the sheet and the foot fade — kept mounted, so the mannequin is not rebuilt — and the strip's pictures travel
(`matchedGeometryEffect`) into a column with each exercise's name (`reorderColumn`); a row (`GuidedReorderRow`) is dragged by its
handle (a high-priority gesture, before the column's scroll; the finger's offset is the row's own `@GestureState`,
so a drag frame redraws that row alone, and the lifted row takes no animation, so it never leaves the finger), one row height crossed moves the exercise and
its sets one place with a notch felt, VoiceOver has « Monter » / « Descendre », and « OK » brings the page back.
The hero is pinned behind the page: the strip and the sheet scroll over
it, and once it is covered the mannequin holds its pose (`isHeld`, from `onScrollGeometryChange`).
At the page's top the hero is in front (`heroTakesTouches`, `zIndex`), so a finger turns the mannequin
(orbit); scrolled even a point, the page is in front. The two do not overlap at the top, so the swap never
shows; the glyph hero passes its touches through. The menu says
« Ajouter un exercice avant / après », the strip running sideways. Written without Xcode at hand:
parsed, not built — to be looked at with `SharpitScreenDemo strength`.

**Trips found in the calendar, the trip's sports, today's ring (the athlete's call, 2026-12-04).**
Déplacements opens on « Dans ton calendrier » when the athlete's calendars hold trips not declared
yet (`CalendarTripDetector`, read from `AppleCalendarSync.upcomingEventFacts`, full access only): an
event of the next 60 days that is one-off (not recurring), not a SharpIt session, and reads as a trip —
over two days or more, or a title or place that says travel (vol, train, hôtel, séminaire, vacances…).
One a declared trip or constraint already covers, or one dismissed, is left out. « Ajouter » pushes the
trip's form filled from the event (`CalendarTripDetector.draft`: name, place, days), saveable as it
opens. The place is the event's town (`CalendarTripDetector.destination`, the athlete's call,
2026-12-04): its location's text, else the place picked on a map (`EKStructuredLocation.title`),
read down to the town when it is an address (the word after the postcode); else the town the title
names after « à », « pour », « vers » or « → »; « Ignorer » keeps it out for good on this iPhone (`CalendarTripDismissals`). The home town is not
known, so a long event at home is proposed too. In the form, « Tu t'entraînes ? »'s sports are one tile
shape in both states (`TripSportTile`): kept, the ink tile with a white glyph; left out, an empty tile
with a hairline and a grey glyph — no check, the fill says it. Plan's ring around today's tile now sits
on the tile's edge (2 pt out for a 2 pt line), no gap between them.

**Staircases (2026-12-07, `docs/adr/0053`).** Every scale here is now `CliniqueScale`'s staircase — bars
rising step by step, lit up to the answer, the figure rolling to it — and every feeling the five tiles
(`RessentiStepPicker`, the chosen one ink-bordered). Question sheets open at their content's height
(`sharpitFittedDetents()`); one that saves on each answer says « Enregistré » in its own toast. The guided strength session's ressenti is the five tiles (`SessionFeelingPicker`).

**A session's shape, the reason first (the athlete's call, 2026-12-13, `docs/adr/0064`).** This replaces
what is above where they differ. `PlannedSessionSummary` puts the coach's reason under the title, before
the figures — no « Pourquoi cette séance » section at the foot. « Déroulé » opens on the session's shape
(`SessionShapeBar`, `SessionShapeSegment`): one bar a step, a repeated set unrolled, as wide as the step
lasts and as tall as it is hard, the work in the sport's hue and the rest paler. It reads the `kind` and
`seconds` the server now sends with each endurance step, and is left out when a step has neither (an
older server, a distance step, strength). A step's line leads with its length in ink, and its target sits
in a tile capsule. A proposal's breakdown used to be one derived block: the server read the coach's
prescription in the wrong shape (SHARPIT-WEBAPP `0a556d54`). In the onboarding the proposal is a sheet
with a grabber, no « Fermer » and no bar title (`ProposedSessionPage(showsTitle: false)`).
