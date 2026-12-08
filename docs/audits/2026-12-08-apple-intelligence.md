# Apple Intelligence audit — 2026-12-08

Question: where can SharpIt use Apple Intelligence, with the athlete's consent and a UX that fits,
without lowering the quality the server coach already gives?

Method: read the iOS 27.2 SDK interfaces (not the marketing), ran the real on-device model on this
Mac (macOS 27, `AFM 3 Core`, 8192-token context, French supported) against small golden sets, and
mapped every free-text field and server LLM call site. Scripts in `apple-intelligence-evals/`
(`swift <file>.swift`, needs a Mac with Apple Intelligence on).

## What the SDK actually offers (Xcode 27.2)

| API | Availability | Notes |
|---|---|---|
| `SystemLanguageModel` (on-device) | iOS 26+ | `.available` / `deviceNotEligible` / `appleIntelligenceNotEnabled` / `modelNotReady`. `contextSize`, `tokenCount`, `variant` iOS 27. Use cases `.general`, `.contentTagging`. Guided generation (`@Generable`), tools. |
| `PrivateCloudComputeLanguageModel` | iOS 27 | Apple's server model, per-user quota (`quotaUsage`, `quotaLimitReached`, `resetDate`). **Needs the managed entitlement `com.apple.developer.private-cloud-compute`**: the probe crashed without it. Request form: developer.apple.com/contact/request/private-cloud-compute/ |
| `LanguageModelCapabilities` | iOS 27 | `vision`, `guidedGeneration`, `reasoning`, `toolCalling`; image attachments in the transcript. |
| `_Vision_FoundationModels` | iOS 27 | `OCRTool`, `BarcodeReaderTool` for a session. |
| `_CoreSpotlight_FoundationModels` | iOS 27 | `SpotlightSearchTool` over the app's own Spotlight index. |
| App Intents (iOS 26/27) | | `IndexedEntity`, `SnippetIntent`, `IntentValueQuery` (Visual Intelligence), `appEntityIdentifier` (onscreen awareness). |

Deployment target is iOS 18: every use sits behind `if #available(iOS 26, *)` **and** a runtime
availability check. Apple Intelligence needs an iPhone 15 Pro or later; share of our testers is
unknown (one real athlete today).

## Evidence (on-device model, this Mac)

