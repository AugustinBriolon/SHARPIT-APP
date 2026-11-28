# Spike: exercise animation drawn by the app vs Gym Visual GIFs

Date: 2026-11-28 · Status: option C built the same day — `Features/Plan/GuidedStrength/ExerciseMannequin.swift`,
`Resources/exercise-motions.json` (26 motions, written by `scripts/exercise-motions.py`), shown in the
exercise sheet. The spike's two prototypes are gone; the figures below are theirs. Look after the
athlete's reference (a toy-like figure, one matte palette shared with the equipment, one accent on the
load): `exercise-mannequin-in-sheet.png`, `exercise-mannequin-motions-1.png`.

Budget constraint (the athlete's, 2026-11-28): nothing beyond the Claude subscription, the Apple
developer licence and about 5 USD a month of hosting. Buying visuals is out, even at a discount.

## Résumé (pour l'athlète)

- Les GIF sont flous parce que la source est **180 × 180 px**, et c'est une **condition de licence** du
  dataset : aucune version plus grande n'est accessible par cette voie.
- La licence elle-même n'est **pas réglée** pour SharpIt (ADR 0037, à régler avant la prochaine
  soumission App Store) : le dataset redistribue les images de Gym Visual avec une permission donnée à
  son auteur, et précise que cloner le dépôt n'est pas une licence.
- Acheter (≈ 4 000 $ pour 1 324 exercices, même 1 000 $ avec un rabais) : **écarté**, hors budget.
- **Solution à coût zéro : un mannequin 3D construit par l'app** à partir de cylindres et de sphères.
  Aucun modèle à acheter, aucune licence, **848 octets** par exercice, embarqué dans l'app (aucun
  hébergement), net à toutes les tailles, et on le **tourne avec le doigt**. Prototype fait sur le
  développé couché.
- Le vrai coût est d'écrire le mouvement de chaque exercice : c'est Claude qui l'écrit, donc il est
  couvert par ton abonnement. On commence par les exercices que tu fais vraiment, pas les 1 324.
- Pour les exercices pas encore animés : le pictogramme muscu actuel, pas de GIF dont la licence n'est
  pas réglée.

## Context

`ExerciseMediaCatalog.gifURL` / `thumbURL` load Gym Visual media from the public dataset
`hasaneyldrm/exercises-dataset` through jsDelivr. Measured on the bench press entry (`0001`): GIF
180 × 180 px, 92,828 bytes; JPG still 180 × 180 px, 6,108 bytes. The exercise sheet shows the GIF about
360 pt wide (~1,000 px on a 3× screen): a 5–6× upscale, hence the blur.

The dataset's `NOTICE.md` states the media is Gym Visual's property, redistributed "with permission",
"distributed at 180×180 only", must carry "© Gym visual — https://gymvisual.com/", and that
"cloning this repo is not a license" — reuse is governed by Gym Visual's terms. gymvisual.com refused
automated reads (HTTP 403); the athlete's figure of about 3 USD per visual is the working number.

## Options

| | A. Buy Gym Visual originals | B. 2D figure drawn by the app | C. 3D mannequin built by the app | D. free-exercise-db photos |
| --- | --- | --- | --- | --- |
| Cost | ~4,000 USD (≥ 1,000 discounted) | 0 | 0 | 0 |
| Rights | Settled by purchase | Ours | Ours (primitives, no model file) | "Unlicense" claimed; photos' origin unclear |
| Size per exercise | Large media, to host | 572 B | 848 B | 2 JPGs, ~70 KB each, to host or hotlink |
| Sharpness | At bought resolution | Vector | Rendered, any size | 850 × 567 px |
| Viewpoint | Fixed | Fixed (side) | Any — turned with a finger | Fixed, two frames |
| Information | Anatomy, target muscle red | Movement; worked segments ink | Movement in depth; worked segments dark | Real person, start and end |
| Coverage | 1,324 | Per motion written | Per motion written | 876 |
| Verdict | Out of budget | Superseded by C | **Recommended** | Not recommended (provenance) |

### C — what the prototype shows

- `MannequinRig` builds the body from RealityKit primitives (`generateCylinder`, `generateSphere`,
  `generateBox`): torso, neck and head, both arms and legs, plus the bench and the barbell. Nothing is
  loaded from a file.
- An exercise is `ExerciseMotion3D`: the pelvis position, a few key poses giving each segment's
  direction (the right side mirrors the left), the worked segments and the props. The bench press is
  5 keys, **848 bytes** of JSON. The app eases between keys every frame (`TimelineView` → the
  `RealityView` update) and places each limb between its joints.
- `.realityViewCameraControls(.orbit)` turns the camera with a finger (checked on the simulator: the
  same repetition seen from the side, then from the feet). Reduce Motion holds the hardest point.
- Still rough: capsule limbs, no hands or feet, a pale head, framing to tune. All of it is one-time
  code, not per-exercise cost.

### B — the 2D figure

Same idea flat (`ExerciseFigureView`, `Canvas`): 572 bytes, 0.09 ms a frame through `ImageRenderer`
on the simulator (likely optimistic). Superseded by C,
which costs the same and shows depth.

## Recommendation

1. Build C for real: refine the mannequin once (proportions, rounded torso, hands, feet, head, the
   exercise sheet's framing, dark mode), then write motions for the athlete's own logged exercises
   (`/api/v1/strength-exercises`) and the generator's most prescribed ones, a batch at a time. The
   motions ship in the bundle: 1,000 exercises would weigh under 1 MB, no hosting.
2. Show the strength glyph for any exercise without a motion yet.
3. Settle ADR 0037: until Gym Visual agrees to the use, drop its GIFs and stills before the next App
   Store submission (the athlete's decision: it removes pictures from exercises not yet animated).
4. What would prove C right: 5 athletes shown 10 exercises as C and as the GIF recognise C as often,
   within 2 seconds.
