# 78. The zone screens are rebuilt on their mock-ups

Date: 2026-12-19

## Status

Accepted

Supersedes [ADR 0077](0077-a-zone-is-reported-on-one-page.md) (the athlete did not like its look). Pairs with
SHARPIT-WEBAPP ADR-214 (a zone reading says when it was felt).

## Context

The athlete rejected the one-page report of ADR 0077 on the phone (« super moche ») and asked for every zone
screen — report, read, edit, follow up, close, delete — redrawn as mock-ups first, in Liquid Glass. The canvas
« Zones sensibles — refonte des écrans » holds the eight approved screens; three comments changed them: the kind as
four tiles, a reading tied to a session, and plain words for what the athlete could do.

## Decision

1. **List** (`SensitiveZonesView`): the question owed is answered on its card — a touch on the staircase opens the
   check-in at that figure; open zones as a dot in the strategy's tint, name, kind and trend, a sparkline and the
   figure; resolved ones with a check; « Signaler une zone » floats in glass at the foot.
2. **Report** (`SensitiveZoneFormSheet`, new): « Où as-tu mal ? » over the whole body, Face/Dos in glass, a glass
   search field for a part off the body; a touch raises the details — the body with the zone, four kind tiles
   (`ZoneKindGrid`, « Douleur » ahead), the staircase, a glass button that says what it records.
3. **Check-in** (`ZoneCheckinSheet`): « Comment ça va ? », the figure against the last one (marker and delta), when
   it was felt (`PainMoment`), the session it follows — the latest one tied on « pendant » / « après », changeable
   and untied by a cross —, what the athlete could do in three words (`ZoneCheckinImpact`: Rien changé, Adapté ma
   séance, Dû arrêter). A session's page opens it on « après » with that session.
4. **Detail** (`SensitiveZoneDetailView`): the zone on the body, the figure and its trend, the curve against the 5/10
   line, what the plan does — the said moment named when it decided (`ZoneAlarmReadout`) —, every point with when
   and after which session; « Faire le point » in glass; edit, watch, resolve and delete behind « … ».
5. **Edit**: a list — where, kind, name, notes, plan switch — and « Supprimer la zone », confirmed. The level is not
   edited: a new figure is a dated check-in.
6. **Resolve** (`ZoneResolveSheet`): the quiet readings as bars, « Marquer résolue » or « Pas encore ».

Demos: `SharpitScreenDemo zones`, `zone-detail`, `zone-checkin`, `zone-edit`, `zone-report`, `zone-report-filled`.

## Amendment (same day, the athlete on the phone)

- « Signaler une zone » is the « + » in the bar, no longer a floating button; the detail's foot is « Faire le point »
  only, « C'est résolu » staying in « … ».
- Picking a zone moves one body, never two drawings cross-fading (the athlete, twice: « pas fluide », « zoom puis
  dézoom »). `ZoneBodyStage` draws the body once at its full height; its stage height, its camera (scale and
  offset that centre the zone) and its frame (corner radius, hairline) animate on one critically damped spring
  (`ZoneStageMotion.spring`, 0.55 s), so the move is continuous, interruptible and reversed by the way back. Every
  spot stays in place on both steps and the idle rings only fade (`showsIdleSpots`): swapping buttons for plain
  marks recreated them and made the picked one blink. The tile stands where it ends from the first frame (« le cadre
  arrive de trop bas », the athlete): only its hairline fades in and the camera reframes the body inside it; the body
  outside the tile is a second copy on the same spring that only fades. The questions rise 0.08 s behind. A white tile: on the grey one the head, drawn in that grey, vanished.
- « Supprimer » is red in « … » and asks in its own small sheet (`ZoneDeleteConfirmation`: red action, « Garder »,
  and « Marque-la résolue » to keep the history), not a system action sheet.

## Consequences

- Deleting a zone goes to `DELETE /api/v1/physical-notes/{id}`, which now takes the engine's mirror with it.
- Seen on the iPhone 17 simulator on every demo; touches could not be sent to the simulator this session, so the
  gestures are checked on the athlete's iPhone.
