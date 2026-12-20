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
   0.34, damping 0.88, gated); pages replace each other with `.blurReplace`; it grows out of the « + » and leaves into
   it — scale, fade and blur together (`CoachCardGrow`). A picture taken or chosen: the page gives way to it at once,
   the frame flies to the box's thumbnail, and the card hands over without fading over it (`closesInstantly`).
   A touch outside closes it and goes no further, as a menu's does.
2. **Over the keyboard's place, the keys held** (`CoachKeyboardHold`, `CoachAttachOverlay`). iOS 27 draws the
   system keys outside the app, over every window of it: on an iPhone the card was cut by them (the athlete's
   recording, 2026-12-20), and no window level, popover or screen snapshot gets past that. So when the card opens with
   the keyboard up, an unseen field takes the focus with an empty input view (`CoachEmptyKeyboard`, the keyboard's
   backdrop at its last height): the keys give way to it in place, at once, and the box never moves. The system puts
   that view in `UIRemoteKeyboardWindow`, the app's own layer over the keyboard's place, and the card is laid there,
   over it. Closing the card by a touch outside, back to typing, or once a session or a photo is joined gives the keys
   back the same way; the thread's drag takes the empty keyboard down as it takes the keys. Without a keyboard, the
   card stands in the text-effects window. No private call: windows are found among public lists, by class name.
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
- Beside the menu, the keys are not seen while it is open (ChatGPT shows them): the empty keyboard's backdrop stands
  there. Nothing public draws over the system's keys.
- The card is laid in system windows found by class name and by where the system put the empty keyboard. If a later
  iOS changes them the card still opens, possibly under the keyboard: check on an iPhone at each major iOS.
- The card is hosted outside the SwiftUI tree: its state and actions are passed in.
- Not built: several photos at once, the camera's flash.
