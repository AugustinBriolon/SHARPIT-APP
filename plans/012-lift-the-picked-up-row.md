# 012 — Lift the row picked up, mark an exercise finished, fly « OK » in with the column

- **Status**: DONE (2026-12-05; names arrive through an `onAppear` state rather than a transition — a child's transition is not run when its parent column is inserted; the success haptic needs « iPhone Agt » to be felt)
- **Commit**: 742a462, plus the uncommitted guided-session work of 2026-12-05.
- **Severity**: LOW
- **Category**: Missed opportunities
- **Estimated scope**: 1 file, ~15 lines
- **Depends on**: 007 (the lifted state is `isLifted` on `GuidedReorderRow`)

Three small additions from the audit's missed opportunities.

## Problem

1. Picking a row up only adds a shadow; nothing says « in your hand ».
2. An exercise's last set ticked turns its strip picture's check on with the same small scale as any
   state change; the app's rule (`SHARPIT-APP/CLAUDE.md`, « Reward, don't nag », ADR 0045) asks a win
   to be felt.
3. Entering reorder, the column's pictures fly, but its names and « OK » just appear with the default
   opacity transition.

## Target

1. Lifted row: `.scaleEffect(isLifted ? 1.02 : 1)` with `SharpitMotion.selection`; shadow unchanged
   (`.black.opacity(0.12)`, radius 12, y 4).
2. Exercise finished: the check badge already scales 0.6 → 1 with opacity
   (`GuidedStrengthWorkoutView.swift:745`, `.scaleEffect(isDone ? 1 : 0.6)`). Add
   `SharpitHaptics.play(.success)` once, in `completeSet(id:)`, when the set ticked is the exercise's
   last (`session.setInHand(ofExercise: done.exerciseName) == nil` after the tick). No new visual.
   Check `SharpitHaptics` has a success case (`SHARPIT-APP/DesignSystem/SharpitHaptics.swift`); if not,
   STOP and report rather than adding one.
3. Names in the column arrive with the arrival recipe: `.transition(.opacity.combined(with: .offset(y: 6)))`
   under the page's toggle animation (`SharpitMotion.run`, i.e. `reveal`), no stagger.

## Repo conventions to follow

- Arrival: « a 0.24 s fade over 6 pt of rise, no spring » (`SHARPIT-APP/CLAUDE.md`, Motion).
- Haptics only through `SharpitHaptics`; « a win the screen shows » may take `.success`.

## Steps

1. In `GuidedReorderRow` (from plan 007), add the lifted scale.
2. In `completeSet(id:)`, after `session.completeSet(id:)`, play the success haptic when the exercise
   holds no set in hand any more.
3. In `GuidedReorderRow`, put the transition of Target 3 on the name `Text`.

## Boundaries

- Do NOT add confetti or sound (the app plays none).
- Do NOT stagger the rows.

## Verification

- **Mechanical**: build and `GuidedStrengthSessionTests` → `** TEST SUCCEEDED **`.
- **Feel check**: pick up a row — it grows a touch; tick an exercise's last set on the phone — one
  success tap; open reorder with Slow Animations — names rise 6 pt as they fade in.
- **Done when**: all three seen; the success haptic felt on « iPhone Agt » (the simulator plays none).
