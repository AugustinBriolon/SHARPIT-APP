# 46. Home-made controls take Liquid Glass

Date: 2026-11-29

## Status

Accepted. Widens ADR-041 (« Liquid Glass is chrome only »): controls now take it too; content
surfaces still do not.

## Context

The app's own controls — the rows of choices (`SharpitSegmentedChoice`, `SharpitSegmentedControl`),
filter chips — drew a flat grey tile while the system's controls around them were glass on iOS 26
and later. The athlete asked that home-made components read « iOS 27 friendly », with the system's
material, in as many places as fits, starting with Fraîcheur musculaire's state filter.

## Decision

- A control's track is Liquid Glass (`sharpitGlassTrack(in:)`): both segmented controls share it,
  and the coach memory's filter chips use it for the kinds not chosen.
- The chosen option stays an opaque ink capsule sliding over the glass: glass on glass blurs the
  label, and ink still runs the interface.
- Content surfaces — cards, rows, sheets — stay `sharpitSurface` / Clinique: glass is for what the
  finger works, not what the eye reads.
- An empty list says it is empty, and that nothing is wrong when that is the news
  (`SharpitAllClear`: a check on a glass disc, a sentence, what would fill it) — never a blank sheet.
- Reduce Transparency draws the flat tile the glass replaced.

## Consequences

- Every screen using the two segmented controls changed at once (14 places), without call-site edits.
- New home-made controls start from `sharpitGlassTrack`, not `SharpitColor.tile`.
