# 001 — Reveal the landing screen when the mark lands, not when the curtain lifts

- **Status**: DONE (2026-11-29; entrance now follows the landing. The signed-in departure freeze is NOT fixed by this plan.)
- **Commit**: 4da7d4c, plus the uncommitted avatar flight in `SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift` and `SHARPIT-APP/Features/Settings/AccountAvatarButton.swift`. If `SharpitLaunchSplash.swift` has no `isBackdropUp` state, STOP: the baseline is missing.
- **Severity**: HIGH
- **Category**: Easing & duration (timing of the hand-over)
- **Estimated scope**: 4 files, ~30 lines, plus 1 test

## Problem

On a cold launch the splash keeps its backdrop over the screen while its mark flies to the
landing (Résumé's avatar, or the welcome's mark), then fades the backdrop. But the screen under it
starts its entrance when the curtain *lifts*, which is when the flight *starts*:

```swift
// SHARPIT-APP/Features/Today/TodayView.swift:646 — current
.task(id: launchCurtain?.isUp ?? false) {
    guard launchCurtain?.isUp != true else { return }
    if !hasCompletedArrival {
        onArrival()
        await TodayArrivalDirector.run(
```

So Résumé's staggered arrival plays under an opaque backdrop for the whole flight (0.1 s + 0.55 s)
and is never seen: when the backdrop fades, the content is already in place and appears in one block.

The welcome works around it with a copied duration that ignores the backdrop's fade:

```swift
// SHARPIT-APP/Auth/AuthGate.swift:255 — current
.task(id: launchCurtain?.isUp ?? false) {
    if launchCurtain?.isUp == true { arrivedUnderSplash = true }
    guard launchCurtain?.isUp != true, !hasAppeared else { return }
    // The splash's mark crosses a bare page: the words wait until it is home.
    if arrivedUnderSplash, !reduceMotion {
        try? await Task.sleep(for: .seconds(LaunchMarkFlight.duration))
    }
    withAnimation(arrivedUnderSplash ? nil : SharpitMotion.arrival) { markIsShown = true }
    hasAppeared = true
```

The splash ends the flight here:

```swift
// SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift:59 — current
private func dismissMark() {
    guard !reduceMotion else {
        isBackdropUp = false
        markExit = .gone
        return
    }
    guard curtain?.markLanding != nil else {
        withAnimation(Self.fadeOut) {
            isBackdropUp = false
            markExit = .fading
        } completion: {
            markExit = .gone
        }
        return
    }
    withAnimation(LaunchMarkFlight.animation) {
        markExit = .flying
    } completion: {
        withAnimation(.easeOut(duration: 0.2)) {
            isBackdropUp = false
            markExit = .landed
        } completion: {
            markExit = .gone
        }
    }
}
```

## Target

One signal, owned by the curtain: `isHandedOver`. It turns true at the instant the backdrop
*starts* to fade (the mark has landed, or there was nothing to fly to, or Reduce Motion is on).
Résumé's arrival and the welcome's page both start on it. No screen copies the flight's duration.

```swift
// target — SHARPIT-APP/App/LaunchCurtain.swift
/// True once the splash has handed the screen over: its mark has landed (or had nowhere to go)
/// and its backdrop starts to fade. The landing screen's own entrance starts here, so it is seen.
private(set) var isHandedOver = false

/// Called by the splash; once only.
func finishHandOver() { isHandedOver = true }
```

## Repo conventions to follow

- `LaunchCurtain` is `@MainActor @Observable`; state the views read is `private(set) var`, set
  through a method (exemplar: `isUp` and `markReady()` in `SHARPIT-APP/App/LaunchCurtain.swift`).
- Comments say *why*, one line, in the house voice (see the existing comments in the same files).
- Tests are Swift Testing (`@Test`, `#expect`) in `SHARPIT-APPTests/LaunchCurtainTests.swift`.

## Steps

1. `SHARPIT-APP/App/LaunchCurtain.swift`: under `var markLanding: CGRect?` (line 21), add the
   `isHandedOver` property and `finishHandOver()` method exactly as in **Target**.
2. `SHARPIT-APP/DesignSystem/SharpitLaunchSplash.swift`, `dismissMark()`: call
   `curtain?.finishHandOver()` in all three paths, at the moment the backdrop starts leaving:
   - Reduce Motion path: first line inside the `guard !reduceMotion else {` block.
   - No-landing path: just before `withAnimation(Self.fadeOut) {`.
   - Flight path: first line inside the flight's `completion: {` block, before
     `withAnimation(.easeOut(duration: 0.2)) {`.
