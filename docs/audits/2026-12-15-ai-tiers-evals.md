# AI tiers — on-device evals on prod inputs, 2026-12-15

Step 2 of the three-tier plan (inventory: SHARPIT-WEBAPP `docs/audits/2026-12-14-ai-tiers-inventory.md`).
Question: can the on-device model (`SystemLanguageModel`, AFM 3 Core, 8,192-token context, French
supported — read on this Mac, Xcode 27.2) replace the server model for the outputs the inventory
marked worth measuring?

## Inputs

Exported from prod for the founder's account (`default`), kept in the scratchpad only (health data
never committed):

- 129 session compliance analyses written by the server model (51 strength, 32 run, 28 bike,
  18 swim), each with the planned session and what was done (duration, distance, pace, power,
  heart rate, RPE, feeling, notes). The server's own prompt also had stream work blocks, strength
  sets and physical notes, which this export does not — the judge test is therefore harsher on the
  device than on the server.
- 86 nutrition day readings with the exact facts JSON the server was given, and its answer.
- 17 meals the athlete logged by description, with the foods and grams the athlete kept.

Runner: `apple-intelligence-evals/tiers.swift` (server's system prompts, `@Generable` versions of
the server schemas). Scorer: `apple-intelligence-evals/tiers_score.py` — mechanical: numbers
checked against the input, verdict and tone compared with the server's, foods and grams compared with
the athlete's own.

## Results

| Output | On-device | Server / floor on the same input | Verdict |
|---|---|---|---|
| Compliance, judged (78 endurance sessions) | same verdict as the server 48/78; score gap median 9.5; a number not in the input in 15/78; 5.0 s median | the **duration rule alone** (±15 %, no model) agrees with the server 46/78 | **No.** The model adds 2 sessions over a rule; judgment goes to the computed floor (ADR-173). |
| Compliance, worded around the server's verdict (129) | a number not in the input in 7/129; « aucune douleur » with no report of pain in **14/129**; one recommendation opening (« Assurer une progression progressive… ») in 33/129; 4.3 s | server reads sets and notes the device did not get | **No.** Inventing the absence of pain is a health claim; the advice is generic. |
| Nutrition day reading (86) | tone = server's in **8/86**; a number not in the facts in 23/86; English words in 2/86; 8.3 s median, p95 11.8 s | server invented a number in 8/86 on the same facts | **No.** Judges a 0.4 g/kg carbohydrate day « on track »; reads fibre below the floor as above it. |
| Meal from a description (17) | found 53 % of the athlete's foods, 61 % of its foods real; total grams off by median 54 %, within 20 % in 1/17; 1.8 s | — | **No**, as on 2026-12-08 (0/6 synthetic). |

## Decision proposed

- None of the four moves to the iPhone. The on-device model stays where it measured well:
  sorting and extracting short text (the note kinds, 9/10 and 32/40, ADR 0054).
- The tier that matters for an athlete without the server model (Free, no AI consent, or by choice)
  is the **floor**, not the iPhone: computed compliance for every session, the week's figures without
  the review text, the nutrition totals against goals. Building those is the next step.
- Private Cloud Compute answered `available` on this Mac (`probe.swift`); it is a larger Apple model
  and the only other candidate for these outputs. Testing it means sending this same prod health data
  to Apple's servers, so it waits for the athlete's go.
- PCC run attempted 2026-12-15 with the athlete's go: the first call stops with « Missing
  entitlement: com.apple.developer.private-cloud-compute ». `availability` says `available` without
  it; a request does not go out. PCC is a managed entitlement Apple grants on request
  (developer.apple.com/contact/request/private-cloud-compute), and a `swift` script cannot carry
  it: the run needs a signed app with the entitlement. Nothing was sent; the PCC tier waits on
  Apple's answer.

## Not checked

- A real iPhone (the Mac's AFM 3 Core is assumed to be the iPhone's; context and speed may differ).
- Strength compliance judged on its sets (not exported); the narrative (#3), whose facts are built
  server-side and could not be rebuilt without prod access from this Mac.
- Prompts tuned for the small model: the server's prompts were used as they are, which is the fair
  comparison but not the device's best case. A tighter « fill these slots » format may lift the
  wording test; the pain fabrication is the bar it must clear.
