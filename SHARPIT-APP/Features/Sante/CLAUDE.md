# Santé

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Santé.** The athlete's health as a check-up (`SanteView`, SHARPIT ADR-053), ranked by what
matters most. It follows its mock-up (`docs/adr/0035`): « Santé » in the bar's row
with « Partager » and « + » (a blood test, the weight target). `SanteHero` is three rings between
hairlines — the biological age (a lock that opens the paywall below Pro), the markers in their
norm, the VO₂max. Only the middle ring is a share (N of M markers); the age and the VO₂max are
closed rings, since neither is a part of anything, and a line under each says how to read it
(« 3 ans de moins », the norm's words) — a half-filled ring at an age equal to the civil one read
as half done (the athlete's call, 2026-11-14). Every change goes out through `SharpitRetry`. A status change (« Ça revient », resolve, monitor) shows on the tap and is put back with an inline error if the web refuses it; the other changes wait on their sheet, then read the zones again: the strategy is
the web's. Then
« Signes vitaux » (resting HR, HRV, sleep, VO₂max), « Corps » (weight with its target, body fat,
visceral fat, muscle) and « Au quotidien » (steps, breathing during sleep). Everything comes from
`/api/v1/health/overview` (`SanteStore`, kept whole in the response cache so the page paints
offline): each marker read against a published norm, its source named, and against the athlete's
own month — the app computes none of it; `SanteReadout` only words it. The drawer's curve follows the finger (`chartXSelection`: the nearest measure
and its date, a notch per measure) and draws itself left to right, its dots after, when a range
arrives.

*The document is
never copied or sent, and no test fixture holds a real report. « + » pushes the import, which closes on save. `BloodMarkerReadout` words every result, in the review and the history alike. Under the table, `BloodTestReadingCard` (`BloodTestReadingStore`, `GET /api/v1/blood-tests/{id}/reading`,
SHARPIT ADR-129) shows the sourced training reading — the server's findings, doctor-worthy ones
first — or `SharpitProTeaser` below Pro; it says nothing when the read fails, under real values.

**Zones sensibles, Clinique.** The list follows its mock-up (`docs/adr/0035`): « Signaler une zone »
in the bar, the count under the title (`SensitiveZoneReadout.count`), « Question du jour » in a
bordered card (the zone that asks; « Faire le point » opens its check-in, since the server takes a
reading and not « mieux / pareil / pire »), « Ce que ça change à ton plan » (each open zone's strategy
detail behind a bar in its status tone), « Ouvertes » (the strategy as a pill, the last eight readings
as bars, « gêne 2 / 10 · en baisse » — the trend from the last two readings, `standing`), « Résolues »
(a check, « résolue en juin »), then the body overview.

*The bar keeps the deletion. The mock-up's « depuis mars » and « prochaine » figures
are not shown: the app holds neither a trend per test nor a next date.

**Second pass (the athlete's call, 2026-11-15).** The bar holds « Partager » and the weight target
only (a blood test is added from « Analyses de sang »). The biomarkers table lists five results,
those outside the lab's range first (`SanteReadout.leading`), then « Voir les N biomarqueurs ». A
marker's line opens with its glyph. « Partager » opens
`SanteShareSheet`: ready-made cards (`SanteShareCard.available`: bilan, biological age, VO₂max,
markers — only what the overview holds), one a page, sent as an image (`ImageRenderer`, light), or
the figures as text. Zones
sensibles no longer opens on « Ce que ça change à ton plan »: each open zone carries its own effect
in two lines, the rest on its page.

*« Ajouter une pesée » is not built: the app
writes no weight. Analyses de sang follows « A-Sang-Liste »: the disclaimer under the title,
« Évolution » as one marker's curve over its lab bounds with a chip per followed marker (the curve
opens its history), then « Analyses » with the count, a line per report.

**Share cards, posters (2026-11-15).** Three cards at most — markers in their norm, biological
age, VO₂max — each an ink poster: the brand, the day, one ring in the pillar's hue with the figure
inside, its meaning under it (`SanteShareReadout.reading`); the summary adds resting heart rate,
HRV and VO₂max as three facts. Fixed colours, so the image is the same in light and dark.

**Order and colour (the athlete's call, 2026-11-16).** Under the hero: « Tendances », « Aujourd'hui »,
« À surveiller », then the markers. « Aujourd'hui » is a ring strip like the hero's (`SanteDayState.Tile`
carries its pillar, glyph and fraction; « Effort visé » closes once the band is reached, the day's
strain not being in the payload). « À surveiller » is one plate in the watch status' hue, a dot a line.

**Aujourd'hui as gauges, À surveiller as lines (the athlete's call, 2026-11-16, later that day).**
Rings under the hero's rings read as the same section twice, and the tinted plate as a warning box. « À surveiller » is lines on the sheet, each behind a bar
in the watch hue, as the weekly review's « À retenir ».

**« Aujourd'hui » paints with the page (the athlete's remark, 2026-11-21).** It used to come in after
the rest, once `/api/v1/today` answered, and push the tables down. `SanteStore` now opens on the day
Résumé kept (`DayReadCache.lastKnown`); with none, the section holds its place drawn redacted
(`SanteDayState.placeholder`) until the read answers, and goes only if it fails with nothing kept. Written without Xcode: not built or seen yet.

**The exercise sheet's body (the athlete's call, 2026-11-28).** The zone picker and the zones page draw
`MuscleFigure` — the body map of an exercise's « À propos », muscle by muscle — instead of the two plain
silhouettes; the athlete preferred it. A marked zone fills the muscles under it on its side, in the
mark's tint (`SensitiveZoneBody.muscles(of:on:)`). One body for everyone: the spots no longer move with
the declared sex. `everySpotSitsOnTheBody` checks every spot lands on a muscle or the skin.

*`MuscleFreshnessStore` reads `/api/v1/muscle-freshness` (SHARPIT ADR-151: the web
computes every figure, from strength sets and endurance TSS) and keeps today's answer. Free.

**Ton mot sur un muscle (SHARPIT ADR-158, 2026-11-30).** On today's Fraîcheur musculaire, a muscle's
row opens « Comment le sens-tu ? » — Frais 100, Un peu fatigué 70, Fatigué 50, Très fatigué 25 — and
« Revenir au calcul » once set (`MuscleFreshnessStore.adjust`, `PUT /api/v1/muscle-freshness`). The
server holds it 48 h, then computes again; the row reads « · selon toi » meanwhile, and the plan spares
the muscle. A past day only reads.

**Âge biologique v2 (SHARPIT ADR-166, 2026-12-01).** The hero's age ring pushes `BiologicalAgeView`:
the age over the civil one, « Confiance faible / moyenne / élevée » (`confidenceBand`), « Sur quoi il
repose » — one line per `contributions` entry (VO₂max, PhenoAge, resting HR), its signed effect
(« −7,3 ans », « +1,2 an »), the reading's day and its share when under 1 — then « Pour l'affiner »,
the `missingBloodMarkers` by their catalog names, and the estimate-not-diagnosis line. The new fields
are optional strings, so an older payload or an unknown key still decodes. The blood catalog carries
`albumin` (g/L) and `crp` (mg/L) so an import can feed PhenoAge.

*Question sheets open at their content's height
(`sharpitFittedDetents()`); one that saves on each answer says « Enregistré » in its own toast.

*SHARPIT-WEBAPP ADR-214 reads
the moments.
