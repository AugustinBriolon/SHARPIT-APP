# Steel

The new design, built beside the Clinique screens (`docs/adr/0085`). Loaded when working here. Repo-wide rules live in the root `CLAUDE.md`; its « Design system » section describes Clinique and does not apply here.

**No bridge.** A steel page uses only what is in this directory, over the existing stores and clients. No Clinique screen uses a steel component. Unreleased: reached in Debug builds only.

**The rules the athlete set (2026-12-22 and 23).**

- **Engraved is read, glass is touched.** Steel carries what is known; a sentence is answered by its one glass word (`GlassWord`).
- **`SteelTemperedButtonStyle` commits the body or the plan**: one a screen at most, often none. Everything else is `SteelColdButtonStyle`.
- **A number is never picked from a list**: its glass word opens a `SteelRule`.
- **Every menu is the system's** (`SteelMenu`, `GlassMenu`, `SteelMore`), and what a menu cannot hold is its popover (`steelPopover`, `steelRule`): the panels drawn by hand were slow under the finger (the athlete, 2026-12-23).
- **A personal value is never coloured as good or bad**: rails fill in `SteelColor.fill`, whatever the value.
- **Engravings** (`SteelEngraving`) stand at the head of a line. Colour means on, done or a sport; bare metal means off or a plain door. A table of numbers has none. Provider logos are the owners' official files, plain, never engraved.
- **Switches** are metal in both states (`.toggleStyle(.steel)`), never a tint.
- **No container, no coloured bar in the margin of a row, 24 pt at the sides**, one place of colour a page.
- **A chart is filled downwards and fades.**
- **A page opens from what was touched**, never pushed from the right. An animation is caused by the finger or understood at once; Reduce Motion always has its still version.
- **Never sculpt or draw a human body.**

**Building blocks.** A page ends on `.steelPage()`, which lays it on `SteelPlate` and undoes the root's rounded font. Type is Geist through `SteelType` and `SteelSentence`, which follow the athlete's text size. `SteelTrack` is a milled length holding amounts, `SteelSlider` a value set by a knob on it, `SteelBall` and `SteelKnob` the turned balls, `SteelKnot` the brand's mark, whose trace runs once.

**Jour and Semaine (lot 1, 2026-12-23).** `SteelShell` replaces the tab bar when Paramètres → « Nouveau design » is on (`SteelPreview`, Debug only, on at first; `-sharpit.steelPreview NO` for the shipped look); `RootView` keeps everything under it. Pages never open each other: they hand a `SteelOpening` to the shell, which shows the steel page or, until its lot, the shipped one. A link or a notification still speaks in `ShellTab`s; the shell follows them.

- **What is said is read apart from what is drawn.** `SteelDayReading`, `SteelWeekReading` and `SteelSessionReading` are pure and tested. The day's sentence comes from the day's own data for the hour under the finger; a session whose hour has passed is asked about, never assumed done. A shape not known is not drawn.
- **The ring covers the day the athlete lives**, from this morning's wake-up to tonight's bedtime.
- **The track** (`Track/`) is one shader from ring to rail. Its source is a string compiled at launch: a `.metal` file would ask every Mac and CI for a toolchain Xcode no longer ships. `SteelFold` moves one number on the display's clock while SwiftUI sleeps; at rest each page draws its own track, in flight the stage draws the only one and carries the balls.
- **A read never sends Jour back to loading**: two reads crossing left it waiting for good.
- **An offer is refused or accepted on its own row** (`SteelWeekOffer`, over `PlanAdjustmentStore`); a change with no row on screen is listed under them, so nothing is applied unseen.
- `-SharpitSteelDemo day|week|rest|sick|empty|offline|proposal|done` shows the pages without an account.

**The session (lot 2, 2026-12-23).** `Session/` holds what is to come (planned, its steps, a brick, the link, before and after, adding one), `Done/` what was done (run, ride, swim, hike, the whole map).

