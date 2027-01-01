# Steel

The app's pages. « Steel » is only the name of the directory and of its types: nothing looks like metal, they are dressed in the app's own design system (`docs/adr/0087`). The first design was deleted on 2026-12-28 (`docs/adr/0103`); the Git tag `first-design` keeps it. `Features/` holds what the pages read with: stores, readouts, drafts, and the few views they share (the guided strength session, the exercise list).

**The look.** Read `docs/adr/0035`, `0043` and `0076`: a flat sheet, SF Pro in two weights, slate for what is said beside, hairlines between rows, hues on glyphs, rings and charts only. The pieces here (`SteelLeaf`, `SteelItem`, `GlassWord`, `SteelEngraving`, `SteelTrack`…) take every colour and size from `SharpitColor`, `SharpitTypography` and the Clinique primitives: never a value of their own.

**Gaps and corners** (2026-12-30, held by `SteelLayoutTests`).

- **A gap above comes from `SharpitSpacing`**: `xs` 8 and `sm` 12 inside a group, `md` 16 between its parts, `lg` 24 and `xl` 32 between groups; `part` 40 and `chapter` 60 where the gap alone sets apart (a session's page). What belongs together stands closer than what does not. A value that lines two things up is not a gap: it says `// aligned:` and why.
- **A corner comes from `SharpitRadius`**: `large` 28 for what is written in or chosen (a text field, an offer, a photo), `panel` 20 for a card, `inset` 16 for a cell, `tile` 10 for an icon. The coach's bar and the pictures to share keep their own drawing.
- **A row of a list of settings or results that opens a page ends with `SteelPoint`** (`opens: true`), after its value if it has one. One that acts, or opens a file or a sheet, has none.

**Six sizes of text** (`docs/adr/0111`, held by `SteelLayoutTests`): 34 for a moment (the first pages, a price), 26 for a page's sentence and its figures, 19 for a section, 16 for a row and for reading, 14 for a note, 12 for a caption. A figure alone on its page starts at 40. `SteelSentence` and `GlassWord` draw the size they are given.

**The rules the athlete set (2026-12-22 to 24).**

- **One bar, the system's** (`SteelShell`): Jour, Semaine, Saison, Corps, and the coach on the round button the system sets apart (`TabRole.prominent`), drawn as the app's mark. It stays under every page. Touching a tab never opens a page.
- **Semaine's « + » is a menu of two**: plan a session, or start a strength session now (2026-12-26). The page that adds a session never starts one.
- **One list of exercises**, the shipped `ExercisePickerSheet`, planning as well as training: a second one, in a grid, was refused (2026-12-26).
- **The heaviest dumbbell is said under its line of « Ton matériel »** (`maxDumbbellKg`): at home the plan and the coach never pass it, and make up for it in repetitions (SHARPIT-WEBAPP ADR-253).
- **An exercise's gear is read from its figure** (`ExerciseKit`, `docs/adr/0114`), « Matériel » under it with the drawings of « Ton matériel »: never from the catalog's word or a stored id its name contradicts. A name added to the server's list is added to `LIBRARY` in `scripts/exercise-motions.py`, with its movement, pictures and text.
- **A strength session finished with no set done just closes**: nothing is asked, nothing saved.
- **What is read is pushed in its tab** (`steelPush`), **what is written comes in a sheet** (`steelSheet`). Never the system's `navigationDestination(item:)` in a tab: mixed with the tab's path, the way back skipped a page. No zoom, no flight, no way back of our own.
- **A sentence is answered by its one word on a tile** (`GlassWord`, `GlassMenu`). What answers a touch is glass (`steelGlass`, `SteelButtonStyle`), barely tinted: clear, it vanished on a white page. What is written in, or simply laid there, is `steelTile`.
- **`steelTempered` commits the body or the plan**, in ink: one a screen at most. Everything else is `steelCold`.
- **A number is never picked from a list**: its word opens a `SteelRule`.
- **Every menu is the system's** (`SteelMenu`), and what a menu cannot hold is its popover (`steelPopover`, `steelRule`; from the bar's « … », `steelBarPopover`, never a popover hung on the whole page).
- **A form speaks for itself** (the athlete, 2026-12-26): what is answered most is a touch away (`SteelTellField`'s wishes, balls, glass words), nothing is said twice, no paragraph explains a control, and « Garder » only shows once something changed. What the session's page already asks is not asked again in its correction.
- **A measure touched on Jour opens its page, never a sheet over it**, even with nothing noted (2026-12-26).
- **What the coach offers is taken or left at the end of its line** (`SteelPickRow`): a week written (`SteelFillPage`), changes to the plan (`SteelAdjustPage`). The shipped sheets of Plan, the state, the calendar, the session form and the goal picker are no longer opened from here.
- **Red words have a red glyph**: `SharpitDeleteMenuButton` in a menu, `SharpitDeleteLabel` in a page.
- **Sports are chosen on balls of glass** (`SteelSportGrid`), in « Tes sports » as for a trip or a constraint: the one glass inside a page.
- **A personal value is never coloured as good or bad.** An effort takes the five zones' colours (`SteelColor.heat`), a sport its own hue.
- **The strength session is the shipped one** (`GuidedWorkoutDockHost`): its sheet over the tabs, its line in their bar. The pages here only start it.
- **No coloured bar in the margin of a row, 24 pt at the sides. Never sculpt or draw a human body**: what is shown is a scan (`docs/adr/0091`) or the shipped mannequin.

**The coach's button is green** (`SteelCoachSign`), the only one in the bar that is not ink, and turns once on itself when touched: the bar takes a picture for a tab, so the turn is a run of pictures. Its count is drawn in that picture on a bar that folds: the system’s badge was cut by the button’s edge at each fold (2026-12-29).

**Motion** (`SteelMotion`, 2026-12-24, asked for by the athlete: « gros changements »).

- **A drawing is traced once, the first time it is seen** (`steelTraced`, `steelSeen`), never again on the way back; under the launch picture it waits. A chart, a route, the year, bars, rings and dots all do.
- **The ring fills to now, and each session lands as it is reached.** What the finger slides is `SteelGrip`: a white pebble that swells into a lens. Sessions come forward as the hour nears them.
- **Rows come up from under the bar** (`steelRises`), and docked buttons part from one piece of glass (`glassEffectID`).
- **On the coach the bar folds into one round button**, the tab one came from, and the field takes the rest of the line (`SteelWayBack`, 2026-12-24); writing or dictating takes the whole line. The bar stays whole on an iPad and while a strength session runs, whose line it carries. The way back is the same move reversed.
- **The folded pieces are laid from the edge of the screen**, 21 pt up, never from the safe area: the system drops its bar when it pleases, and on the phone they started 25 pt too high (the athlete's recording, 2026-12-25). The field takes no touch until the page has settled, or a second tap on the coach's button brings the keyboard.
- **The folded pieces end exactly where the system's bar stands** (62 pt high, 20.5 pt from the sides, its signs, its words and its dark seat), and the page is left once they have landed: a few points off, the two bars showed double as one faded into the other (the athlete's recording, 2026-12-25). Their glass is not interactive, which swells under the finger.
- **That move only moves glass.** The words, the field and the menu are laid out once, at their final place; no blur; nothing is read before the page stands (`visits`); the photo library is joined when a photo is asked for; the page is built once under the launch picture (`isWarming`). Built at the touch, it held the screen for 0.75 s. Never bring the system's bar back before the tab changes: it then stayed hidden on Jour. Nor may the coach's page change its mind about the bar from behind another tab (`hidesBar`): as a strength session ended, Semaine lost its bar for good (2026-12-26).
- **One coach button, the bar's.** A page about something says so by `openCoach` (`steelBar`, `SteelSubjects`): the bar's button then opens the coach with that subject tied to the field, dropped if nothing is asked. Only a sheet, over the bar, draws a button of its own.
- **« Effort » is the whole day, « charge » the sessions alone**: said once on the effort page. A mark out of 100 is never called « charge ».
- **Between the coach and another tab, one page melts into the other** (`SteelVeil`): a picture of the page left, over the new one, gone before the coach speaks. Coming home the words stay until the bar has opened out: gone with it, the page stood blank.
- **The stores are made once** (`SteelShell` wraps `SteelPages` in `SteelOnce`): the root view is read again at each change of tab. Nothing passed to the shell by value may change afterwards.
- The mark flies from the button to the head of the page, turning, and the words follow (`SteelCoachPage.arrive`). It keeps its brand's green, never a pillar's hue.
- **An answer always changes something on screen**: « Oui, ça me va » turns the question into « c’est parti. », kept until a session moves or comes (`SteelWeekReading.ahead`), and runs along the rail.
- **A menu's glass is its own**: laid in a larger piece (the coach's field), the menu lifted all of it. A menu that acts has icons (`SteelChoice.symbol`), one that answers a question with values has none.
- Everything goes through `SharpitMotion.gated` or `accessibilityReduceMotion`.

