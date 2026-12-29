# Paramètres

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

*Off, it disappears everywhere it shows: the
Résumé chip or card, the page, the Santé tab, the home-screen widget (a placed widget says it is
hidden, `WidgetFeatureOff`); its data is kept. `FeatureStore` in the environment (`\.features`)
holds the choice, saved to the account (`featurePrefs` on the profile, merged server-side like
`notificationPrefs`), applied at once and put back if the save fails; the last choice is kept in the
widget snapshot so the app opens with the right tabs.

**Sous-pages, Clinique.** Notifications, Pages et widgets, Confidentialité, Priorités, Langue,
Densité and Retour are large-titled sheets of lines (`sharpitGroupedList`), a section opening on
its title; switches are the brand's lime, darkened as the mock-ups draw it (`SharpitSwitchStyle`). Rows keep their glyph tiles, which
the mock-ups do not draw.

*Priorités gives each source one control, its switch; which one leads is
its own line (« Source principale », a menu) shown once two are on, the leading source tagged
« Principale ».

**Superseded on 2026-12-29** (`docs/adr/0106`): the roles below gave way to an order, one list per kind of data.

**Tes sources (the athlete's call, 2026-12-14).** This replaces what the second pass says of
Priorités. The page is « Tes sources », opened from Connexions' « Quelle source pour quelle donnée »
(a chevron, as every line that opens a page). No switch, no « Principale » pill, no
« Source principale » line, and the footer is the class's description alone. « En renfort » on the
primary hands the lead to the next source on (`SourcePrefsStore.successor`); a class one source feeds
offers « Principale » and « Ignorée ».

*It reads « 38 % sur 24 h », not the
mock-up's « ce mois »: the budget is a rolling day (SHARPIT ADR-077). Hidden until the quota is read.

**Ton profil and Objectifs, in Paramètres (the athlete's call, 2026-11-25).** This replaces what is
said above about Compte's face and about « Objectifs » closing the sheet. No centred face, no tier pill (the bar of
Paramètres says it), no redaction: the rows stand and wait for the profile to be edited. « Objectifs »
is a page of the stack (`SettingsRoute.goals`, `GoalsView` on a `GoalStore` Paramètres owns); the
stack's path is a `NavigationPath` so a goal can be pushed from it. Plan still opens the same page
as a sheet.

**Hue by subject (the athlete's call, 2026-12-03, `docs/adr/0049`).** This replaces what is said above
about ink glyphs, the tier pill in the bar and the « Ton profil » row. No motion added.

**A hidden page sends nothing (the athlete's call, 2026-12-03).** The Journal turned off in Pages et
widgets silences its reminders: `DayCheckInReminderPlanner.wantedKinds(_:journalIsOn:)` returns none,
`RootView` reschedules when `features.prefs` changes, and Notifications drops the water and caffeine
rows (the section reads « Sommeil »). No other notification belongs to a page that can be hidden: the
server's pushes speak of sessions, the plan, the verdict and sources only (checked 2026-12-03).
