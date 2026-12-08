# 54. Apple Intelligence suggests on the iPhone, and Siri names what Spotlight holds

Date: 2026-12-08

## Status

Accepted.

## Context

The athlete asked where Apple Intelligence could improve SharpIt, with their consent and a UX that
fits. The audit (`docs/audits/2026-12-08-apple-intelligence.md`) ran Apple's on-device model on a Mac
against small golden sets (`docs/audits/apple-intelligence-evals/`):

- a meal description into dishes and grams: 0/6 right (a dropped wine, a Big Mac split into 530 g of
  parts, a banana at 0 g) — the server's estimate stays;
- a night's figures into a sentence: no invented number, but nothing added to our own copy;
- a coach-memory note into its kind (trip, injury, constraint, preference, note): 9/10 on two runs,
  about one second, once each kind is defined in one line.

In the app the kind of a memory entry is chosen before anything is typed (« Que veux-tu dire au
coach ? »), so a model cannot preselect it. What goes wrong instead is an injury, a trip or a
constraint written as a plain « info pour le coach »: it then carries no dates and no effect on the
plan. The athlete chose to offer a move to the right kind (2026-12-08).

The iOS 27 SDK also offers `PrivateCloudComputeLanguageModel`, Apple's server model with a per-user
quota; it needs a managed entitlement Apple grants on request. It is not used here (audit, lot 3).

Writing Tools appear on every text field of a device with Apple Intelligence, including fields where
a rewrite breaks a figure, an e-mail or a code.

## Decision

- **A free note may be moved to a kind with its own form.** In a new « info pour le coach » or
  preference, once the athlete pauses typing (0.7 s, 20 characters at least), the on-device model reads
  the note (`OnDeviceNoteKindSuggester`). When it reads an injury, a trip or a constraint, a line under
  the field says so — a « suggéré » status pill, « Ça ressemble à une blessure » — with one outline
  button, « La noter comme blessure », which pushes that kind's form with the words carried over as the
  note. Nothing moves without the tap; a preference or a note read as such shows nothing.
- **Off until the athlete says yes, on this iPhone only.** The note never leaves the device, so this is
  not the server's AI consent. The first time a note is long enough on an eligible iPhone, the form asks
  once: « Ranger tes notes avec Apple Intelligence ? », what is read and that nothing is sent,
  « Non merci » / « Activer » (`NoteSuggestionsConsent`). The answer lives in `UserDefaults`
  (`OnDeviceSuggestionsPreference`), is changed under Réglages › Confidentialité › Traitements
  optionnels (shown only where the model runs), and is wiped with the account's local data.
- **Unavailable is silent.** An ineligible iPhone, Apple Intelligence off, a model not ready, iOS
  before 26, or a failed generation: no question, no line, no error.
- **Siri names what Spotlight holds.** `SharpitPageEntity` (`IndexedEntity`) is a Spotlight entry —
  a session planned, a session done, a goal; a title, a sport and a day, never a health figure — whose
  identifier is the page's link. Each searchable item carries its entity; `SpotlightEntryStore` keeps
  the entries so Siri resolves one offline; `OpenSharpitPageIntent` opens it through the link inbox
  (« Ouvre \(séance) dans SharpIt »). The session drawer and the activity page declare their entity on
  screen (`appEntityIdentifier`, iOS 18.2+). « Verdict du jour » shows its headline and session as a
  snippet under Siri's words.
- **A field's keyboard decides Writing Tools.** Every field sets its keyboard through
  `sharpitKeyboard(_:)`: a number, decimal, e-mail, phone or URL keyboard turns Writing Tools off. The
  meal description keeps a text keyboard but refuses them too (`sharpitQuantityProse()`), its words
  carrying the quantities the server parses.

## Consequences

- The model runs only on a device: the iOS simulator answers « available » and then refuses to
  generate (`Simulator is not supported`). The screen demo `coach-note-on` stands a stub in for it;
  `coach-note` shows the consent. The real reading must be checked on an iPhone.
- The prompt is the evaluated one; a change to it, the schema or the OS is re-run through `tag.swift`
  before it ships, and on 50 real notes before the acceptance rate is trusted.
- Siri phrases and the snippet were compiled but not spoken to Siri: that needs a device.
- No new data leaves the iPhone, so App Privacy is unchanged.
