# 106. The sources are put in order on their own page

Date: 2026-12-29

## Status

Accepted. Replaces the roles « Principale », « En renfort » and « Ignorée » of « Tes sources ».

## Context

Under the sources, « Pour chaque donnée, qui parle d'abord » opened a menu in a menu to give each source a role. The
athlete did not like the text there, and asked for a page of its own with lists to drag. They approved the mock-up.

## Decision

- « Tes sources » keeps one line, « Ordre des sources », naming who comes first. It shows once two linked sources feed the
  same kind of data.
- The page has one list per such kind. A row is moved by its handle: its number and what it does change with its place.
- A line, « Non lues », shows while a row is held or when something stands under it. What is under it is not read.
- The order is sent whole as the row is dropped (`setOrder`, SHARPIT-WEBAPP ADR-247), shown at once, and put back if refused.
- Strava first in the sessions reads « Fait foi si elle arrive d'abord ». The server never lets Strava replace a watch's
  measure, since the coach reads sessions they share: « Fait foi » alone would promise more than it does.
- The drag is the one of the exercises, taken out of `SteelOrderList` into `SteelDragColumn`.

## Consequences

- The app needs the server that knows `setOrder`: it was released first.
- Leaving the iPhone's calendar out of « Calendrier » no longer unlinks it: its times are not read, and sessions are still
  copied into it. It is let go from its tile, as every source.
- VoiceOver moves a row by adjusting its handle, up or down.
