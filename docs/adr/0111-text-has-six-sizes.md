# 111. Text has six sizes

Date: 2026-12-30

## Status

Accepted. Replaces the sizes of [ADR 0047](0047-a-title-stands-out-by-its-size.md); its rule stands: a title stands out by its size.

## Context

Text was written in about seventeen sizes between 12 and 34 pt. A page's sentence was drawn at 23 pt on some
pages (Semaine, Santé, the journal) and at 26 on others (Jour, Saison, the coach), and its code gave a
third number: `SteelSentence` and `GlassWord` drew 88 % of the size they were given.

Two ramps were laid beside the app on twelve pages, in French. 12, 14, 16, 19, 22, 30 kept the tokens of
ADR 0047 but set the pages' sentences further apart, at 22 or 30, and broke several over two lines.

## Decision

The athlete chose six sizes (2026-12-30):

| Size | For |
| --- | --- |
| 34 | A moment: the first pages, a gauge |
| 26 | A page's sentence, the figures under it |
| 19 | A section's title |
| 16 | A row, a button, what is read |
| 14 | A note |
| 12 | A caption |

- A figure alone on its page is larger, from 40 up, as before.
- `SteelSentence` and `GlassWord` draw the size they are given.
- `SharpitTypography`: page title 26 (was 30), section title 19 (was 22), verdict, data and unit 19.
- The pictures to share, and glyphs, keep their own sizes.
- `SteelLayoutTests` fails on any other size.

## Consequences

- Every page opens at the same size. A sentence that was at 23 may take one more line.
- Notes grow from 13 to 14, and a few wrap.
- The web design system still names the old sizes (page 30, section 22): it is to follow.