| Task | Result | Verdict |
|---|---|---|
| Meal description → dishes, foods, grams (`meal.swift`, 6 meals) | 0/6 correct: wine dropped, « 2 tartines » = 20 g bread, Big Mac split into 530 g of parts, tiramisu split, banana 0 g, chicken invented in a niçoise. 1.3–4.1 s. | **Keep on the server** (Gemini 3 Flash + Ciqual). |
| Coach-memory note → type (`tag.swift`, 10 notes, 2 runs) | `.contentTagging` + vague prompt: 3/10, one title in German. `.general` + one-line definitions per type: **9/10 both runs**, 0.7–1.4 s (first call 2–8 s, prewarm). Only miss: new shoes → preference (expected note). | **Ship as a suggestion**: preselect the type, athlete confirms. Dates by `NSDataDetector`, never by the model (it returned « dimanche », « mars »). |
| Night figures → one sentence (`facts.swift`, 5 nights × 2) | 10/10 faithful (no invented number) but every sentence only restates the input (« La nuit d'un athlète : 8 05 + 72 + 45 »). | **No**: adds nothing over our deterministic copy; loosening the prompt is where invented causes would start. |

## Candidates

> **Lot 1 built 2026-12-08** (`docs/adr/0054`). Item 2 changed on reading the form: the kind is
> chosen before typing, so the model offers to *move* a free note to injury / trip / constraint
> instead of preselecting a chip. Seen in the simulator with a stub (the simulator refuses to run
> the model); the real reading and Siri still need an iPhone.

### Lot 1 — ship (no policy change, Free, on-device or no model at all)

1. **Siri / Spotlight entities.** Turn `SpotlightEntry` kinds (planned session, activity, goal) into
   `AppEntity` + `IndexedEntity`, so Siri and Shortcuts' « Use Model » action can find « ma séance de
   jeudi », and add `appEntityIdentifier` on the session and activity pages (onscreen awareness).
   Make `TodayVerdictIntent` a `SnippetIntent` with the session and an « Ouvrir » button.
   Keep the 2026-11-25 rule: titles, sport and day only, never a health figure in the index.
   No model on our side; works on every iOS 26+ device for Siri phrases.
2. **Note type suggestion** in `CoachMemoryEntryForm` and the « Ressenti » / physical-note sheets:
   after the athlete stops typing (~600 ms), preselect the type chip with a plain « suggéré » word (no sparkle: CLAUDE.md forbids sparkle chrome)
   tag; never auto-save, never change a chip the athlete touched. Hidden when the model is not
   `.available`. Prompt and schema = `tag.swift`.
3. **Writing Tools placement.** Free on any `TextEditor`/`TextField`. Declare it on purpose:
   `.writingToolsBehavior(.disabled)` on OTP, numbers, grams, thresholds and the food-describe field
   (a rewrite can change a quantity); `.complete` on the coach composer, exercise note, feedback.

> **Lot 2 decided 2026-12-08** (`docs/adr/0055`). Blood fallback **rejected** on evidence
> (`blood.swift`: 4/7 look-alikes read as a marker, one invented value); the missed labels became
> parser aliases. Visual Intelligence → « Décrire ce repas » built. **Lot 3**: entitlement request
> drafted in `2026-12-08-pcc-entitlement-request.md`, submission and the Free decision are the owner's.

### Lot 2 — needs an eval on real inputs first

4. **Blood report fallback.** Today `BloodReportReader` reads by position (ADR 0033). When a line
   is not matched, give the unmatched OCR lines to the on-device model with a `@Generable` marker
   schema and show the result as « à vérifier » rows. Stays on the iPhone (ADR-128 holds). Needs a
   golden set of anonymised real reports (5 labs) before any code.
5. **Visual Intelligence → food.** `IntentValueQuery` on a camera / screenshot of a dish or menu
   opens `FoodDescribePage` prefilled; estimation stays server-side (Pro), so no quality loss.

### Lot 3 — your decision

6. **Coach on Private Cloud Compute.** The only per-athlete cost is AI (cost audit 2026-12-02,
   ~4 $/month, coach turn ~23k input tokens). PCC would move cost to Apple's per-user quota and
   keep data in Apple's PCC. Unknowns: context size, tool calling quality, French tone, quota size.
   First step is only the entitlement request; then re-run the coach eval set against it.
7. **On-device AI for Free.** Conflicts with ADR-097 (all AI coaching Pro). Lot 1 item 2 is data
   hygiene, not coaching, so it stays inside the rule.

### Rejected

- Meal estimation on device (evidence above).
- Health narration on device (evidence above).
- Image Playground / Genmoji: against Clinique restraint and the Apple-emoji rule (ADR 0044).

## Consent and UX

- On-device processing does not leave the iPhone, so it is not the server `aiProcessingConsentAt`.
  Still opt-in, as asked: one toggle « Suggestions Apple Intelligence (sur l'iPhone) » in
  Réglages › Confidentialité, off by default, offered once in context (tip, ADR 0040) the first
  time a lot-1 surface appears on an eligible device.
- Unavailable states: `deviceNotEligible` → surface hidden, no mention. `appleIntelligenceNotEnabled`
  → hidden, one line in the settings row. `modelNotReady` → hidden until ready.
- Every generated value is a suggestion the athlete sees and can change; label « suggéré », no sparkle glyph.
- PCC (lot 3) sends data to Apple: it would need its own consent line, like the server AI one.

## What proves it right (not us)

- The eval scripts against a frozen golden set, re-run on every prompt or OS change; extend `tag.swift`
  to 50 real notes from prod (export, anonymise) before shipping item 2.
- Acceptance rate in product events (ADR-186): `suggestion_shown`, `suggestion_kept`,
  `suggestion_changed`. Below ~80 % kept → remove the feature.
- A run on a real iPhone (the Mac's `AFM 3 Core` is assumed identical, not checked).
- Apple's answer to the PCC entitlement request.

## Follow-ups done 2026-12-08

- **Acceptance is counted**: `note_suggestion_shown` / `note_suggestion_accepted` (web ADR-186
  addendum), counts only, sent through `CoachMemoryStore.report`. Under 80 % accepted → retire.
- **Short notes** (`short.swift`, 20 notes of 10–25 characters, two runs): 28/40 with « bonjour coach »
  offered as a constraint; with the last prompt line reworded (« note = tout le reste… ») 32/40, the
  only wrong offer left being « pas de tapis » → constraint, and full sentences at 20/20 (`speed.swift`).
  Injuries and trips: all right in both.
- **Creatinine in µmol/L** is read and converted to mg/L (÷ 8.84, the molar mass), bounds included.

## Not checked

- Prod `AiUsageEvent` per call site: the Neon API answered 503 today; numbers above come from the
  2026-12-02 audit.
- Inputs are synthetic, not prod notes or meals.
