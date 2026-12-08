# Journal

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Journal.** `JournalView` asks for the day signals the athlete turned on, and
`JournalPrefsDrawer` chooses them. Preferences are kept as the raw JSON the server sent
(`JournalPrefs.raw`): the web stores keys the app does not model — nutrition panel,
thresholds — and the server rebuilds its enable map from defaults for every key a
payload omits, so sending back only what the app renders would silently reset the rest. The
catalogue in `JournalTrackables.swift` therefore covers the signals the app can render, never
all of the web's. The diets (`diet_*`, kind `.diet`) sit in the drawer's Nutrition section and draw
no row on the day: Nutrition's header names them and the coach reads the food against them.
« Conduite » (`metric_driving`, Style de vie, off by default) records the minutes driven
(`drivingMinutes`, a column of the day like caffeine and hydration), set in `DrivingInputSheet` by
quarter hours.

Humeur reads the morning check-in (`/api/v1/wellness-checkin`) when the journal row carries no mood — the mood lives there, the row only echoes it when answered from the journal; a day with only a check-in counts as noted, here and in the server's journal data days. The day picker marks the journal as the day screens mark their data (`SharpitDataDayMark`): a dot where something was noted, a ring where the day was read and holds nothing, nothing while unknown — from `/api/v1/data-days?domain=journal`. The journal and the day screens read their marks through one `DataDaysMarker`: the 91-day window holding the week in view first (the strip scrolled back, a month opened), then the rest of the history in a task of its own that a screen left mid-way does not cancel; a window that failed is read again when next needed. The journal's skeleton is its own rows redacted, under a date picker that stays put — only until the preferences are first known: after that a day not read yet is drawn as the athlete's own rows with only their values redacted and nothing tappable (`JournalStore.isReadingDay`, `journalValuesPending`), the neighbouring page of a swipe too. A day that fails to load says so under the picker, never in its place; a painted day that fails to refresh keeps its rows and says it in a toast.

The journal's toolbar opens « Analyses » (`JournalAnalysesView`, `JournalAnalysesStore` owned by
`JournalView`): what the habits go with, from `/api/v1/journal/analyses` (the web's own reading,
never computed here). Closed with its progress until seven days carry a signal; then the verdict
on the ink plate, « Ce qui t'aide », « Ce qui te freine » and « Pistes à confirmer », one card per
outcome (Sommeil, Récupération, Body Battery), each habit a dumbbell on the domain's shared axis
(`SharpitDumbbellTrack`: the median without, the median with, the days behind them, dashed when
weak), and the footer says an association is not a cause. No 7-day habit test: left out on purpose (2026-10-06).

Sections follow *when* a signal happened, not what kind of thing it is: Journée (the three
metrics), Checklist auto, Nuit dernière, Signaux du jour. `JournalDayWindow` is its own axis
beside `JournalCategory`, which still drives the drawer's filters — the web separates them
too, so one cannot be derived from the other. The automatic checklist is read from
`/api/journal/day-signals` and never recomputed: the thresholds, the sports that count as
cardio and the minutes summed per activity all live in the web's `journal-auto-checklist.ts`,
and a second implementation would diverge the first time a threshold moved. Its lines are
read-only, so they carry no toggle and no chevron, and the route is called only when the
athlete enabled one.

