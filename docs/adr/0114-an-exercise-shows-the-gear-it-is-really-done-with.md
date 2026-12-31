# 114. An exercise shows the gear it is really done with

Date: 2026-12-31

## Status

Accepted. Extends [0088](0088-exercises-are-reviewed-by-a-body-model.md) and [0090](0090-exercise-poses-are-solved-ahead.md); goes with SHARPIT-WEBAPP ADR-252, the one list of exercises.

## Context

An athlete with dumbbells and rings read « Squat avec haltère » and saw a barbell on a back. The session stored the barbell squat's id, and the app believed an id before the name. The gear was written in the « Muscles » face only, taken from the catalog's word for that same wrong id. A dozen exercises the plan writes had no movement, or another one's: a knee push-up drawn as a push-up, a Nordic curl on a machine, a Copenhagen plank in an abduction seat. The thoracic rotation held its hand in the air beside the head.

## Decision

1. **A stored id is believed only if it is done with the gear the name states** (`ExerciseMediaCatalog.resolveCatalogId`). Otherwise the name is read, and no picture is better than a wrong one.
2. **« Matériel » stands under the figure**, on « Le geste » and in the guided session's sheet, with the drawings of « Ton matériel ». `ExerciseKit` reads it from what the figure holds, so the words and the picture cannot disagree. A wall, a step or a chair is said as such, never as a bench.
3. **Every name of the server's list has its movement and its text.** `LIBRARY` in `scripts/exercise-motions.py` maps them, a test holds the list's copy (`Resources/exercise-library.json`), which the exercise list searches first, to it, gear included. Twelve movements were added.
4. **The thoracic rotation is the « open book »**: on the side, knees together, the top arm drawing a half circle until the chest opens to the sky, the eyes following the hand (`gaze` in the intent). On all fours, seen from the side, the chest never showed and the arm that held the body gave way: refused twice by the athlete (2026-12-31).
5. **No gear, no section**: « Aucun matériel » says nothing worth reading.

## Consequences

- A name added to the server's list is added to `LIBRARY`, with its movement, its pictures and its text; the test fails until then.
- « Squat gobelet » is drawn with a dumbbell: the kit an athlete declares has no kettlebell of its own.
- What an athlete does not own is not marked on the page: the coach and the plan no longer write it.