3. `SHARPIT-APP/Features/Today/TodayView.swift:646-647`: replace
   ```swift
   .task(id: launchCurtain?.isUp ?? false) {
       guard launchCurtain?.isUp != true else { return }
   ```
   with
   ```swift
   // Waits for the splash's mark to land, not the curtain to lift: under the flight nothing is seen.
   .task(id: launchCurtain?.isHandedOver ?? true) {
       guard launchCurtain?.isHandedOver ?? true else { return }
   ```
   Change nothing else in that task.
4. `SHARPIT-APP/Auth/AuthGate.swift:255-261`: replace the task header and remove the sleep:
   ```swift
   .task(id: launchCurtain?.isHandedOver ?? true) {
       if launchCurtain?.isUp == true { arrivedUnderSplash = true }
       guard launchCurtain?.isHandedOver ?? true, !hasAppeared else { return }
       withAnimation(arrivedUnderSplash ? nil : SharpitMotion.arrival) { markIsShown = true }
       hasAppeared = true
   ```
   Keep `arrivedUnderSplash`: it still decides that the welcome's mark appears without animation,
   because the splash's mark is fading over the same spot. Delete the comment
   « The splash's mark crosses a bare page: the words wait until it is home. » and the
   `if arrivedUnderSplash, !reduceMotion { try? await Task.sleep(...) }` block. Everything from
   `if !reduceMotion {` (the wash and the turn) onward stays as it is.
5. Run `grep -rn "launchCurtain?.isUp\|curtain.isUp\|curtain?.isUp" SHARPIT-APP`. The remaining
   readers of `isUp` must be: `SharpitLaunchSplash.swift` (`onChange` that starts `dismissMark`,
   and `LaunchMarkLandingReport`), and `AuthGate.swift` (`arrivedUnderSplash`). If any other screen
   gates an *entrance* on `isUp`, switch it the same way as step 3 and list it in your report.
6. `SHARPIT-APPTests/LaunchCurtainTests.swift`: add
   ```swift
   @Test func theHandOverIsItsOwnMomentAfterTheLift() {
       let curtain = LaunchCurtain()
       curtain.timedOut()
       #expect(!curtain.isUp)
       #expect(!curtain.isHandedOver)
       curtain.finishHandOver()
       #expect(curtain.isHandedOver)
   }
   ```

## Boundaries

- Do NOT change the flight itself (curve, duration, path): plans 003 and 005 own those.
- Do NOT change `TodayArrivalDirector` or the welcome's ring/stagger timing.
- Do NOT touch `SharpitApp.swift`'s lift spring (plan 004 owns it).
- If a step's code does not match what you find, STOP and report.

## Verification

- **Mechanical** (from the repo root, `SHARPIT-APP/`):
  `xcodebuild -project SHARPIT-APP.xcodeproj -scheme SHARPIT-APP -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0' -derivedDataPath <a scratch folder outside the repo> -parallel-testing-enabled NO test -only-testing:SHARPIT-APPTests/LaunchCurtainTests -only-testing:SHARPIT-APPTests/LaunchMarkFlightTests`
  → `** TEST SUCCEEDED **`.
- **Feel check**, on the simulator named `iPhone 17` (signed in):
  1. `xcrun simctl terminate <udid> app.sharpit.ios`, start `xcrun simctl io <udid> recordVideo --force out.mov`, `xcrun simctl launch <udid> app.sharpit.ios`, stop recording after 20 s with Ctrl-C (SIGINT).
  2. Tile the lift at 20 fps: `ffmpeg -ss <lift time - 0.2> -t 1.8 -i out.mov -vf "fps=20,scale=240:-1,tile=18x2" -frames:v 1 sheet.png`.
  3. Confirm: while the mark travels, the backdrop is opaque; on the frames where the backdrop fades, Résumé's sections rise in one after another (the 48 ms stagger), instead of being already in place.
  4. Signed out (a fresh simulator, deleted afterwards): the welcome's name and lines arrive after the mark has landed, never under a half-faded backdrop.
- **Done when**: the tests pass and both recordings show the landing screen's entrance after the mark lands.
