# Analyses de sang

> Written while the first design stood. What it says of data, server routes and rules holds; what it says of a page's layout does not: the pages are in `SHARPIT-APP/Steel/` (`docs/adr/0103`).

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

*No card around a group. The mock-up's evolution chart with marker chips on the list is not built: a marker's history opens
on its own page.

**No model reads a report (`docs/adr/0055`, 2026-12-08).** Apple's on-device model, given rows the
aliases miss, took serum iron for ferritin and invented a value on a date line: a missed label
becomes an alias, and a lab's lead words (« Numération des », « Dosage de la ») are dropped before
matching (`BloodReportParser.analyteFirst`). `labelsLabsPrintOtherwiseAreReadAndLookAlikesAreNot`
holds what must be read and what must not.