**Turning days and weeks (2026-12-24, the athlete missed it).**

- **Every page of a day turns sideways** (`steelDays`, `SteelDayLeaf` in `SteelDays.swift`, over the shipped `DaySwipe`): Jour, meals, journal; Semaine turns by weeks (`steelTurns`). Its date opens the month in a popover (`SteelMonth`), its tab touched again comes back to now. A new page about a day uses `SteelDayLeaf`.
- **Its content is a function of the day**, never of « the day shown »: it is drawn for the days beside too, from what the store keeps of each (`SteelDayStore.reads`, `SteelFoodStore.on`, `JournalStore.knownDay`).
- **The page beside puts nothing in the bar** (`steelIsBeside`): each one added its « … », three in a row over the date (2026-12-26).
- **The page that came is complete at once** (`SteelTurned`, `steelIsTurned`): nothing in it is traced again, and value-bound animations are disabled for the turn, not only nil. With nil alone the rules slid over the words (2026-12-26). A drawing that moves on its own takes `geometryGroup()`.
- **The page beside is stilled inside its scroll view, never around it**: around, it jumped to its place while the other still slid.
- **Santé is now, never another day** (the athlete's call, 2026-12-24): the page does not turn. What opens from it does: sleep, recovery and effort turn sideways like the meals (asked for on 2026-12-26), and keep, with the age and each marker, a `SteelTimeline`: 7 days to a year, read under the finger, and a day touched on it opens below. The nights and the stress over a year come from `/api/v1/body/series` (SHARPIT ADR-221); against an older server the month the day carries is drawn. No past of the body's age is kept by the server: `SteelAgeLog` writes it on the iPhone.
- A day gone by is told (`SteelDayFacts.isPast`), never asked.

**The ring's colours are what the body did** (`SteelDayHeat`, 2026-12-24): by ten minutes, the most telling of the heart rate, the steps and the energy burnt, (the heart alone left a day of 13,000 steps all blue). The heart comes first from the server, where Garmin sends the whole day at once (`/api/v1/body/heart`, SHARPIT ADR-223), then from Apple Health, which Garmin fills late and little; steps and energy are Apple Health's, read on the iPhone and never sent, each session done laid over it with its own recording, on the training zones' colours, the low end stretched so that a walk or a tense hour shows. An hour nothing was read of is a calm one, and is never said: with holes the ring read as one that wipes itself out, and coloured from its neighbours one run turned the whole day red (the athlete, 2026-12-24). The scale is the training zones' (151 beats of 194 is yellow, never red), and its key stands in the ring's opening (`SteelHeatKey`). What is to come is the bare track, as thick as the rest. No heart at all keeps the brand's green. The server holds no stress by the hour: the page never says « stress ». Slid away from now, the ring offers « Maintenant » in its own opening, and the grip falls back when close. A day over says « Journée finie » and what it held, never an hour, and has no grip until a finger comes. Nothing swells under the finger. Under the ring, that day's sessions and no other day's; a session done shows its map, never a line.

**Corps is one list** (`SteelBodyPage`, redone 2026-12-24): a sentence, the figure with the least fresh muscles and the sore places beside it, then one `SteelBodyLine` a measure (sign, name, what it is read against, where it went, where it is). What is rare is in « … », what the athlete says in « + ».

**A session is drawn as blocks** (`SteelBlocks`, 2026-12-25: `SteelLine`, `SteelEffortLine`, what it replaces in one grey): as wide as it lasts, as high and warm as it asks. The line it was before read as a relief or a pulse.

**A done session is read under four names, on one ground** (`SteelDonePage`, `docs/adr/0110`, `0113`, on mock-ups the athlete chose, 2026-12-30): « Ressenti », « Détails de la séance », « Cœur », « Muscles » (`SteelDoneGroup`, tested); a lift shows its muscles before its heart, and only the details change with the sport. The course stays under the bar (`SteelDoneHero`). No box, no line between two parts, no second ground, all three refused (2026-12-31): the gap parts them (`SteelSessionPart`, `SteelSessionSection`: 40 between parts, 60 between sections), and sizes give the depth (`SteelLead`: a section of measures opens on its answer, large). How it felt stands in the head, without a title. One question a part, its name in slate, no sign; a figure over its name, its unit beside it (`SteelDoneFigure`). The zones' five colours are for the zones alone. A new part is a `SteelDonePart`, placed in its group; `has` says when it has nothing to show. What is worked out is said to be (« Répartition estimée »). The effort stands beside its zones, never under the plan's ring; the zones go from easiest to hardest; the score opens `SteelMatchPage`, the goal its own page; the muscles are the scan, front and back. The coach's part alone wears a sign and « En parler » (the athlete, 2026-12-30). **A page redone whole is shown on mock-ups before it is coded, and seen before it is pushed** (the athlete, 2026-12-30). Sessions are read ahead (`SteelRecordings.prepare`: any new list of sessions calls it for its rows); a wait that lasts shows the system's wheel, never shapes on a loop.

**A session to come is read in the same parts** (`SteelPlannedPage`, `SteelPlannedCards.swift`, `docs/adr/0112`, agreed on mock-ups 2026-12-31): the done session's head, then « La séance », « Te préparer », « Muscles », « Pour te situer », « Cette séance prépare ». A brick has them too, to come (`SteelBrickPage`, a part a sport) and done (`SteelBrickDonePage`, whose faces ask a third thing: the transitions).

**Two things on one line stack at the largest text sizes** (`SteelBeside`). A `minimumScaleFactor` in a list's column is not the way: rows came out in different sizes (2026-12-31). A page pushed over another is built once, as it opens: one whose data may still be coming reads its store in its own body (`SteelLive`).

**On Semaine every row has one size** and a touch on the rail opens the session: a row made larger broke its title over two lines.

**The body's posters slide** (`SteelSharePage`, `SteelPosterCard`), dark whatever the phone's look, sent as a picture only. The figure in one is drawn by `SteelHumanMesh.picture`: a GPU layer does not show in an `ImageRenderer`.

**What is felt is answered with a face** (`SteelFaceRule`, `GlassFaces`): the rule's own gesture, its marks turned into faces, nothing answered until it is touched. What is measured stays on `SteelRule`, which slides mark by mark when a value is set from elsewhere (a glass of water).

**The muscles are on a real body in three dimensions** (`SteelHuman`, `docs/adr/0091`), a man's or a woman's after the profile, turned, pinched and touched. Every muscle read is coloured, green when fresh to red when spent (`SteelFreshness`), as the athlete asked: the one personal value with such colours. The blocky rig stays for movements and for touching a sore place only.

**No page of the first design is opened from here** (2026-12-28). A session a link names is looked for in the plan, its own week read if need be (`followPlanned`); the zone asked about the morning after is `SteelMorningCheckPage`; a session is changed whole in `SteelWholeSessionPage`. What nobody sees is part of the page too: the season gives the sessions done to the widgets and the iPhone's search (`SteelSeasonStore.share`), and a session's page tells Siri what is on screen (`sharpitOnscreenEntity`).

**What the plan asks stands on Semaine, one question at a time** (`SteelPlanNews`, 2026-12-28): a trip it does not fit, else the week written ahead, else a test; Jour asks the same once the morning is said. A week the coach finished while the app was closed is picked up by `PlanGenerationStore.resume()`, at each return and on its page.

**The mood belongs to the morning, not to the journal**: its word opens `SteelMorningPage` for that day. A link opens on today, whatever day was left open (`settle(_:on:)`). A read that failed is never shown as « nothing », and nothing is written over what was not read.

**Nothing the shipped app could do is lost.** What is always possible sits in the « … » of the bar (Semaine: adjust, fill, review, trips), what is rare behind a long press or a word. A page redrawn keeps every action it had.

**Jour and Semaine.**

- **What is said is read apart from what is drawn.** `SteelDayReading`, `SteelWeekReading` and `SteelSessionReading` are pure and tested. The day's sentence comes from the day's own data for the hour under the finger; a session whose hour has passed is asked about, never assumed done. A shape not known is not drawn.
- **The ring covers the day the athlete lives**, from this morning's wake-up to tonight's bedtime. Ring and rail are one shader (`Track/`), whose source is a string compiled at launch: a `.metal` file would ask every Mac and CI for a toolchain Xcode no longer ships. It is drawn from `layoutSubviews` only, once its size is known: drawn as its values changed too, it stayed stretched after an iPad turned or opened its sidebar (the athlete's recording, 2026-12-29).
- **A page seen once never waits again** (`docs/adr/0102`): a store that asks the server is loaded through `SharpitLastAnswer.load(store) { … }`, a value a page reads by itself through `recalled` then `keeping`. Its `load` must take a `CancellationError` as nothing, and leave what is shown when a read fails.
- **A read never sends Jour back to loading**: two reads crossing left it waiting for good.
- **A session keeps one sign, planned or done** (`SteelSessionTile`, the athlete, 2026-12-29): a check beside it once done, its length at the end of the row, and how it went in words (« Comme prévu »). How close to the plan it was only colours that check, green or gold: a ring, then « 100 % », were refused in a list (the athlete, 2026-12-29); the figure is on the session's page. No « Fait » and « À venir » headings, no tile that changes.
- **Jour ends on the battery** (`SteelBatteryPart`), then the steps and the stress, each with its sign. The watch's own is « Body Battery »; computed by the server from the heart it is « Énergie », and says so (SHARPIT ADR-244, 246). A finger slid along the curve reads any moment (`SteelReadingPan`), a touch reads one for two seconds. The level is a large figure over its curve, never « sur 100 »; a large battery, then a small ring, were refused (the athlete, 2026-12-29). **Rings are rare**: on Jour the day and its four gauges, elsewhere what a page is about (`SteelScoreRing`: the recovery’s page, a session’s own score), never a row of a list. The figure and its hour follow the finger. The section opens nothing: leading to the effort, it was not understood (the athlete, 2026-12-29). What is added to Jour goes under what stands there.
- **A trip over stays on its week** (`CoachMemoryStore.pastTrips`, SHARPIT ADR-245), apart from the entries: the coach and the plan never read it.
- **A trip is a thin strand under the rail, its plane at today** (`SteelTripLine`); trips that share days run side by side under one plane (`SteelJourney`), always on one line. A bar carrying its name was refused (2026-12-26). The same place told twice is one trip.
- **The weekly review is read ahead by the shell** and kept: opening it shows it at once and reads it again behind.
- **An offer is refused or accepted on its own row** (`SteelWeekOffer`, over `PlanAdjustmentStore`); a change with no row on screen is listed under them, so nothing is applied unseen.
- `-SharpitSteelDemo day|week|rest|sick|empty|offline|proposal|done` shows the pages without an account; `adjusting|adjusted|filling|writing|filled` the coach's work on the plan, `linking` the race a session was run for, `crossed` two trips over the same days.

**The session (lot 2, 2026-12-23).** `Session/` holds what is to come (planned, its steps, a brick, the link, before and after, adding one), `Done/` what was done (run, ride, swim, hike, the whole map).

- **Nothing leaves before « Garder »**: `SteelSessionEdit` holds the change over the shipped `PlannedSessionDraft`; the server's advice and reasons (`told`) stay on screen while it goes there and back. A step carries a `block` only when the prescription can be rewritten; without one its length is not offered.
- **A session of metres is drawn from its own time** (`SteelLegReading`); a step without a known length draws no line. A set's short stretches are drawn at least a minute wide: `shape` is what is drawn, `stretches` what is counted.
- **Every line of a recording has the same 241 points** (`SteelMeasure`), shared by the route, the trace and the finger. The heart and the power are read on the athlete's own zones, on the scale a session is planned on, so what was done stands over what was asked.
- **On a page, the map** is Apple's own picture, muted, light and dark (`SteelGrounds`), kept on the disk beside the sessions, the route drawn over it, coloured by the zones; opened whole (`SteelMapPage`), it is a live map.
- **« Dans la cible »** is the time held in the main step's band (`SteelComparison.band`), read from the server's words. Nothing splits a recording into its planned steps: the watch sends no laps.
- **« C’était facile »** is the effort (RPE 2, 4, 6, 8 or 9), not the feeling the shipped page also asks.
- **« Tu cours où ? »** only shows or hides the forecast and is kept on the iPhone: the server has no such field.
- **A session done wears the sport the watch named** (`SteelSport`, SHARPIT ADR-224): name, sign and family, the family saying which figures count (a match its top speed and its time running fast, yoga its lowest pulse; never a pace on a pitch). For display only: `V1ActivityType` is still what the plan, the load and the filters read. A sport Garmin adds is one line there; without it the type's own face shows. `isLift`, not the type, says a session has weights: yoga and HIIT are filed as strength.
- Demos: `session|brick` to come, `ran|rode|swam|hiked|played` done.

**Strength (lot 3, 2026-12-23).** `Strength/` holds the exercises of a session and what was lifted; doing it is the shipped session's. A strength session to come is still `SteelPlannedPage`, with `SteelLiftPlan`, its exercises in the order they are done, each opening its own page, where the line and the steps stand; done, it is `SteelDonePage` with `SteelLiftLines`. Every session, planned or done, shows its muscles as `SteelMusclesCard` (ADR 0097, 0110).

- **Live figures are drawn by `RealityRenderer` on a layer of ours** (`SteelFigureSurface`, `docs/adr/0086`): `RealityView` left every second scene blank when one page followed another. Only the last figure shown plays (`SteelFigureStage`).
- **Only a session filed as strength has its exercises changed**: the server refuses them on any other sport, a mobility session included.
- What works takes a zone's colour on the shipped mannequin (`SteelMill`, `SteelMuscles`: the catalog's target, corrected where it files a movement under a muscle that only helps).
- Demos: `lift|mobility` from the plan, `lifted|exercise|progress|muscles|picker|note|lifts|adding` one page, `figures`.

**The season (lot 4, 2026-12-23).** `Season/` holds the third time (`SteelSeasonPage`: the year running down the page) and what opens from it: a phase of the plan, a goal, a goal to write, every session, the records. The weekly review (`SteelReviewPage`) opens from Semaine. A triathlon done is `SteelDonePage` with `SteelRacedLegs`; a brick done is `SteelBrickDonePage`.

- **The season runs down the page** (`SteelYearLine`, over `SteelYear` and `SteelSeasonWeeks`): the vertical line is the athlete's own choice, a horizontal chart was refused (2026-12-24). It begins before today, at the plan's start, eight weeks back or the last race run: above today what was really done, full, the plan dotted behind it; under today what is asked. A session the watch gave no load for is counted from its effort, on the server's own scale.
- **Not drawn, because the server does not say it**: what each leg of a race could still gain, a leg's heart against the usual one, and a week's longest ride and run in a phase to come. The mock-ups showed all three.
- **A figure goal is sent with its starting mark** (`startValue`): without it, a time to beat reads as already reached.
- `GoalStore`, `RecordsStore`, `WeeklyReviewStore` and `BrickEvaluationStore` are the shipped ones; `SteelSeasonStore` adds the plan.
- Demos: `season`, then one page each: `phase|race|awaited|goal|number|all|records|power|review`; `raced` a triathlon done, `chained` a week with a brick done.

**The body (lot 5, 2026-12-23).** `Body/` holds the page behind the bar's knot (`SteelBodyPage`) and what opens from it: sleep, recovery, effort, muscles, sore areas, one marker over time, the age of the body, blood tests, sharing. A measure of Jour opens its page without passing by the body. 

- **`SteelBodyStore` reads through the shipped stores** (`SanteStore`, `CorpsStore`, `MuscleFreshnessStore`, `SensitiveZonesStore`, `BloodTestsStore`) and Jour's own `SteelDayStore`; its clients come in one `SteelBodyServices`, which the demo replaces whole.
- **Sleep, recovery and effort share one frame** (`SteelBodyFrame`, approved on mock-ups 2026-12-26): the answer large, what explains it without a touch (`SteelCause`), what to do, the time behind last. The night is `SteelNightStair`: a stage's name and time stand on its own line.
- **Sommeil opens on the stages, the heart under them** (`docs/adr/0115`, mock-up chosen 2027-01-01), then tonight, each measure against the athlete's usual (`SteelSleepTrend`) and what weighs on sleep, in minutes (`SteelSleepWeights`). Orange there says unusual, never bad. The ranges and the effects are the server's `reading` (SHARPIT ADR-254).
- **Eight lines of one size say nothing of what matters** (the athlete, 2027-01-01): what is out of the ordinary stands large with what it means in plain words (`SteelSleepStandout`), the rest small on its rule (`SteelSleepGauge`). A figure nobody explains is not worth its place.
- **A graph's length is chosen over it, and read with a breath** (`SharpitHaptics.point`, a notch is for what is set), sideways only (`SteelReadingPan`): a finger going down from it scrolls the page.
- **A word's panel is two lines and three figures at most**; one that is longer than the screen slides (`SteelPanelRoom`), never cut. Settings at the foot of a page are a sentence with its glass words, not a list.
- **Depth is light, never a box** (`SteelLight.swift`, `docs/adr/0117`, chosen by the athlete over raised panels, 2027-01-01): a sky behind the head (`SteelDayLeaf(sky:)`), blocks lit from above whose hue spills (`fillLit`, `SteelLitCanvas`). Sommeil only for now; another page takes it with its own ink.
- **No part of a page comes after the others** (the athlete, 2027-01-01): what a day's page shows is known whole before the finger reaches it. The nights come a month at a time (`SteelDayStore.nights`, `docs/adr/0116`); `SteelNightsTests` counts the calls.
- **A panel opens on the side with room** (`SteelRoom`), and the glass is on what changes, never on the words around it (the athlete, 2026-12-26).
- **A blood marker touched is explained** (`SteelBloodMarkerPage`, over `BloodMarkerGuide.json`): the lab's range first, then the ABIM's. A marker added goes to the server's catalog first.
- **A curve only covers what the server keeps**: a year of heart and scale, a month of nights, eight weeks of load, nothing for meals. Only the heart is offered over six weeks or six months.
- **« D’habitude » is the athlete's own past** (`SteelUsual`), never a norm: under five values there is no rule, the figure stands alone. A norm's own words stay in the note.
- **The night's course comes from Apple Health**; without it, the shipped estimate is drawn and said to be one.
- **The figure is touched** (`SteelBodySpot`, `SteelFigureLens`): places are kept in the rig's own metres and seen through the camera's lens, so a turned figure still answers. The rig looks along x, so the athlete's left is the side it calls right. `everyPlaceTheServerOffersCanBeTouched` holds all of them.
- Not drawn, because the server does not send it: when a muscle will be fresh, a slope of weight per week, what a pain changes to tonight's session. The mock-ups showed all three.
- Demos: `body`, then `slept|recovered|strained|fresh|sore|hurting|aching|exercising|proposed|checking|weight|pulse|aged|blood|bleeding|shared`.

**The meals and the journal (lot 6, 2026-12-23).** `Food/` holds the day's fuel (`SteelFoodPage`) and what opens from it: a meal, adding (searched, usual, photographed, scanned, told), a portion, the target, the diets, an own food, a recipe. `Journal/` holds the day told in a sentence, what the habits go with, the signals followed, and the morning said whole. Both open from Jour, from the body, and from every link and notification.

- **`SteelFoodStore` is the shipped `FoodLogStore`, `FoodSearchStore`, `OwnFoodsStore`, `SavedMealsStore` and `MealPhotoAllowance`**: writes, offline shelf and photo count are theirs. The totals on screen come from the foods shown; the goal, training counted in, is the server's.
- **What is usual is one touch**: a line's « + » adds the food as it was last eaten and the page stays open, the line itself opens its portion. It must never take more touches than the shipped sheet.
- **A weight slides on the rule, comes from a usual portion, or is typed** (`SteelGramsPanel`). A label's or a lab's figure has no rule: it is typed as printed.
- **A photo leaves the iPhone only through `photoPicking`**, which asks once first, and goes out once: a second try may be a second estimate paid for.
- **Not answered is not « no »** in the journal: a switch never touched stays silent, and « no » is a switch turned on then off. No button answers for the lines left (the athlete's call, 2026-12-26). The analyses only count real answers. The day is told one sentence a line, each word with its sign in its hue.
- A food's picture (`SteelFoodWords.sign`) is read in its name by whole words; a plate when nothing is recognised. Then Apple's model chooses it on the iPhone (`SteelFoodSigns`), from a closed list and only once its suggestions are accepted; the choice is kept, and wiped with the account. The athlete changes a picture by touching it on the food's page, logged or not (`SteelDishButton`): kept on this iPhone by the food's name, so every line of that food follows, and nothing overrules it. The words come next: they are instant and tested. Change the prompt or the list only with `docs/audits/apple-intelligence-evals/dish.swift` run on a Mac.
- **The pictures of a described meal come with the words** (`SteelMealGlimpse`, 2026-12-27): the iPhone reads the foods in the sentence at every letter; the server's read ahead only adds what it did not know. A food said by its plain name (« Poireau, bouilli ») keeps the picture of its word, whatever a model read (`plainSign`).
- **A search waits on its own rows, blank (`SteelFoodWait`), never on a sentence.** A signal's sign is cut in the steel (`SteelSignals`, tested: every one has its own).
- An own food's fibre, sugar, salt and saturated fat stand behind « Plus de détails »; one left untouched is sent back as it was.
- `SteelColor.prompt` colours every empty field: a prompt draws `.primary` as its own pale grey.
- Not drawn, because the server does not send it: reading a food's label by the camera, a target that goes down toward a weight.
- Demos: `fuel|meal|dish|serving|told|scan|aiming|diet|crafted|cooking`, `journal|effects|signals|morning`.

**Garmin is named beside what its watch measured** (`SteelCredit`, `V1ActivityDetail.credit`, 2026-12-29), as its API Brand Guidelines ask: in plain slate under or beside the title, never in a footnote nor behind a fold, on shared posters too. On Jour, which has no title to stand beside, it says « Source : Garmin » in the corner under the ring: the name alone, on a line under the gauges, was not understood and pushed the session away (the athlete, 2026-12-31). A session names the device under its date, each line behind its sign (« Garmin Forerunner 955 », sent by the server), or « Garmin » when it is not known; the nights, the recovery and the effort do while Garmin comes first in the athlete's sources. A new page of such measures takes a credit.

**Today's change of plan is one decision, asked once** (`docs/adr/0108`, SHARPIT ADR-249; the athlete, 2026-12-29: Jour, its page and the coach's mark all asked the same thing). Jour asks under the coach's mark; the coach comes over Jour (`SteelDecisionSheet`), with its own thread; its tab shows the same card (`SteelDecisionCard`) while it waits, then what was decided, with « Modifier ». It is never counted in the bar's mark, never asked once the session's hour has come (`SteelDayOffer.isOpen`), and an answer can be changed or taken back. The finger only stops on lengths the server worked out whole (`SteelMorningChoice`): the app never scales a session. It says why first (`SteelMorningCause`): what decided (the recovery, the night, the fatigue, what was done beside the plan), then only the figure out of its range, in a sentence; three glass figures that opened a drawer, two of them fine, explained nothing. What a length changes stands under the drawing. The coach moves the card (`tool-setMorningLength`) and never writes it. The lock screen's buttons name no length nor direction.

**What the coach keeps** (`SteelMemoryPage`, 2026-12-25) opens on how much it knows and on a field to tell it more, then the athlete's words in a few lines, their body, the days apart, their habits, when it writes, and an example of what was never told; what is over folds away. A held row is corrected or forgotten. Its sign is the brain everywhere.

**Jour's bar holds the journal and the state, no menu**; « comment ? » opens the whole morning page at once. **On « Toi » a setting is a row** (name, what is chosen, the others behind it), never a sentence: « Je te parle avec les sigles » was not understood.

**Récupération and Effort (2027-01-01, `docs/adr/0118`).** Read as Sommeil is: a sky, what is out of the ordinary large, the rest small, the past under one span.

- **A page of the day takes its days from `SteelMonths`** (`SteelDayStore.nightly`, `bodily`): one answer a month, kept on the iPhone. Turning a day asks for nothing; no part comes after another. The client is found by a cast: a new protocol must be declared on `SharpitClient` and held by `SteelNightsTests`.
- **Only the harmful side holds the recovery back** (`SteelRecoveryWords.holdsBack`).
- **A day still running is never held against whole ones**: « jusqu’ici ».
- Demos: `recovered`, `strained`.

**The coach (lot 7, 2026-12-23).** `Coach/` holds the conversation (`SteelCoachPage`), the past ones, what the coach keeps, the messages it sends when asked, and the days away (`SteelTripsPage`, from Semaine). It opens from the bar's bubble, from every « Coach » button and from links and notifications.

- **`SteelCoachStore` lives in the shell**, over the shipped `CoachStore`, `CoachHistoryStore`, `CoachSubjectsStore`, `CoachMemoryStore` and `CoachCheckInsStore`: closing the page never cuts an answer. The stream, the proposals, the photo and its notice, the quota and the recovery of a cut answer are theirs, and so are the rules in `Features/Coach/CLAUDE.md` that do not speak of looks.
- **An empty thread brings up one thing at most** (`SteelCoachReading.opening`): a pain gone down in the last two weeks, a short night before a session, today's session; else « Dis-moi tout. ». A line under it is a whole question and leaves at the touch; what the thread lacks to make one up is never invented.
- **The first sentence of an answer is said large when it is short** (`SteelCoachReading.lead`). While it is written nothing shows until its size is known: words must not change size under the eyes.
- **A change to the plan is drawn over the session it replaces**, on the longer one's time (`SteelOverLines`); it needs the session in the weeks read. Deleting is confirmed by the system's own dialog; the other choice names what is kept.
- **A photographed meal is corrected in the thread** and added in one touch, through `FoodLogStore`; the shell puts the meals back on today first.
- **« + » is a system menu**, its sessions read ahead. `SteelChoice` tells two choices of the same name apart by their second line.
- Only the reading of markdown (`SharpitMarkdown`), the fade of a streamed line and the dictation's dots are shared with the shipped page.
- A pain is told to the body, which follows it: the memory lists it and leads there. A note is read by Apple Intelligence only after the shipped consent.
- Not drawn, because the server does not send it: a search inside what was said (titles only), the words of a message to come (only its title is known), a message's hour, a sentence made of the notes.
- Demos: `coach`, then `talked|plated|logged|drawn|cards|asked|answering|barred` a thread, `talks|kept|keeping|leaving|reminding|trips` one page each.

**The first opening, Pro and « Toi » (lot 8, 2026-12-23).** `Start/` holds what stands before the app (`SteelWelcomePage`, `SteelSignInPage`, the first questions, the consents owed again, an account that will not open), `Pro/` what is sold and where the athlete stands with it, `Me/` everything Paramètres held (`SteelMePage`).

- **The welcome is a plan without end that repairs itself** (`SteelWelcomeWeek`, `docs/adr/0096`): a function of the place, dragged and touched; only the days are written.
- **`OnboardingStore` is the shipped one, step for step.** Two of its steps may be one page (`SteelFirstStage`): the goal and its detail (`SteelAimSteps`), who and measures. « Garder la forme » has no detail step: the kind is only left standing on `.goal`.
- **An age is said on the rule and kept as a birth date** in the middle of that year (`SteelAge`); the exact day is given in « Toi ». A height or a weight not touched stays pale and is not sent.
- **What is agreed to is worded as shipped**, letter for letter: consents, the medical disclaimer, the renewal terms beside the button (App Review 3.1.2), what an assistant will read before its address is copied (5.1.2). Apple's and Google's buttons are drawn by their owners.
- **The price written large is the one that renews**; the first month's price is its note. Prices only come from StoreKit.
- **`SteelMeStore.slide` shows a value as it moves and sends it once it rests**; `settle()` sends what waits, and every page that slides calls it on leaving.
- **« Tes disponibilités » is the week, a line a day** (`SteelFreePage`), each opening its day: its slots pulled on one line from 6 to 22 h (`SteelSlotEditor`), added by touching where it is empty, up to four. In the list a day keeps one line: two slots read « à midi et le soir », never two hours stacked. **A week whose days were never named is open every day** (`openWeekdays`), as the server reads it: read as no day at all, the athlete's own slots vanished.
- **A card or a row never shows what the page behind it does not hold**: the sports stand on « Tes sports et ton matériel », not on the profile's card.
- **`SteelLinks` links and unlinks for the first questions and « Tes sources »** alike. A provider whose permission ran out reads « À relier », not linked.
- **The sources are a grid of tiles** (`SteelLinkGrid`, the athlete's call, 2026-12-29), never a list with switches; **a tile opens one sheet** (`SteelLinkSheet`, `docs/adr/0105`): what is asked, the step under way, linked or refused, « Déconnecter » once linked. `SteelLinks.stage` only follows what is really waited on, never a timer, and a promise (`SteelLinkWords`) is checked against the scopes the server asks for. Before iOS's own window it has one button and no « Fermer » (HIG, Privacy, pre-alert screens). Demos: `joinable|joining|joined|unjoined|tied`, with `-SharpitSteelSource strava|google|appleHealth…`.
- **Who comes first is a page of its own** (`SteelSourceOrderPage`, `docs/adr/0106`, the athlete's call, 2026-12-29): one list per kind of data two linked sources feed, put in order by its handles, « Non lues » under a line that shows while a row is held. Saved as the row is dropped. Strava first reads « Fait foi si elle arrive d’abord »: the server never lets it replace a watch's measure. Demo: `ranked`.
- **« Tes objectifs » and « Tes aliments » are pages of « Toi »** (`SteelGoalsPage`, `SteelOwnFoodsPage`, `docs/adr/0107`, the athlete's call, 2026-12-29), not ways into Saison or the food search. A race is dragged from one level to another (`SteelGoalBoard`); in a level its day decides. A food made there goes in no meal. A link or a notification about goals still opens Saison. Demos: `aims|larder`.
- **A row that opens a page may end with a point** (`SteelItem(opens:)`, `SteelPoint`): on « Toi », the ones the athlete named, those with no drawing at their end.
- **Rows put in order by a finger are `SteelDragColumn`**, the exercises, the goals as the sources: never a second drag of our own.
- **A ring of the four measures is full once its goal is reached** (nothing under the figure: the athlete took it off; VoiceOver says the goal) (`SteelGauge.filled`, 2026-12-24): the night against the sleep aimed at, recovery is the morning's score out of 100, the meals against the day's calories, the effort full from the lowest advised. It used to show the place within the usual range: 7 h 09 slept filled a quarter, and recovery stayed empty for want of a usual heart range.
- **What is turned off in « Ce que tu suis » leaves the steel pages too** (`[SteelGauge].followed`, the body's Journal door). Santé and Régularité only govern their widgets here.
- A rule may name its steps (`SteelRuleScale.Unit.named`), read a clock or a pace.
- Demos: `welcome|signin|coded|secret`, `asking` (walks through) `|level|aim|you|days|spared|agreed|linked|written`, `consent|stopped`, `offer|standing`, `me`, then `profile|thresholds|tested|kit|free|sources|notices|followed|mine|opinion`.

Haptics go through `SharpitHaptics`, a notch under the finger only: `sensoryFeedback` froze the first touch for seconds.

**Looking at it.** `-SharpitSteelGallery YES`, or « Les pièces du nouveau design » in « Toi ».

**A page says its width** (`docs/adr/0104`): `steelColumn(.wide)` with its content in `SteelSides` stands in two halves on an iPad, `.reading` is one column of 640 pt, the bare `steelColumn()` keeps an iPhone's (forms, docks). A new main page has two halves: looked at on an iPad before it is called done.
