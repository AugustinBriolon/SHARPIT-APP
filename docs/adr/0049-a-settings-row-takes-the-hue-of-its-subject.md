# 49. A settings row takes the hue of its subject

Date: 2026-12-03

## Status

Accepted. Amends ADR-035 for Paramètres and its sub-pages (« a row's glyph is plain ink, no tile »).

## Context

The athlete found Paramètres and its pages bland: black glyphs on white, where every other screen
names its subjects by a hue (pillars, sports, ADR-043). The rule that produced it was ink-only rows.
Two more things read from the screens: « Ton profil » was one row among five, and Notifications listed fourteen switches in one section.

## Decision

- A row's glyph sits on a 30 pt squircle tile in the hue of what the row governs
  (`SharpitSettingsTone`, drawn by `SharpitSettingsGlyph`): training set-up in the hue of the sport
  practised first, the coach purple, goals the recovery green, foods the nutrition orange. Two
  subjects no pillar names get a hue of their own, kept beside the type: data (Connexions, Pages et
  widgets) and alerts (Notifications). The app's own chrome — language, appearance, density,
  privacy — stays on the neutral tile. Titles and values stay ink.
- The glyph is the hue with a quarter of ink. Alone, lime, orange and the bike's amber measured
  2.1–2.5:1 on their tile in light mode; with the ink every tone is at 3.4:1 or more.
- Paramètres opens on who the athlete is, as the system's settings do: the face, the name, and
  under it age · height · sports (the e-mail while the profile holds none). A white card like the
  others. A first draft put it on a wash with the tier pill; the athlete turned both down the same
  day. It replaces the « Ton profil » row and the pill in the bar; « SharpIt Pro » says the tier.
- Notifications groups its kinds by what they speak of — « Ta journée », « Tes séances », « Journal
  et sommeil », « Écran verrouillé ». Every row takes an SF Symbol on the alerts' tile: the first
  draft put a notification's emoji on some rows and a glyph on others, and the athlete turned the
  mix down (2026-12-04).
- The tile follows the iOS Settings grid: a 30 pt squircle, corner 0.235 of its side, the symbol
  fitted into a box of 0.6 of it (`resizable` + `scaledToFit`), so wide and narrow symbols fill the
  same area. A row is laid out side by side (`SharpitSettingsRowLabel`, and `SharpitListLabelStyle`
  for every `Label` in a settings list): a `List` label keeps its icon in a column of fixed width,
  which cut a tile grown with the text on its leading side.
- Sub-pages take the same tile through `SharpitRowIcon.tile(_:tone:)`.

## Consequences

- One component carries the change; no page draws its own tile.
- A cyclist's training rows and the bike's amber sit near the alerts' orange-red: told apart by
  glyph and group, not by hue alone.
- The two local hues are not in the web's tokens. They move there if the web takes the same rows.
- No motion was added: a settings row is opened many times a day.