**Clinique.** The journal follows its mock-up (`docs/adr/0035`): « Choisir mes signaux » in the bar,
« Journal » as the page's title, and under it the day (it opens the calendar; a swipe turns the day —
the week strip is gone) with, in words, « 5 jours d’affilée » once two days in a row are noted (no
signal count, no streak badge — the athlete's call, 2026-11-29). One table split by
hairlines (`JournalLines`, `JournalLine`), in the order the day was lived, without section names: the
mood first (a capsule the size of an unanswered one, read from the morning), caffeine stepped in place by 80 mg (`JournalStepper`; the
words still open the sheet with its presets), water with « + 25 cl », driving, the automatic checklist
(a check, read-only), the night's signals (« Cette nuit ») then the day's. A yes / no signal is one
capsule a tap walks through — « À noter », « Oui », « Non » (`JournalFactorLine`, `JournalStore.cycle`).
« Ce que ton journal montre » closes the page with the analyses' headline and opens them.
`SharpitScreenDemo journal` shows it. « Ton ressenti ce matin » (`RessentiDuJourSheet`) is five bordered
tiles, as many bars as the step (`RessentiStepPicker`), details on five dashes (`RessentiScaleRow`),
« Enregistrer » alone under them, no bar (a swipe down closes it for the day, 2026-12-08); `SharpitScreenDemo ressenti`.

**Analyses, Clinique.** `JournalAnalysesView` takes the sleep wash and the large title; « À retenir »
is a bordered card — the sentence to act on, what it rests on, what already holds — and each
outcome's habits stay dumbbells under their titles. `SharpitScreenDemo analyses` shows it.

« Mes signaux » (`JournalPrefsDrawer`) filters with the app's chips — ink once chosen, a hairline
otherwise — and titles each group.

**Second pass (the athlete's call, 2026-11-15).** The day is titled groups again — « Journée »,
« Mesuré pour toi », « Nuit dernière », « Signaux du jour » (`JournalGroup`) — each line opening on
its glyph. A signal shows both answers (« Non » / « Oui », `JournalFactorLine`): a tap gives one, a
second tap on it takes it back (`JournalReadout.tapped`); the cycling capsule is gone.

**Hues.** Each group lends its lines' glyphs a data hue on its faint wash (`journalHue`: nutrition
for the day's values, recovery for what was measured, sleep for the night, coach for the signals);
the sheet takes the coach's wash. Words and answers stay ink.

**Third pass (2026-11-15).** The bar holds the analyses (a chart glyph) and « Mes signaux » (a
plus). Every line's control is a button: the mood and driving capsules open their sheet. Caffeine
and water read alike — a stepper (a coffee, a glass) and a line « Un café ≈ 80 mg » / « Un verre ≈
25 cl »; their sheets, and the driving one, are one light sheet (`JournalAmountSheet`: the figure
between − and +, the usual portions to add, « Remettre à zéro »). « Mesuré pour toi » takes each
line's own glyph from the catalogue (`JournalCatalogue.emoji(forAuto:)`). « Mes signaux » keeps
its sheet as it was (the athlete's call): only each signal's glyph takes its category's hue
(`JournalCategory.hue`) — no mark or rule on the titles.

**Check-ins, wide tiles (2026-11-15).** Both check-ins answer on the session rating's five wide
tiles with the word read beside the name and the two ends named under (`WellnessDimensionRow`,
`WellnessReadout.ends`): the journal's « Humeur et ressenti » (a titled sheet, « Enregistrer »
docked) and the details of Résumé's « Ton ressenti ce matin » — the thin dashes are gone.

**Check-ins, one track (2026-11-15).** The wide tiles are gone: every question of both check-ins is a
`CliniqueScale` (`WellnessDimensionRow`), answered by a tap or a slide along its track.

**The last coffee's time (SHARPIT ADR-138/139, the athlete's request, 2026-11-21).** The caffeine
sheet ends on « Dernier café » and its time (`CaffeineTimeRow`, a compact time picker), sent as
`caffeineMinute`. A coffee added today sets it to now (`JournalStore.caffeineMinute`); a coffee
noted late is changed to its real hour there; added to another day it has none until « Indiquer
l'heure ». A lower total keeps it, zero clears it. The server places the coffee on « Fil de la
journée » at that time and reads the last coffee against the next night's bedtime (« Café tardif »
in the journal analyses). `JournalAmountSheet` takes an optional detail line for it. Written without
Xcode: not built or seen yet.

**Check-in reminders, day by day (SHARPIT ADR-159, 2026-11-30).** The 10 h / 16 h reminders
(water, caffeine; `DayCheckInReminders.swift`) are no longer repeated blindly: `DayCheckInReminderPlanner`
places each slot on each of the next seven days (`day-checkin-<kind>-<yyyy-MM-dd>`), leaves out today's once
its entry holds the answer (read on refresh, and `JournalStore` cancels them after a save), and the silent push
after a sync places them again with the session reminders. Since 2026-12-03 there are two, each with its own
switch (`hydrationReminder`, on; `caffeineReminder`, off unless asked for): the 14 h mood reminder is gone, since
the mood is read from the morning check-in and the reminder rang over it; caffeine rang daily for an athlete who
logged it 6 days out of 27. The old single switch (`dayCheckIns`) is read where `hydrationReminder` is absent.

**Turning a day (the athlete's remark, 2026-12-03).** The journal seemed to reload on every swipe,
and its date flickered. Now, as Résumé does: the date turns on the swipe — a tap still being
written is sent behind, for the day it was made on (`JournalStore.selectDate`) — and the page a
swipe brings in is that day's own (`knownDay(on:)`): its date, and its answers when the day was
read before, this launch (`dayReads`) or kept on the iPhone. The days on either side of the one
shown are read ahead. The preferences are the same every day: a day's kept copy only stands in
until the server's are read, never over them. The checklist and the check-in's mood are asked
together. « Journée complète » lands, and is felt, only when a tap completes the day on screen —
never on turning to a day already full (`JournalDaySeal`, a new identity per day and once the day
has settled, `isSettlingDay`). The streak is the same on every page. A day never read still shows
its rows with their values redacted until its answer comes.

**Staircases (2026-12-07, `docs/adr/0053`).** Every scale here is now `CliniqueScale`'s staircase — bars
rising step by step, lit up to the answer, the figure rolling to it — and every feeling the five tiles
(`RessentiStepPicker`, the chosen one ink-bordered). Question sheets open at their content's height
(`sharpitFittedDetents()`); one that saves on each answer says « Enregistré » in its own toast. « Ton ressenti ce matin » keeps « Enregistrer » as its only word; its details and the check-in's four
questions are `.compact` rows lit in the answer's colour, green where the answer is good news
(`WellnessDimension.highIsGood`).
