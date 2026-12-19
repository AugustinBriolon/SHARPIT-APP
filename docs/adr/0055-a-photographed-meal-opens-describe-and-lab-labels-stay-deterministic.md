# 55. A photographed meal opens « Décrire un repas », and lab labels stay deterministic

Date: 2026-12-08

## Status

Accepted. Lot 2 of the Apple Intelligence audit (`docs/audits/2026-12-08-apple-intelligence.md`),
after `docs/adr/0054`.

Superseded in part by [ADR 0079](0079-a-meal-photo-is-sent-to-be-read.md): « the image never reaches SharpIt » holds
for Visual Intelligence only — a meal photographed from the add sheet is sent to be read.

## Context

Two candidates were left for a real-input evaluation.

**Lab reports.** `BloodReportParser` reads a row only when it starts with a known alias. The audit
proposed giving the rows it misses to the on-device model. `docs/audits/apple-intelligence-evals/blood.swift`
gave it twenty lab rows, two runs: it named the right marker for the unknown labels (« Numération des
leucocytes », « Thrombocytes », « Thyréostimuline ») but took serum iron for ferritin, free bilirubin
for total bilirubin, urea for CRP, potassium (« kaliémie ») for sodium, and on a sampling-date line
invented a value (« 0,9 g/dL ») — 4 of 7 look-alike or non-marker rows read as a marker.

**Visual Intelligence.** On iOS 26+, the camera and screenshot search asks apps for results through
an `IntentValueQuery` on a `SemanticContentDescriptor` (labels, and a pixel buffer we do not read).

## Decision

- **No model reads a lab report.** A wrong marker is a wrong health record, and a « to check » row
  does not make it safe. The labels the evaluation showed missing become aliases instead
  (thrombocytes, PNN, gamma-glutamyltransférase, transaminases ASAT/ALAT, glucose à jeun, lipoprotéines
  de haute densité, thyréostimuline, débit de filtration glomérulaire), and the words some labs print
  first (« Numération des », « Dosage de la ») are dropped before matching. The look-alikes stay unread,
  and a test holds both lists.
- **A plate seen by Visual Intelligence offers « Décrire ce repas ».** `MealPhotoValueQuery` keeps
  the labels that name food (`MealPhotoLabels`, generic words like « food » dropped) and returns one
  `MealPhotoEntity`; nothing for a car or a screenshot. Its `OpenMealPhotoIntent` opens
  `/nutrition/describe?text=…`: Résumé → Nutrition → the add sheet on « Décrire un repas », the words
  already typed (`FoodAddStart.describe`). The athlete edits them and the estimate stays the server's,
  behind Pro and the AI consent as before. The image never reaches SharpIt.

## Consequences

- Creatinine printed in µmol/L is still unread (the catalog keeps mg/L); a deterministic conversion
  is a separate change.
- Apple's label vocabulary is not documented; `MealPhotoLabels.foodWords` is a guess to check on an
  iPhone with real plates. Visual Intelligence cannot run in the simulator.
- No new data leaves the iPhone through this path beyond the description the athlete already sends.
