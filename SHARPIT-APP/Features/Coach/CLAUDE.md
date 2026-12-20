# Coach

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Coach turns and proposals.** A coach turn is kept as the AI SDK's UI-message parts
(`CoachMessage.parts`), rebuilt from the route's stream by `CoachUIMessageAssembler` — a port of
the SDK's `processUIMessageStream` — and sent back whole: on the next question, on an approval,
and in the saved thread. Nothing in them is trimmed, because the server replays them: provider
metadata carries the model's thought signatures, and an approval carries the server's
`signature`. A calendar tool (`CoachUIParts.calendarToolTypes`) that stops at
`approval-requested` is a `CoachProposalCard` (Valider / Refuser, a second « Confirmer » for a
deletion); once every proposal of the step has an answer, `CoachStore.respond` sends the turn
back and the server carries out the approved ones and goes on writing in the same message, as
`useChat`'s `sendAutomaticallyWhen` does. A new question refuses the proposals left open
(`dismissingUnresolved`), and an applied change bumps `ShellRouter.calendarRevision` so Plan and
Résumé reload. The wording follows the web's `coach-tool-approval-helpers.tsx`.

**Coach thread.** The thread reads like ChatGPT's: a question sent rises to the top
(`CoachThreadLayout` splits the turn under way, which fills at least the screen) and the answer
unrolls below without moving the view; once it runs past the composer, a small glass arrow takes
the athlete to its end. Plain glass on that arrow: interactive glass on a floating button kept
its taps. A thumb dragging down the thread takes the keyboard with it (`.interactively`, the composer riding on it — `.immediately` dropped it in one frame, 2026-12-19) and a touch on the thread puts it away. An empty thread never moves (no bounce: it dragged the greeting): a touch or a thumb moving down puts the keyboard away. An empty
field turns the send button into the microphone (`CoachDictation`, French, on-device when
possible); the frameworks' callbacks are built in nonisolated functions, since main-actor
closures trap when called on their queues. `-SharpitCoachDemo` scripts two questions on a
streamed answer in Debug builds.

**The wait and the words (the athlete's call, 2026-11-22).** While no words come, one slate line
under the question says what the coach is doing, a band of ink passing over it
(`CoachActivityLine`): « Lecture de tes données » before the server's first chunk, « Réflexion »
once a step is open, the tool being called by its name (« Lecture de ton plan », « Construction de
la séance »), « Analyse » once tools answered, « Application du changement » after an approval.
`CoachActivity.current(parts:)` reads it from the turn's parts — what the stream says, never a
script on a timer — and a line stays 0.65 s at least so quick steps do not flicker. It is gone
once words arrive and leaves no trace in the thread: no « a réfléchi 12 s », no list of steps.
The answer is not typed: `SharpitMarkdownText(isStreaming:)` reveals prose line by line
(`SharpitFadeFrontRenderer`, a `TextRenderer`): a line fades in whole as the stream reaches it and
the words that then join it are simply there — glyph by glyph read as slow (the athlete's call,
2026-11-24); a table, a code block or a list's marker fades in once. Text already there (history)
never fades. Nothing in the composer animates as the page opens (`hasOpened`): a subject
brought from another screen is simply there, and nothing slides or scales.

**Coach quota.** The coach is SharpIt Pro (SHARPIT ADR-097); the coach routes share a token budget
per rolling 24 h (ADR-077: about 62 questions Pro). `CoachStore` reads `/api/v1/coach/quota`
(`CoachQuotaClient`, `V1CoachQuota`) on open and after each answer. Nothing about it sits under the
composer (the athlete's call, 2026-11-30): the bar's « Consommation » gauge carries it
(`CoachUsageBarIcon`) — its needle follows the spend, and from 80 % (`CoachQuotaReadout.lowThreshold`)
a dot in the watch ink, the alert ink once spent. The sheet it opens (`CoachUsageSheet`) reads the
exchanges left big, « sur 62 · 24 h glissantes », a bar of what remains in the coach's hue (watch,
then alert ink as it runs out) and one sentence only when the budget asks something; no tier pill.
`SharpitScreenDemo coach-usage` shows the three states. A Free quota (or a `pro_required` refusal on send) sets `needsPro`, and
`SharpitProTeaser` takes the composer's place. The counts are the web's.

**Coach history.** The server keeps the conversations and the client saves the whole thread
after each answer, as the web does. A turn opened from history keeps its stored JSON
(`CoachMessage.stored`) and goes back as it came, its parts brought up to date. The chat route
reports model and gateway failures *inside* a 200 stream (an `error` event); `CoachChatClient`
turns it into `CoachChatError` and logs the chunk kinds of every answer under the `coach`
category, so a silent answer names its cause.

**Clinique.** The thread is swept (`docs/adr/0035`): one sheet under the coach's wash, secondary
text in slate, a failure or a spent budget in the watch status ink, a destructive answer in the
alert one. The cards a turn carries (proposal, workout, food log, data cards) are the shared
bordered cards. The history, the usage sheet and the memory are not swept.

**Chrome.** « Coach » sits in the bar's row; the clock opens a menu (Conversations, Mémoire,
Consommation) and the pencil starts a new conversation. Neither the athlete's bubble nor the
coach's answer carries a name over it: the side and the bubble say who speaks. The composer is one glass box (see « Composer, second pass »).

