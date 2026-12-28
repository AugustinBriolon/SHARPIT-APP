# Training thresholds

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

*« Proposition depuis tes records »
(`ThresholdSuggestionCard`) shows `GET /api/v1/athlete-profile/apply-estimates`'s `changes` — the
stored value beside the proposed one, both worded by the server, « Hausse / Baisse / Nouveau », each
kept or left out with `SharpitKeepToggle` — and « Appliquer » (« Appliquer (n) » when some are left
out) posts `{ fields: [...] }` (`V1ThresholdField`; the server writes only what it still proposes,
and answers 400 with `reason` — `no_estimates`, `unchanged`, `nothing_selected`, worded by
`V1ThresholdApplyRefusal`). It is a write like the others: the kept estimates show in the profile and
the fields on the tap (`AthleteProfileStore.show`, `V1ThresholdApplyPreview.patch(for:)`), wait for a
value being typed (`settle`), go out through `SharpitRetry`, and `AthleteProfileStore.refresh` reads
the profile and its threshold history back; `revision` then resets the form to the stored values. Thresholds a watch synced on the web say so in the line above the cards (« Importés de ta montre … »);
the app imports none itself (`docs/adr/0013`). Each discipline is one white card of rows — name and
meaning left, the figure typed in place right — never a coloured tile or a boxed field.

*The mock-up's power-zones bar is not drawn: the profile carries
the thresholds, not the zones.

*The
mock-up's wear — kilometres per shoe, chain and tyres — is not drawn: the app holds a capability
inventory, no mileage per item.

**Matériel, drawn (the athlete's assets, 2026-11-24).** Each line opens on its item's drawing
(`EquipmentThumb`: `Assets.xcassets/Equipment/<item id>`, 264 px, a rounded tile on white) — all
twenty-three; an item added without a drawing falls back on its glyph on the neutral tile. The drawings are opaque on white, so the tile stays white in dark
mode. The page fills from the kept profile on its first frame (`docs/adr/0038`).

**Matériel, switches (the athlete's call, 2026-11-24).** This replaces « Oui » / « Non » and the three
venue chips described above. Every line of the kit ends on the system's switch (`EquipmentLine`).
Under « Musculation », where the athlete lifts is two switch lines — « Accès à une salle » and
« Entraînement à la maison » — mapped to the wire's `gym` / `home` / `both`
(`StrengthVenue.training(inGym:atHome:)`); neither is `bodyweight`, said in one line under them, never
a third choice: the chips read as if a gym ruled bodyweight work out. `ScreenSnapshotTests` pins the
section (`equipment-strength`).

*The gym is not asked here: it is
Matériel's venue. The coach reads the week and the Gate warns against it; an athlete sets it once, so
there is no « read it from what the coach knows » step. The page stays locked until the server's
profile is in (or one is kept on the iPhone): `trainingAvailability` is replaced whole on PATCH, so a
week saved without the stored one would erase it — `setTrainingAvailability` sends every field for the
same reason, and the onboarding changes intensity and days in place rather than rebuilding the object.

*Applied, the profile is read again and the cards show the new value. The
protocols and the result are the server's; the app never computes a threshold.
