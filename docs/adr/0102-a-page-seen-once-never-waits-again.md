# 102. A page seen once never waits again

Date: 2026-12-27

## Status

Accepted. Extends `docs/adr/0038` (kept answers paint first) and `docs/adr/0048` (reads share one transport).

## Context

The athlete asked for an app with no wait at all. On their iPhone the launch profile showed no hang, and the app's own code weighed little on the main thread. What was left was the server: over three days, a median of 100 to 300 ms a read, 1.0 s for the day, 4.0 s for what the season falls short of, and 2 to 5 s for one read in twenty.

About fifteen stores already kept their last answer, each in its own way. The season's year and plan, the weekly review, the coach's memory, the nine weeks, the body's year of curves, the habits, the sources and an exercise's progress kept nothing: each launch opened them on « Je lis… », or on a page that filled as it was read.

## Decision

- **The transport remembers, not the stores.** `SharpitLastAnswer.load(store) { … }` runs a store's own `load` twice the first time: once over the answers kept on the iPhone (`recall`), without the network, then for real (`keep`). Every client already goes through `URLSession.sharpitData`, which is where both passes are answered.
- **A read with nothing kept throws `CancellationError`**, which a store reads as nothing: neither an error nor an empty list.
- **Recalled once per store.** After that, what it holds is as recent as the copy.
- **A copy follows every later read** of its address, whoever asks.
- **The shell recalls everything at launch**, before the first request, and the body once the launch is over: Santé stands before it is opened, at no cost to the server.
- **The year of sessions is asked for one way** (`lastYear`, whole months). It carried the second it was asked at, so two pages downloaded it twice and no copy could ever answer.
- **The watch no longer waits for the season's shortfall**, and the weeks beside the one shown are read together.

## The first figure of a launch

Timed page by page, one opening held the main thread whatever the machine did: an exercise's, for more than a second in the simulator. It was the first `RealityRenderer` of the process (237 to 777 ms) and its first scene (60 to 250 ms); the second ones take 5 and 10 ms. On the athlete's iPhone the whole costs about 230 ms, 150 of them the light, whose asynchronous initialiser works on the main thread there all the same.

RealityKit wants the main thread, so the cost is moved, not removed. `SteelMill.warm()` runs on a strength session's page, once it has come in and before an exercise is touched. Run at the end of the launch, it froze Jour for 251 ms eleven seconds after the opening, for everybody and every time: seen on the iPhone, never in the simulator.

## What is never recalled

- A write: refused while recalling.
- Consents and declared conditions: a whole list is written back from what is on screen, so it must be the server's.
- The coach's quota and whether this morning was answered: yesterday's answer would be wrong, not old.
- What a stale answer would do outside the page: the weight sent to Santé, the calendar turned on or off.

## Options considered

- **A cache in each remaining store**, as the fifteen before: a key, a write, a read and a test each, and the next store forgets.
- **`URLCache`**: a copy cannot be read without the session's token, and it does not leave with the athlete's data at sign-out.

## Consequences

- No request is added: the same reads leave, in the same number, less one download of the year.
- An old figure may stand for the time of one read, then change in place.
- Copies live beside the sessions already kept, leave with them at sign-out, and go after thirty days without being read again. An answer asked for before a sign-out is not kept.
- The very first opening of a page still waits for the server.
