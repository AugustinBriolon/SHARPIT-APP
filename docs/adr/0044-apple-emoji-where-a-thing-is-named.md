# 44. Apple emoji where a thing is named

Date: 2026-11-29

## Status

Accepted.

## Context

The journal's lines, the forecast's advice, the meals and the morning scales were all told by SF
Symbols in one ink: a supplement, a sauna and an ice bath read alike, and a list of signals looked like
settings. The athlete asked for Apple's emoji where they fit, the weather first, and every journal icon.
The session's feeling already used faces (`SessionFeeling.emoji`).

## Decision

- What is *named* — a food, the weather, the body, a habit, a feeling — is told by an Apple emoji
  (`SharpitEmoji`): the journal's whole catalogue, its amount presets, the forecast's figures and advice,
  an activity's temperature, the meals, the steps of the morning check-ins.
- What is *done* — a control, a navigation, a chart, a status — keeps its SF Symbol, and the tab bar and
  toolbars stay system symbols.
- No sky is guessed: an activity's weather carries a temperature only, so its emoji says cold, warm or
  hot, never sun or cloud.
- Pushes still carry none (the notification voice).

## Consequences

- A new journal signal must bring its emoji (`everyJournalSignalHasItsOwnEmoji`).
- Emoji render in colour in both appearances; a tile behind them keeps its group's faint hue.

## Amendment (2026-12-04): a datum is labelled by an SF Symbol

The athlete found the session's edit page cheap: every figure (duration, distance, pace, elevation,
heart rate), the notes, the day and hour chips and « Clé » opened on an emoji, beside the feeling's
large faces. A label in front of a measured value is not a thing being named; it is the name of a
field, and Apple's own Fitness and Health label theirs with SF Symbols.

- A figure's label, a field's name, a date or hour chip and a status take a small SF Symbol in slate
  (`SessionEditLabel`, `SessionEditChip(symbol:)`).
- Emojis stay where a thing is named: a feeling (the feeling's faces), a food, a habit, the body, the
  forecast's advice.
- A session's head reads the day and the hour; the end, the place, the temperature and a weather noted
  in words open in a drawer (`ActivityMomentSheet`) behind an info mark. The temperature line with its
  emoji is gone.
