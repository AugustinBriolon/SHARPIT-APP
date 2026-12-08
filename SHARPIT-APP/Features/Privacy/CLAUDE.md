# Consent and privacy

Feature notes, loaded when working in this directory. Repo-wide rules live in the root `CLAUDE.md`.

**Consent.** `AccountGate` sits between `AuthGate` and `RootView`. A new account meets the
consents inside the onboarding, as its step just before Sources; the legal wall
(`PrivacyConsentWallView`, the web's `/consent`) stands only in front of an athlete already
onboarded. CGU, Politique de confidentialité and the health consent are required together (the
server refuses one without the other), AI processing is optional; the wizard's « Tout accepter »
ticks every line shown, since the first week needs AI. The unofficial-sources acknowledgement is
not asked on the iPhone (2026-12-08): it covers Renpho only, linked from the web. The wizard adds
« Suggestions Apple Intelligence » where the model runs, kept on the iPhone (`docs/adr/0054`). The wall's
reason and the version in force come from `/api/v1/privacy/consent` (`V1PrivacyConsents.wallReason`
mirrors `needsLegalConsentFromProfile`), so a new version of the documents brings the wall back
without an app release. The documents are the web's published `/terms` and `/privacy`, opened
in-app (`LegalDocumentSheet`) — never a bundled copy. Paramètres → Confidentialité & conditions
changes each consent; withdrawing health reports to the gate through the environment and the wall
stands again. It also deletes the account (`/api/v1/privacy/delete`: data, provider access and
the Clerk identity, then a local sign-out; the server e-mails a confirmation). A subscription that
still renews is named in the confirmation, with the App Store's subscription sheet one tap away:
deleting an account cannot cancel it; Compte ends with an immediate sign-out.

Confidentialité › Tes données › « Exporter mes données » reads `/api/v1/privacy/export` (the web's
GDPR export: profile, consents, activities, plan, measures, never a credential, `PrivacyExportClient`),
writes it to a temporary `sharpit-export-<day>.json` (`PrivacyExport`, named by the day, never by the
athlete) and hands it to the system share sheet (`SharpitShareSheet`, `UIActivityViewController`,
`.sheet(item:)` — `ShareLink` needs its file before the tap). The row turns into its progress while
the server builds the file.

Confidentialité › « Assistants connectés » mirrors the web's Compte → Confidentialité et données (SHARPIT
ADR-167): `/api/v1/connected-assistants` lists the AI assistants reading through the MCP connector
(`ConnectedAssistantClient`, `ConnectedAssistantsStore`), each row « Utilisé pour la dernière fois le … »
and « Retirer » (or a swipe) after a destructive confirmation. The revocation waits for the server: a
404 drops the row, a 502 `revoke_failed` keeps it and says under the section to remove the connector in
the assistant too — never « access cut » when Clerk refused.

**Clinique.** The wall follows its mock-up (`docs/adr/0035`): « Avant de continuer », the consents
as lines under « Nécessaires pour utiliser SharpIt » and « Facultatifs, modifiables à tout moment »
(`ConsentLabel`: what it is, what it covers), « Tout accepter » (ticks every line and saves) over
« Continuer avec ma sélection » (the required three ticked). `SharpitScreenDemo consent` shows it.

The settings page is never redacted while the consents are read: its words are static, only the
switches wait (disabled) for the server.