- **A session is not presented, it grows** (`Shell/SteelFlight`). A row says where its pieces stand (`steelHome`), the page takes them (`steelLands`, `SteelGrowth`, `SteelRise`) and gives them back on closing. **Only what is drawn the same on both flies** — the sport's sign, the name, the day, the line: a length that became a button, or a sign that turned to metal, jumped as it landed. A piece taken is hidden on its row at once, or it is seen twice. Pages opened *from* a session (steps, map, link) use the system's zoom and `SteelLeaf`.
- **Nothing leaves before « Garder »**: `SteelSessionEdit` holds the change over the shipped `PlannedSessionDraft`; the server's advice and reasons (`told`) stay on screen while it goes there and back. A step carries a `block` only when the prescription can be rewritten; without one its length is not offered.
- **A session of metres is drawn from its own time** (`SteelLegReading`); a step without a known length draws no line. A set's short stretches are drawn at least a minute wide: `shape` is what is drawn, `stretches` what is counted.
- **Every line of a recording has the same 241 points** (`SteelMeasure`), shared by the route, the trace and the finger. The heart and the power are read on the athlete's own zones, on the scale a session is planned on, so what was done stands over what was asked.
- **« Dans la cible »** is the time held in the main step's band (`SteelComparison.band`), read from the server's words. Nothing splits a recording into its planned steps: the watch sends no laps.
- **The map** (`SteelEngraver`) is Apple's, asked in dark, cut by its light: the ground is left whole, streets are dug, names are masked. Kept in memory only. Whether Apple's terms allow it is still to be checked before release.
- **« C’était facile »** is the effort (RPE 2, 4, 6, 8 or 9), not the feeling the shipped page also asks.
- **« Tu cours où ? »** only shows or hides the forecast and is kept on the iPhone: the server has no such field.
- Demos: `session|brick` to come, `ran|rode|swam|hiked` done.

**Strength (lot 3, 2026-12-23).** `Strength/` holds the exercises of a session, the session being done, and what was lifted. A strength session to come is still `SteelPlannedPage`, with `SteelLiftPlan`, its exercises in the order they are done, each opening its own page, where the line and the steps stand; done, it is `SteelDonePage` with `SteelWorkedBody` and `SteelLiftLines`.

