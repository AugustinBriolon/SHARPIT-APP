# Shell

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Shell.** `RootView` holds what the whole app shares (Pro, the toast, reminders, the notification primer, links) around `SteelShell`, whose bar has Jour, Semaine, Saison, Santé and the coach. A link, a notification or a widget speaks to `ShellRouter`; `SteelShell` listens and opens the page.

*Turning the wheel writes the
mode, held until changed — no description, no length, no button, and no date on the chip (the
athlete's call, 2026-11-21: the mode is kept day by day). `ActivityStatusStore` shows the newest
write's answer only and falls back to the last store the server confirmed. On a past day of Résumé the chip
and the drawer carry that day (`day:`): they read it from `/api/v1/activity-status/days` and set it
after the fact (`apply(status:on:)`), leaving today's mode alone (SHARPIT ADR-150).
