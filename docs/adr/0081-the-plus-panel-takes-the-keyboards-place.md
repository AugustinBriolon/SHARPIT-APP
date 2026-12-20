# 81. The « + » panel takes the keyboard's place

Date: 2026-12-20

## Status

Accepted

Amends the coach's « + » card (Features/Coach/CLAUDE.md, « The « + » joins what words cannot »): the card over the
box is gone.

## Context

The « + » opened a card hanging over the composer, and its photo lines opened the system camera or picker. The
owner asked for ChatGPT's integration: the « + » replaces the keyboard with the camera and the photos, and the box
never moves. The owner also settled the split between the « + » and the lines over the box: one action is never
shown twice on one screen, and the starting points, gone once a conversation runs, stay reachable.

## Decision

1. **The panel is the keyboard.** `CoachPanelKeyboard` is an unseen `UITextField` whose `inputView` is the panel
   (`CoachPanelInputView`, a `UIInputView` in the keyboard's style, hosting `CoachAttachPanel`). « + » gives it the
   focus: the system swaps the keyboard for the panel on its own animation, the box riding as it does on the keys.
   A touch in the box, or the « + » turned to a cross, gives the keyboard back; the thread's tap or drag takes the
   panel down as it takes the keyboard. Its height is the last real keyboard's (`CoachKeyboardHeight`), so the box
   does not move by a point. Messages and ChatGPT do the same; a SwiftUI view laid under the box could not follow
   the keyboard's interactive dismissal.
2. **What it holds.** A strip — the camera, then the library's 24 newest pictures (`CoachRecentPhotos`) — then
   « Toutes les photos », « Une séance prévue », « Une séance faite ». Once a conversation runs, « Demander » lists
   the starting points under them. On an empty thread they stay over the box only, and leave it while the panel is
   up. A session to pick is the panel's second page, swiped back.
3. **The photo library is asked for, from the strip only.** Seeing the newest pictures needs read access
   (`NSPhotoLibraryUsageDescription`: the one touched is sent to be read and not kept, the others stay on the
   iPhone). The question comes from the strip's own tile « Voir mes photos ici », never on opening; limited access
   shows the chosen pictures; a refusal leaves the camera and « Toutes les photos » (the system picker, which needs
   no access). A picture touched goes through the one-time sending notice (`PhotoSource.recent`) as the others do.

## Consequences

- App Review 5.1.1: a new permission with its purpose string; photos were already declared as collected (ADR 0079).
- The panel is hosted outside the SwiftUI tree: it gets its state and actions passed in, and its appearance from
  the window's override.
- Not built: a live camera preview in the strip's first tile, several photos at once.