**Mémoire du coach, Clinique.** `CoachMemoryView` follows its mock-up (`docs/adr/0035`): how many
things are kept under the title (`CoachMemoryReadout.lead`), kinds as chips with their count, each
entry a line — the athlete's sentence, its kind and when it was kept, « Pèse sur le plan » when it
constrains training — that opens to be corrected, with a cross that erases it; « Dire quelque chose au
coach » floats at the bottom; the athlete's own profile text closes the page.

**Dire quelque chose au coach (the athlete's remark, 2026-11-29).** The button opened on « Blessure »
asking for an end date and « Tu t'entraînes ? » — what nobody knows on the day they get hurt — and a
« Préférence » no one could tell from a « Note ». It now opens on « Que veux-tu dire au coach ? »:
« Une douleur ou une blessure » or « Une info pour le coach » (a preference and a note read the same
to the server's coach, ADR-080: neither narrows the plan, so a new one is a NOTE; an old preference
still opens as itself). An injury asks where, since when, and what it changes — « Je ne sais pas »
first, which leaves the coach to decide (`InjuryEffect`); its return date only behind « Je connais ma
date de reprise », else it stays open (31 Dec 2099, as a note) and reads « Depuis le … ». An open
injury carries « C'est guéri », which ends it today. A note is its sentence, the title optional.

**Questions suivantes.** The questions the coach offers after an answer (`CoachFollowUpsView`) are
lines split by hairlines, a reply glyph in the coach's purple, as the empty thread's ways in — not grey
capsules, which read as tags (the athlete's remark, 2026-11-29). `SharpitScreenDemo coachcards` shows them.

**Cartes de données, Clinique.** A data card in the conversation (`CoachDataCardView`) keeps its
border and opens on a quiet line — what it reads and for which day (`CoachCardCaption`), a pill at
the trailing edge — never a section title or an icon tile. `SharpitScreenDemo coachcards` shows the
three cards from the web's own fixtures. The mock-up's sparkline in a card is not built: the tool
returns the day's figures, not a series.

**Cards the server lays (SHARPIT-WEBAPP ADR-220, 2026-12-20).** The server may open an answer on a
card itself, before the model's first word, as a `data-card` part (`data.schemaVersion`, `data.card`,
`data.markdown`); `CoachDataCard(part:)` reads it like a read tool's output and it becomes a
`.dataCard` segment in stream order, so it sits above the prose and goes back to the server untouched.
Six kinds: the three above plus `nutritionDay` (energy and macros against their goals, a figure
without a goal said alone), `trainingLoad` (Plan's words: forme nette, forme chronique, fatigue
aiguë, the net form's curve or « En calibration ») and `weekAhead` (a line a day, « Repos » on a
free one) — `CoachDataCardPlanViews.swift`. An unknown kind or another `schemaVersion` draws nothing.
The chat request says `"widgets": 1` so the server knows this build draws them. `SharpitScreenDemo
coachcards` shows all six (`-SharpitCoachCard nutritionDay|trainingLoad|weekAhead` for one alone);
`-SharpitCoachDemo -SharpitCoachLaidCards` plays them in a thread.

**Cards, audit (2026-11-15).** A data card is drawn only when the coach calls one of the three
read tools; the server's prompt left that optional, so answers came without cards. The web's prompt
now asks for the tool first (SHARPIT `coach-system-prompt.ts`, « Cartes de données ») — effective
once the web is deployed. « Consommation » and « Historique » are titled sheets with their cross
(`CliniqueSheetTitle`, `cliniqueSheetCross`): the budget read big over a thin bar and two lines;
conversations as hairline rows, the open one tagged « Ouverte ».

**Data cards, light (2026-11-15).** `CoachDataCardView` is a white card inside a hairline that rises
and fades in as it arrives (a fade alone under Reduce Motion). Scores: a thin bar per score in its
hue, filling on arrival. Effort target: the window read big over its place on the 0–21 effort
track, the form on its own line (another scale). Sleep and form: a column a day — sleep as a bar,
form as a dot — and a tap on a day reads its two figures (`CoachDataCardLayout`).

The bar reads « nouvelle conversation » then « ⋯ » (Conversations, Mémoire, Consommation), the list of actions on the right.

« Consommation » gives a time only once the budget is spent (« De nouveau disponible »): a rolling
window has no reset date to show.

**Proposal card, Clinique (the athlete's call, 2026-11-15).** A calendar change the coach proposes
(`CoachProposalCard`) is a bordered card: what it does as a status pill beside the day, the session
as the title, its figures on one slate line, the steps as numbered lines between hairlines, then
one ink button that says what it does (« Ajouter au plan », « Appliquer la modification »,
« Maintenir pour supprimer » — `CoachProposalReadout.approve`) over
« Modifier » and « Ignorer ». Settled, it is one bordered line: the session, its day (or why it
failed), and what became of it as a pill (`CoachProposalReadout.outcome`), a spinner while it is
applied. No tinted chips, numbered discs or coloured wash. `SharpitScreenDemo proposal` shows every state.

**Cards you can act on (the athlete's call, 2026-11-22).** A deletion is confirmed by holding
its button, not by a second tap: `CliniqueHoldButton` fills with ink from its leading edge for
1.2 s, its title turning over as the ink passes, and runs back out if the finger lifts early;
the consequence is said over it from the start. VoiceOver's double tap confirms. No haptic: a
confirmation is not a notch under the finger. A change carried out is a line with a chevron
that opens Plan on its day (`CoachProposal.day`, `ShellRouter.openPlan(on:)`); a deletion, a
refusal or a failure opens nothing. A session the coach drew (`CoachWorkoutCard`) carries
« Ajouter au plan » while it is the thread's last answer: it sends the request as the athlete's
own question, and the coach answers with a proposal — the card never writes the plan. Every
card fades in once as it arrives in an answer being written (`sharpitStreamArrival`).

**Composer, second pass (the athlete's call, 2026-11-24).** One glass box on two floors
(`composerBox`, `composerIsExpanded`): at rest a single line — « + », the question, the trailing
control; written in, carrying a subject, listening or past a short line, the words take the whole
width and the controls drop to a row under them. The `TextField` is one view on both floors — only
its insets move — so the box opening never drops the keyboard. One trailing control
(`composerButton`): the microphone as a plain glyph while the field is empty, then the ink button —
send once there are words, stop while listening or while the coach answers — the ink growing under
the glyph as the symbol morphs. « + » opens the starting points as one bordered card growing from
its corner (`quickActionsPanel`, `CoachQuickActionList`: lines split by hairlines), no longer five
floating pills. A subject brought from another screen sits inside the box, over the words
(`CoachContextTag(isInline:)`). Dictation keeps the box: the wave and « Écoute… » take the « + »'s
corner and the words land in the field. Every control in the box is pressable (`.sharpitPressable`) and the box in
hand shows a hairline edge. An empty thread stays bare (the athlete's call, same day): its title and
one sentence at the top, and three starting points (`CoachQuickAction.suggested`) as plain lines
just over the box — no rule, no card — gone as soon as something is typed, joined or the « + » is
open; no arrow down there. The subject's tag is Clinique: a slate clip, the label, its cross — the
ink disc with a lime clip was the earlier brand's. Unchanged rules: nothing animates as the page opens, no bounce, no haptic,
`SharpitMotion` only.

**Bar, greeting, « + » (the athlete's call, 2026-11-24).** This replaces what is said above about
the bar's name, its « ⋯ » menu and the empty thread's text. The bar carries no name: Conversations
and « nouvelle conversation » on the left, Mémoire and Consommation on the right, each side one
glass group (two groups, HIG Toolbars; no `SharpitBarGap` here). An empty thread opens on a greeting alone (`CoachGreeting`: « Bonjour, Léa », « Bonsoir, Léa »
from 18:00 to 5:00, the word alone without a first name — Clerk's). The « + » card is an overlay
anchored over the box, no longer a row of the composer: opening it covers the suggestions and never
moves them.

**Questions à réponses (web ADR-154, 2026-11-30).** When a missing fact changes its answer, the coach
calls `askQuestions`: one or two questions, two to four answers in the athlete's voice. The turn ends
there; `CoachQuestionsCard` draws them as the follow-ups are — hairline lines, the picked one checked —
and on the thread's last answer only. One question sends its answer on the tap; two send « question
answer », a line each, once both are picked (`CoachQuestions.reply`). The fixture `questions.json` is
the web's copy.

**La boîte du coach (web ADR-155, 2026-11-30).** The morning proposal, a missed key session and the
week in review also land as coach messages in one conversation, « Ton coach ». `CoachInboxStore`
(RootView, in the environment) reads `/api/v1/coach/inbox` on launch, on each return and after a push,
and counts what came since the inbox was last shown on this iPhone (`coachInboxSeenAt`): the Coach tab
carries that badge. Coach opened on an empty thread with something new opens the inbox; the inbox on
screen is read. Each such message ends on one line (`CoachInboxActionLine`) that opens what its push
opens — « Rattraper ma semaine », « Voir le bilan », « Voir la proposition ».

**Une réponse coupée n'est plus perdue (web ADR-156, 2026-11-30).** The server finishes the answer
whatever the connection does and saves it; only the Stop ends it early, so `stopReply` also calls
`DELETE /api/v1/coach/turn` (`CoachTurnClient`). A stream cut by the network or the background (any
error but a stop or a `CoachChatError`) turns into « Le coach termine sa réponse » (`isRecovering`,
`CoachActivity.finishing`): the store reads `GET /api/v1/coach/turn` every 2 s for up to 300 s, then
reloads the conversation and shows the whole answer. No word-by-word replay after a cut.

**Nothing moves sideways (the athlete's call, 2026-11-30).** The coach's page never scrolls
horizontally: a markdown table too wide for the screen is stacked row by row — its name, then each
column's label beside its value (`SharpitMarkdownTable.stacked`) — and a food line's gram presets wrap
(`SharpitFlowLayout`) instead of scrolling.

**Points de suivi (SHARPIT ADR-164, 2026-11-30).** The coach's memory ends on « Points de suivi »:
check-ins the athlete schedules — an instruction, days (none = every day), « Le matin » or « À midi »,
optionally once (`CoachCheckInForm`, pushed through `CoachMemoryFormRoute.newCheckIn`: a second
`navigationDestination` on the page never fired). Each line pauses with its switch and erases with
its cross (`CoachCheckInsStore`, shown on the tap, put back with a toast if refused). Creating one is
Pro; five at most. The server runs them at the morning and midday syncs and writes in the inbox with a
push « Ton point de suivi » that opens Coach.

**Questions de départ (Bevel parity lot 6, 2026-11-30).** Sommeil, Effort, Plan (« Autour du plan ») and
Santé end on « Demander au coach »: three questions worded from the screen's figures (`CoachStarters`,
`CoachStarterList`). A tap opens Coach with the screen's subject (`.today`, Plan `.planning(7)`) and sends
the question as the athlete's own (`ShellRouter.discussWithCoach(about:asking:)`, consumed by CoachView);
over a reply or a waiting proposal it is left in the composer. They replace « En parler au coach » and
« Discuter de ma charge ».

**Mémoire du coach and « Programmer un point », from the athlete's mock-up (2026-12-03).** The kinds
of note stay in the « + » at the top right (the athlete's call: no row of tiles on the page).
« Signaler une douleur » declares a Santé zone through its own questions (`SensitiveZoneFormSheet`);
the memory lists the open pains and injuries told that way (`V1SensitiveZones.openPains`), each with
its strategy and its last reading, above the pains kept as notes before. « En tes mots » is a
bordered block, read until « Modifier » opens it. A point's line carries « Actif » or « En pause »
and a tap switches it; a swipe still erases it. The page loads as its own sections redacted, never
a spinner, and a memory that failed to load says so instead of reading as empty.
« Programmer un point » (`CoachCheckInForm`) asks one question a page — the subject (three ideas to
start from, `CoachCheckInReadout.ideas`), the days (none chosen is every day), the moment, then the
point read back with « Chaque semaine » or « Une seule fois » — the answers given lined up as chips
that lead back, « 2 / 4 » in the bar. Below Pro the page is the teaser, before a word is typed.
Seen on the simulator through a temporary demo entry; no demo screen is kept for either.

**Colour on the point's pages (the athlete's remarks, 2026-12-03).** First « ça manque un peu »,
then, once a wash, tinted tiles and tinted chips were all in, « trop de dégradé, de violet ». What
stands: a plain sheet, no wash; every line to pick opens on its emoji (`docs/adr/0044`) on a
neutral tile (`SharpitColor.tile`) — an idea's topic, 🌅 the morning, ☀️ midday, 🔁 every week,
☝️ once; the chips of answers given are neutral too, each led by its emoji. The emojis are the
colour. The coach's hue appears once, on the clock tile of the summary, where the point reads as
its line will in the memory. Words and the chosen line's border stay ink. « En tes mots » is led
by the coach's quote tile. Do not add a wash or a tint here again.

**« Consommation » without Pro (the athlete's remark, 2026-12-13).** The coach is Pro-only (SHARPIT
ADR-097), so a Free account's quota is 0 of 0: `CoachUsageSheet` no longer shows « 0 échange restant »
there but says the coach answers with SharpIt Pro, what stays without it, and « Passer Pro ».
`SharpitScreenDemo coach-usage-free` shows it.

**Empty thread, room to put the keyboard away (the athlete's remark, 2026-12-19).** The ways in over the box
are as wide as their words (`CoachQuickActionList(hugsContent:)`), laid from the leading edge: the space beside
them stays the thread's, where a touch puts the keyboard away. At rest the field keeps the « + » corner only
when the « + » is there (`hasLeadingControl`): on an empty thread « Écris au coach » starts at the box's edge.
`-SharpitCoachDemo -SharpitCoachEmpty` shows it.

**Keyboard and dictation, Messages and ChatGPT (the athlete's remark, 2026-12-19).** The composer opens and closes on
the keyboard's own spring (`SharpitMotion.keyboard`, UIKit's mass 3 / stiffness 1000 / damping 500), innermost so it
wins when focus changed, and never gated: Reduce Motion does not stop the keyboard sliding, and the box snapping at
0.01 s beside it read as the keyboard closing without animation. Dictation writes the words into the field as they are
heard (« Je t'écoute… » as the placeholder until then) and draws the microphone's level as a row of dots
(`DictationLevelMeter`, `DictationLevelDots`): measured over the room's floor — which falls at once and climbs
2.4 dB/s — so a steady noise stays dots and only a voice raises them; a dot rises at once and falls softly.
`-SharpitCoachDemo -SharpitCoachEmpty -SharpitCoachListening` plays a sentence over a -50 dB room.
The row slides at the screen's rate (`DictationLevelLayout`, a `TimelineView` + `Canvas` reading the frame's date): the
iPhone hands the microphone over in packets of up to ~100 ms, so each 10 ms window is timed by the tap's `AVAudioTime`,
a dot stands for 45 ms of that time, and the row is drawn just behind the newest sound (the packets' lag + 20 ms,
60–300 ms). A dot per packet made it crawl and jump (the athlete's remark, 2026-12-19).

**« Ajuster une séance » asks which (the athlete's call, 2026-12-19).** The pick turns the « + » card to its second page
(`CoachSessionPicker`): the plan's sessions from yesterday to six days ahead (`CoachSessionChoices`), a line each — the
sport's tile, title, day, hour, length — and « Sans séance précise » last, the old tag. A session tags the conversation
with itself (`.plannedSession`), titled with its day. Each page keeps its side — the starting points on the left, the
sessions on the right — so going in and coming back retrace one path, clipped by the card whose height follows. From an
empty thread the card opens straight on that page, and the lines over the box leave while it is open (seen through it,
the two lists crossed). `-SharpitCoachDemo -SharpitCoachEmpty -SharpitCoachSessions` plays it.

**Pickers, dictation and the held microphone (the athlete's call, 2026-12-19).** « Je suis fatigué ou blessé » asks after
which session too: the activities of the last seven days, newest first (`CoachActivityChoices`, an `.activity` tag);
« Ajuster une séance » lists today's sessions first, then « À venir », then « Hier » (`CoachSessionChoices.sections`).
Both lists come from `CoachSubjectsStore`, read when the tab opens (beside the history) and painted from the iPhone's
newest activity page before that, so a picker shows its lines on the push's first frame — at 800 ms of network the
lines used to wait ~830 ms in grey, then jump the card's height. The picker page swipes back as a navigation step:
1:1 to the right, resisting to the left, back when the page projected from its speed would rest past a third of the
card (`CoachSwipe`, Apple's 0.998 deceleration); short of it, a critically damped spring takes it home at the finger's
speed. While dictating, a cross beside the dots drops what was heard and gives back the field as it was
(`CoachDictation.cancel()`). Held 350 ms, the microphone dictates until let go and sends (a voice memo's gesture): the
ink grows under the finger, the field says « Relâche pour envoyer, glisse à gauche pour annuler », and slid 72 pt left
it turns to the risk ink and the lift drops it (`CoachHoldToTalk`); the button's tap that follows a hold is swallowed.
`-SharpitDemoLatency <ms>` slows the demo plan's read, to time what a screen shows meanwhile.

**ChatGPT's box (the athlete's call, 2026-12-19, from a ChatGPT screenshot).** This replaces the two floors on focus:
the box is one line — « + », the words, the microphone as a plain glyph, the round button — and focus never changes it:
the keyboard comes and the box rides it, the same shape, one quiet edge. It opens only for words past a line, a
subject or dictation. The round button is always there: a quiet disc while there is nothing to send, ink to send, stop
while the coach answers or listens. The microphone carries the tap and the hold-to-talk. The « + » is always there, an
empty thread included; its lines over the box are bare glyphs and words at reading size (`CoachQuickActionList(isPlain:)`).
Checked frame by frame in dark mode: the box keeps its height through the keyboard's rise.

**The « + » joins, the lines ask (the athlete's remark, 2026-12-19: the « + » listed the starting points already over
the box).** As ChatGPT's « + » joins a file, ours joins what the coach should read (`CoachAttachment`): a planned
session or a session done — each first asks which, without « Sans séance précise » — the day's form, the week's plan,
the day's food. Back from those pickers returns to the « + »; a starting point's picker, opened from a line over the
box, simply closes. The round button fills the box's height (44 pt), ChatGPT's size.

**The « + » joins what words cannot (the athlete's call, 2026-12-19, after two lists that repeated the lines over the
box).** This replaces the paragraph above on what the « + » lists: « Prendre une photo », « Choisir une photo », « Une
séance prévue », « Une séance faite » (`CoachAttachment`) — a photo, or one session picked. A photo (`CoachPhoto`) is
redrawn at 1 024 pt on its long edge (its place and device metadata gone with the redraw), JPEG under 420 KB, laid in
the box over the words with its cross, sent as an AI SDK file part with its question — « Que vois-tu sur cette
photo ? » when sent alone — and shown in the bubble while the app runs. It is never stored (SHARPIT-WEBAPP ADR-215):
the saved thread keeps a `data-photo` marker, read back as « Photo » (`hadPhoto`); only the question being answered
carries bytes. The camera's purpose string says so, and the privacy manifest declares photos.
`-SharpitCoachPhoto` and `-SharpitCoachPhotoPending` show the bubble and the box.

**A photo asks first, and is not lost (`docs/adr/0079`, 2026-12-19).** The « + »'s camera and library open through
`photoPicking(_:onImage:)` (`Features/Privacy/PhotoSendingNotice.swift`), shared with the meal photo: before the
first photo a fitted sheet says it is sent to SharpIt and read by its AI provider, not kept, its location removed,
and neither opens until « Envoyer mes photos » (`PhotoSendingPreference`, wiped with the account). Never present
`CoachCamera` or a `photosPicker` directly. `CoachPhoto.prepared` and `sentSize` take the long edge (1 024 here, 768
for a meal). A question with a photo that is refused (402, 413, 429) or never leaves, before any word of an answer,
goes back in the composer — photo, words, subject, in one `SharpitMotion.run` (`CoachStore.returnToComposer`); one the coach had started to
answer stays in the thread. `SharpitScreenDemo photo-notice`.

**The « + » card grows over the keyboard (`docs/adr/0081`, the athlete's call, 2026-12-20, from a recording of
ChatGPT's).** This replaces the « + » card above. The keyboard never moves: « + » grows a glass card out of the button
over the keys (`CoachAttachCard`, frames in `CoachAttachLayout`, one spring), and « Appareil photo » or « Photos » turn
that same card into a live camera (`CoachCameraPage`, `CoachLiveCamera`) or Apple's embedded picker
(`CoachPhotosPage`: no library access asked); a picture taken or chosen closes the card onto its thumbnail in the box
(`land`). The system's keys are drawn outside the app and cover every window of it, so with the keyboard up an empty keyboard
of the same height takes their place at once (`CoachKeyboardHold`, `CoachEmptyKeyboard`) — the box never moves — and
the card is laid in the window the system put it in, over it (`CoachAttachOverlay`); closing gives the keys back. Once a conversation
runs the menu also lists the starting points; on an empty thread they stay over the box. The one-time sending notice
comes before the camera or the photos (`turn(to:)`). `-SharpitCoachDemo -SharpitCoachEmpty -SharpitCoachQuickActions`
plays the menu, the photos, back, the camera and a landing (`-SharpitCoachOneQuestion` for a running conversation).

**A meal photo is a meal card (`docs/adr/0082`, SHARPIT-WEBAPP ADR-219, the athlete's recording of 2026-12-20).** A photo
the server reads as a meal opens the answer with a `data-meal` part, the food log's describe answer: `CoachMealCard` draws
the dishes' name, the energy over the macros, each food « ≈ 205 g · 238 kcal » with its source, and « Ajouter au journal »,
which opens `FoodDescribePage(initialRead:)` on the meal of the hour (`CoachMealLogSheet`) — nothing is logged before its
« Ajouter au déjeuner ». The coach's words follow, about that meal only. The follow-ups and the questions' answers are
offered only while the composer is empty (`CoachStore.acceptsSuggestion`): a suggestion once replaced « Et ça ? » and went
with its photo. A calendar call that failed before asking (`output-error`, no `approval`) draws no card. The wait before an
answer to a photo reads « Lecture de ta photo ». `-SharpitCoachDemo -SharpitCoachMeal` plays it.

**The menu's lowest action sits on the « + » (the athlete's call, 2026-12-20).** `CoachAttachLayout.menuFrame` places the
menu so its last line's centre is the « + »'s, keyboard up or down; the menu grows upward from the finger, clamped under the
status bar when too tall. Checked on the simulator: « Parler de ma nutrition » on the line of the microphone and the send button.

**The shot lands, the question flies (the athlete's call, 2026-12-20).** A picture taken holds at the card's size behind a
white flash (`CoachShutterFlash`, 0.22 s), then shrinks onto the box's thumbnail on a critically damped spring
(`landingShrinks`); a picture chosen skips the flash. A question sent flies from the box to its bubble
(`CoachSendFlight`, `CoachSendFlightLayer`, one spring of 0.42 s): the words leave the field and turn into the ink bubble,
the photo grows from its thumbnail into the bubble's picture, the box's own copies hidden from the tap. The copy tracks the
bubble's live frame while the thread scrolls the question up, so it lands where the bubble is; the real bubble shows once
it lands. Text alone flies too; a photo sent without words has its question appear in place. Nothing flies under Reduce
Motion, and a question that never reaches the thread lets go after 2 s. `-SharpitCoachDemo -SharpitCoachOneQuestion
-SharpitCoachQuickActions` plays the landing then the flight.

**The menu keeps the keys, a photo is one tap (the athlete's remarks, 2026-12-20).** The « + » menu opens over the box and
leaves the keyboard up: it needs no more room than the box's height above the keys. Only the camera, the photos and the
pickers take the keyboard's place, so the keys give way to the empty keyboard when the card turns to them
(`holdKeysIfTaken(by:)`). A menu taller than the room over the « + » keeps its last line on the « + » and scrolls from
the bottom (lines of 46 pt). In the photos, a tap is the choice: the picture leaves for the box at once, no check to
confirm. The box opens for an incoming picture while it is still held (`panel.landing`), on the landing's spring, so the
picture shrinks into room already made; the room is the photo's once handed over.