- **The figure is the shipped mannequin in another metal** (`MannequinPalette`, `SteelMill`): never a body of our own. What works is tempered (`SteelMuscles`: the catalog's target, corrected where it files a movement under a muscle that only helps).
- **Live figures are drawn by `RealityRenderer` on a layer of ours** (`SteelFigureSurface`, `docs/adr/0086`): `RealityView` left every second scene blank when one page followed another. Only the last figure shown plays (`SteelFigureStage`).
- **Lists show pictures taken ahead** (`SteelStill`, `scripts/steel-stills.sh <udid> <app>`, a minute): run it when a movement or the steel changes. They are decoded one at a time: a dozen at once blocked every thread.
- **`SteelWorkout` is the session**: sets, rest, hold, pause, Lock Screen, saving. The pages only show it. `SteelWorkoutHost` mounts it over the app and puts it aside without unmounting; `GuidedWorkoutDock` still keeps it on disk after each set, as the shipped design does.
- **A rest announces what comes next, then the page turns to it.** The way back from a rest leads to the sets while it runs on.
- **A hold stopped short is written as long as it was held**, and does not shorten the sets after it.
- **Only a session filed as strength has its exercises changed**: the server refuses them on any other sport, a mobility session included.
- Demos: `lift|mobility` from the plan, `hosted` a session under way, `sets|pause|hold|ending|lifted|exercise|progress|muscles|order|picker|note|belt|lifts|adding` one page, `figures`, `stills`.

**The season (lot 4, 2026-12-23).** `Season/` holds the third time (`SteelSeasonPage`: the year running down the page) and what opens from it: a phase of the plan, a goal, a goal to write, every session, the records. The weekly review (`SteelReviewPage`) opens from Semaine. A triathlon done is `SteelDonePage` with `SteelRacedLegs`; a brick done is `SteelBrickDonePage`.

- **Three times, one number** (`SteelFold.spring`, 0 to 2). `SteelWay` says how a time is reached: Jour and Semaine share the track, which bends; Saison crosses with either, never two pages read one over the other. `isFlying` is only true while the track is in the air.
- **The year shows what the server planned, nothing else**: past the plan's last week, or without a plan, the line rests (`SteelYear.rest`). Two close dates never share a line (`SteelYear.places`): the name moves, its lead shows its true date.
- **From Saison, pages grow by the system's zoom** (`matchedTransitionSource`), and a session done opens over them with `steelDone`: `SteelFlight` stays Jour's and Semaine's. A page in a cover must be given its own flight (`SteelDoneCover`), or its title's sign stays hidden.
- **Not drawn, because the server does not say it**: what each leg of a race could still gain, a leg's heart against the usual one, and a week's longest ride and run in a phase to come. The mock-ups showed all three.
- **A figure goal is sent with its starting mark** (`startValue`): without it, a time to beat reads as already reached.
- `GoalStore`, `RecordsStore`, `WeeklyReviewStore` and `BrickEvaluationStore` are the shipped ones; `SteelSeasonStore` adds the plan.
- Demos: `season`, then one page each: `phase|race|awaited|goal|number|all|records|power|review`; `raced` a triathlon done, `chained` a week with a brick done.

**The body (lot 5, 2026-12-23).** `Body/` holds the page behind the bar's knot (`SteelBodyPage`) and what opens from it: sleep, recovery, effort, muscles, sore areas, one marker over time, the age of the body, blood tests, sharing. A measure of Jour opens its page without passing by the body. 

- **`SteelBodyStore` reads through the shipped stores** (`SanteStore`, `CorpsStore`, `MuscleFreshnessStore`, `SensitiveZonesStore`, `BloodTestsStore`) and Jour's own `SteelDayStore`; its clients come in one `SteelBodyServices`, which the demo replaces whole.
- **A curve only covers what the server keeps**: a year of heart and scale, a month of nights, eight weeks of load, nothing for meals. Only the heart is offered over six weeks or six months.
- **« D’habitude » is the athlete's own past** (`SteelUsual`), never a norm: under five values there is no rule, the figure stands alone. A norm's own words stay in the note.
- **The night's course comes from Apple Health**; without it, the shipped estimate is drawn and said to be one.
- **The figure is touched** (`SteelBodySpot`, `SteelFigureLens`): places are kept in the rig's own metres and seen through the camera's lens, so a turned figure still answers. The rig looks along x, so the athlete's left is the side it calls right. `everyPlaceTheServerOffersCanBeTouched` holds all of them.
- **A sore place is an inlay in the metal**: a ring round a joint or a limb, a patch level with the trunk. A ball laid on it stuck out of the body.
- **A page over the steel leaves before another comes** (`SteelShell.leave`): the settings, the coach and the journal asked from the body open once it has closed.
- Not drawn, because the server does not send it: when a muscle will be fresh, a slope of weight per week, what a pain changes to tonight's session. The mock-ups showed all three.
- Demos: `body`, then `slept|recovered|strained|fresh|sore|hurting|aching|checking|weight|pulse|aged|blood|bleeding|shared`.

**The meals and the journal (lot 6, 2026-12-23).** `Food/` holds the day's fuel (`SteelFoodPage`) and what opens from it: a meal, adding (searched, usual, photographed, scanned, told), a portion, the target, the diets, an own food, a recipe. `Journal/` holds the day told in a sentence, what the habits go with, the signals followed, and the morning said whole. Both open from Jour, from the body, and from every link and notification.

- **`SteelFoodStore` is the shipped `FoodLogStore`, `FoodSearchStore`, `OwnFoodsStore`, `SavedMealsStore` and `MealPhotoAllowance`**: writes, offline shelf and photo count are theirs. The totals on screen come from the foods shown; the goal, training counted in, is the server's.
- **What is usual is one touch**: a line's « + » adds the food as it was last eaten and the page stays open, the line itself opens its portion. It must never take more touches than the shipped sheet.
- **A weight slides on the rule, comes from a usual portion, or is typed** (`SteelGramsPanel`). A label's or a lab's figure has no rule: it is typed as printed.
- **A photo leaves the iPhone only through `photoPicking`**, which asks once first, and goes out once: a second try may be a second estimate paid for.
- **Not answered is not « no »** in the journal: a switch never touched stays silent, « Le reste, non » answers what is left in one touch. The analyses only count real answers.
- A food's picture (`SteelFoodWords.sign`) is read in its name by whole words; a plate when nothing is recognised. A signal's sign is cut in the steel (`SteelSignals`, tested: every one has its own).
- What an own food holds and this page does not show (fibre, sugar, salt) is sent back as it was.
- `SteelColor.prompt` colours every empty field: a prompt draws `.primary` as its own pale grey.
- Not drawn, because the server does not send it: reading a food's label by the camera, a target that goes down toward a weight.
- Demos: `fuel|meal|dish|serving|told|scan|aiming|diet|crafted|cooking`, `journal|effects|signals|morning`.

**The coach (lot 7, 2026-12-23).** `Coach/` holds the conversation (`SteelCoachPage`), the past ones, what the coach keeps, the messages it sends when asked, and the days away (`SteelTripsPage`, from Semaine). It opens from the bar's bubble, from every « Coach » button and from links and notifications.

- **`SteelCoachStore` lives in the shell**, over the shipped `CoachStore`, `CoachHistoryStore`, `CoachSubjectsStore`, `CoachMemoryStore` and `CoachCheckInsStore`: closing the page never cuts an answer. The stream, the proposals, the photo and its notice, the quota and the recovery of a cut answer are theirs, and so are the rules in `Features/Coach/CLAUDE.md` that do not speak of looks.
- **An empty thread brings up one thing at most** (`SteelCoachReading.opening`): a pain gone down in the last two weeks, a short night before a session, today's session; else « Dis-moi tout. ». A line under it is a whole question and leaves at the touch; what the thread lacks to make one up is never invented.
- **The first sentence of an answer is said large when it is short** (`SteelCoachReading.lead`). While it is written nothing shows until its size is known: words must not change size under the eyes.
- **A change to the plan is drawn over the session it replaces**, on the longer one's time (`SteelOverLines`); it needs the session in the weeks read. Deleting is confirmed by the system's own dialog; the other choice names what is kept.
- **A photographed meal is corrected in the thread** and added in one touch, through `FoodLogStore`; the shell puts the meals back on today first.
- **« + » is a system menu**, its sessions read ahead. `SteelChoice` tells two choices of the same name apart by their second line.
- **The thread is masked under its head**: blurred only, large words still crossed the conversation's name.
- Only the reading of markdown (`SharpitMarkdown`), the fade of a streamed line and the dictation's dots are shared with the shipped page.
- A pain is told to the body, which follows it: the memory lists it and leads there. A note is read by Apple Intelligence only after the shipped consent.
- Not drawn, because the server does not send it: a search inside what was said (titles only), the words of a message to come (only its title is known), a message's hour, a sentence made of the notes.
- Demos: `coach`, then `talked|plated|logged|drawn|cards|asked|answering|barred` a thread, `talks|kept|keeping|leaving|reminding|trips` one page each.

**The first opening, Pro and « Toi » (lot 8, 2026-12-23).** `Start/` holds what stands before the app (`SteelWelcomePage`, `SteelSignInPage`, the first questions, the consents owed again, an account that will not open), `Pro/` what is sold and where the athlete stands with it, `Me/` everything Paramètres held (`SteelMePage`).

- **`AuthGate` and `AccountGate` show the steel pages when `SteelPreview` is on** (Debug only); the shipped ones stay under them untouched. `SteelSignInFlow` repeats `SharpitAuthDrawer`'s calls until that drawer goes with the Clinique screens: a fix in one goes in both.
- **`OnboardingStore` is the shipped one, step for step.** Two of its steps may be one page (`SteelFirstStage`): the goal and its detail (`SteelAimSteps`), who and measures. « Garder la forme » has no detail step: the kind is only left standing on `.goal`.
- **An age is said on the rule and kept as a birth date** in the middle of that year (`SteelAge`); the exact day is given in « Toi ». A height or a weight not touched stays pale and is not sent.
- **What is agreed to is worded as shipped**, letter for letter: consents, the medical disclaimer, the renewal terms beside the button (App Review 3.1.2), what an assistant will read before its address is copied (5.1.2). Apple's and Google's buttons are drawn by their owners.
- **The price written large is the one that renews**; the first month's price is its note. Prices only come from StoreKit.
- **`SteelMeStore.slide` shows a value as it moves and sends it once it rests**; `settle()` sends what waits, and every page that slides calls it on leaving.
- **The ring of « Tes disponibilités » holds a day's first slot**, from 6 to 22 h; the others are kept, listed under it, and let go one by one.
- **`SteelLinks` links and unlinks for the first questions and « Tes sources »** alike. A provider whose permission ran out reads « Relier », not on.
- **What is turned off in « Ce que tu suis » leaves the steel pages too** (`[SteelGauge].followed`, the body's Journal door). Santé and Régularité only govern their widgets here.
- « Toi » opens over the body, or over the times when a link asks for it: `router.isShowingSettings` is taken by the shell, and `RootView` keeps its sheet for the shipped design.
- A rule may name its steps (`SteelRuleScale.Unit.named`), read a clock or a pace.
- Demos: `welcome|signin|coded|secret`, `asking` (walks through) `|level|aim|you|days|spared|agreed|linked|written`, `consent|stopped`, `offer|standing`, `me`, then `profile|thresholds|tested|kit|free|sources|notices|followed|mine|opinion`.

Haptics go through `SharpitHaptics`, a notch under the finger only: `sensoryFeedback` froze the first touch for seconds.

**Looking at it.** `-SharpitSteelGallery YES`, or Paramètres → « Nouveau design » in a Debug build. The pill at the bottom counts the frames the screen waited for; a tap starts it again.
