# 81. The « + » card grows over the keyboard

Date: 2026-12-20

## Status

Accepted

Amends the coach's « + » card (Features/Coach/CLAUDE.md, « The « + » joins what words cannot »).

## Context

The « + » opened a card hanging over the composer, and its photo lines opened the system camera or picker as
sheets. The owner asked for ChatGPT's integration and sent a recording of it, measured frame by frame: the keyboard
never moves; « + » grows a glass card out of the button, over the keys, in about 0.25 s; « Caméra » and « Photos »
turn that same card — a blurred cross-fade, the frame growing — into a live camera or the library's grid, from
128 pt over the box down to 12 pt off the screen's edge, 11 pt from its sides; a picture taken or chosen closes the
card onto its thumbnail in the box in about 0.35 s. A first build this morning made the panel the keyboard itself
(an `inputView`), guessed before the recording came; it is replaced.

The owner also settled the split between the « + » and the lines over the box: one action is never listed twice
on one screen, and the starting points, gone once a conversation runs, stay reachable.

## Decision

1. **One card, four pages** (`CoachAttachCard`, `CoachPanelPage`): the menu, the camera, the photos, a session to
   pick. Its frame is computed (`CoachAttachLayout`, the recording's figures) and animated by one spring (response
   0.34, damping 0.88, gated); pages replace each other with `.blurReplace`; it opens scaled from the « + » itself.
   A touch outside closes it and goes no further, as a menu's does.
2. **Drawn over the keyboard** (`CoachAttachOverlay`). The app's own windows stand under the keyboard — iOS caps a
   window's level at 10 000 000, just below it. The card's hosting view is laid in the scene's `UITextEffectsWindow`,
   the window iOS keeps for the keyboard, found by its class's name among the scene's public `windows`; no private
   call. Where it is not found the card falls back to a window of the app's, cut by the keyboard. The field never
   loses the focus. Seen over the keys on an iPhone; the simulator draws its keyboard over everything.
3. **The camera is live in the card** (`CoachCameraPage`, `CoachLiveCamera`): one `AVCaptureSession` on its own
   queue, the way back, the shutter, the other lens. No camera, no prompt; a refusal says so and opens Réglages.
4. **The photos are Apple's picker, embedded** (`CoachPhotosPage`, `PhotosPicker` inline): it runs outside the app,
   so the library is never asked for and no purpose string is added. One picture chosen turns « Toutes les photos »
   (the full picker) into « Ajouter 1 photo ».
5. **The one-time sending notice still comes first** (ADR 0079): the camera or the photos open only once agreed;
   the card comes back on the page asked for.
6. **What the menu lists**: « Appareil photo », « Photos », « Une séance prévue », « Une séance faite »; once a
   conversation runs, the starting points under a hairline. On an empty thread those stay over the box only.

## Consequences

- No new permission and no new data: photos were already declared (ADR 0079), the camera's purpose string stands.
- The overlay relies on a system window's class name. If a later iOS renames it the card still opens, under the
  keyboard: check on an iPhone at each major iOS.
- The card is hosted outside the SwiftUI tree: its state and actions are passed in.
- Not built: several photos at once, the camera's flash.
