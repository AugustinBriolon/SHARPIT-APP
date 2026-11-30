# 005 — Check the mark's departure frame by frame (breath stop and 0.1 s hold)

- **Status**: TODO
- **Commit**: 4da7d4c, plus the uncommitted avatar flight (see plan 001's stamp).
- **Severity**: LOW
- **Category**: Interruptibility (a running effect cut by a new motion)
- **Estimated scope**: 1 file, 1–2 lines, decided by recordings
- **Depends on**: 001, 003

## Problem

Two things at the start of the flight may read as a hitch; neither can be judged from the code:

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:40 — current
.symbolEffect(.breathe, isActive: !reduceMotion && markExit == nil)
```

The breath is switched off the instant the flight starts. If the symbol is mid-breath (smaller or
fainter), it may snap back to its rest scale on that frame.

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:99 — current
/// The screen under the splash costs a frame or two as it is first drawn: the mark waits
/// them out, or its departure is never seen.
static let delay: TimeInterval = 0.1
```

The 0.1 s hold was added when the screen under the splash appeared at the same time as the flight.
Since the backdrop now stays up and the landing screen is drawn before the curtain lifts, the hold
may only be a visible pause of a still mark.

## Target

Keep whichever of these makes the departure continuous, decided by the recordings below:

- **A** (try first): `static let delay: TimeInterval = 0`, breath unchanged.
- **B**: if A shows the first frames of the flight skipping (step 3), restore `0.1`.
- **C**: independent of A/B, if step 4 shows a snap, keep the breath running through the flight
  and stop it only once the mark has landed:
  `.symbolEffect(.breathe, isActive: !reduceMotion && (markExit == nil || markExit == .flying))`.

## Repo conventions to follow

- Recordings with `xcrun simctl io <udid> recordVideo` on the simulator named `iPhone 17`; never on simulators named « Claude … ».
- One-line *why* comment on any value you keep or change (exemplar: the `delay` comment above).

## Steps

1. Build and install the current code on `iPhone 17` (signed in). Record three cold launches (plan 001's method).
2. Set `delay` to `0`, rebuild, record three more.
3. Tile each lift at 60 fps: `ffmpeg -ss <lift - 0.1> -t 0.5 -i out.mov -vf "fps=60,scale=240:-1,tile=15x2" -frames:v 1 dep.png`. Measure the mark's centre on each of the first 6 flight frames. **Skip** = any one frame-to-frame jump larger than twice the next one. If delay 0 shows a skip in 2 of 3 recordings and delay 0.1 does not, keep 0.1 (option B); otherwise keep 0 (option A), and update the comment to « The landing screen is drawn under the backdrop before the lift: the mark can leave at once. ».
4. On the same tiles, compare the mark's size and brightness on the last frame before the flight and the first frame of it. **Snap** = a visible size change (> ~5 %) or brightness jump with no movement yet. If you see it in any recording, apply option C.
5. Record once more with the final choice, signed in and signed out.

## Boundaries

- Do NOT change travel, curve or path.
- Do NOT add a new effect; only the two lines named above may change.
- Report the measurements (per recording: skip yes/no, snap yes/no) with the tiles in your summary.

## Verification

- **Mechanical**: the launch test suites pass (plan 001's command).
- **Feel check**: at 60 fps, the mark leaves the centre with growing speed from its first frame, with no pause and no change of size before it moves.
- **Done when**: the chosen option is in the code with its comment, and the measurements are reported.
