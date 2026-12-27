# 95. A toast tells one story, from start to end

Date: 2026-12-27

## Status

Accepted. Amends `docs/adr/0050`: the end of a sync is said.

## Context

A sync showed « Synchronisation… », then nothing: the athlete could not tell a pull that landed from one that had been given up (their remark, 2026-12-27). A failure came as a red triangle that replaced the spinner in one frame, and read as a second toast. They asked for a single toast that loads, then turns into its outcome, as the system's own do.

The same day the server refused the app for five minutes. Each session deleted from the plan read every page again, 26 requests; six deletions passed the limit of 300 in five minutes, and every page then said it had failed.

## Decision

- **One pill per story.** `begin` opens it, `settle` ends it in the same place. The open ring closes, then a check or an exclamation mark is drawn in it; the words change by a blur and the glass takes their width. A failure shakes its mark once. Under Reduce Motion, only fades.
- A ring turns for 0.7 s at least: closed at once, it read as a flash.
- **The end of a sync is said**, « Synchronisé », for 1.8 s. A pull refused because one had just run counts as landed: the data is up to date. A pull left on the way says nothing.
- Swept away, or replaced by something newer, a success stays unsaid; a failure is always said.
- Success and failure carry the same two marks everywhere; only a toast that tells a fact (`.info`) keeps its own symbol.
- **The plan is read again once the athlete has stopped for three seconds**, not after each change: the change is already on screen. A refused change is read back at once, and so is a waiting one when the app is left.

## Consequences

- Six deletions in a row cost one reading of the pages instead of six.
- The reminders and the iPhone calendar follow a change three seconds later than before.
- `0050` feared that every pull would end on « Synchronisé ». Pulls the app starts itself run at most every fifteen minutes, so the word stays rare.
