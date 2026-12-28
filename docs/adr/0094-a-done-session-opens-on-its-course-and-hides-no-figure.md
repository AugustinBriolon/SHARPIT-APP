# 94. A done session opens on its course and hides no figure

Date: 2026-12-27

## Status

Accepted. Amends [0087](0087-the-new-pages-take-the-shipped-look-and-one-system-bar.md).

## Context

The athlete found the page of a done session confusing: five figures out of six were buttons and looked like the sixth, and the kilometres and the other figures stood behind a door and a fold. They then sent a recording of another app's page and asked for its design and its features to inspire ours.

## Decision

- **The course alone heads the page** (`SteelDoneHero`), with one button to see it whole. A session without a course opens on its sentence.
- **The parts come in order of need, a sport at a time** (`SteelDonePart`): what the athlete has to say, what the coach says, then what that sport is looked at for (a swim's sets and lines, a lift's exercises then the body, a hike's relief, a run's zones, lines and kilometres, a triathlon's legs before all), then the load and the rest.
- **The lines have their own section, « Tes graphiques », under the zones**: one at a time, chosen right above, and one button for all of them together.
- **How it felt is answered on the page** (`SteelFaceRow`): both scales are shown whole and one touch answers.
- **Nothing looks like a button when it has one answer**: « Comparée au plan » is plain words until there is another session to compare to.
- **Then the session in a sentence** (« Tempo, 7,4 km en 40:12. »), as Jour and Saison open, its sport's sign as tall as two lines of it; then its figures, which are only read.
- **A finger sideways reads the line, up or down it scrolls the page.**
- **A line has marks** (`SteelChart`): the athlete's own zones for heart and power, round values for the rest, and the time below.
- **The open map carries the line**: a finger on it walks the route. All lines also stand together on one page and answer the same finger.
- **The kilometres run down the page on the season's own line**: time goes down, speed goes right, warm where it was fast, with what each one cost beside it.
- **The zones are poured in one bar**, each told under it with its time, its share and the values it runs between.
- **A session is shared as a poster**: on its map, on ink, or with no background. It is a PNG, and Apple's map keeps its name on it.

A first version laid all this out as the recording did (sign over name over rows of small icons, pills on the map, tables with bars). The athlete refused it the same day: « copier-coller », no design of our own. A second kept the map and the line apart, with three rows of controls between them and a sign that floated over the streets: enlarging or adding pieces one by one had left no whole. A third unrolled the route into the line chosen, one drawing for both: it was refused too, the athlete wants the map to stay a map and the charts apart. **A reference gives what a page can do, never how it is laid out**: that comes from what the app already draws.

Left out: cards around each part and a badge out of 100 (our look has neither), the order of the lines set by hand, and what we do not measure: the heart in the minutes after the session, and the share of each muscle in a run.

## Consequences

- `SteelRouteDrawing` draws the route for Jour, the page and the posters; `SteelPosterStrip` slides the posters of a session and of the body.
- A session linked to the plan wears the plan's name, so its title is only edited in place without one.
- The map of the head is asked from Apple once per launch, beside the smaller one of Jour.
