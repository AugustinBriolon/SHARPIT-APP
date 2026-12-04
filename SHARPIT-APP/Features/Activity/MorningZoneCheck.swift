import SwiftUI

/// The next-morning check (web ADR-181): a zone that hurt after yesterday's session, asked again
/// once the night has passed. The push carries what the sheet shows — the zone, yesterday's
/// session, last evening's reading — so a tap opens it at once, without a read.
nonisolated struct MorningZoneCheck: Codable, Equatable, Sendable, Identifiable {
    let noteId: String
    /// Yesterday's last session: the answer is filed under it, as a post-session one.
    let activityId: String
    let zoneTitle: String
    /// « ta course seuil », as the pushes name it.
    let sessionName: String
    /// Last evening's reading, 0–10: the morning is read against it.
    let eveningSeverity: Int

    var id: String { "\(noteId)/\(activityId)" }

    /// The check a push carries, if any.
    static func from(userInfo: [AnyHashable: Any]) -> MorningZoneCheck? {
        guard let raw = userInfo["morningCheck"],
              JSONSerialization.isValidJSONObject(raw),
              let data = try? JSONSerialization.data(withJSONObject: raw)
        else { return nil }
        return try? JSONDecoder().decode(MorningZoneCheck.self, from: data)
    }
}

/// What the morning answer says about the night, as the server read the last two readings.
nonisolated enum MorningZoneOutcome: Equatable, Sendable {
    /// Not above last evening's, 5/10 at most: the zone is loaded progressively.
    case settled
    /// Two points or more above last evening's: the zone is protected today.
    case rose
    /// Neither: noted, nothing changes.
    case noted

    init(overnight: String?) {
        switch overnight {
        case "settled": self = .settled
        case "rose": self = .rose
        default: self = .noted
        }
    }

    var pill: (text: String, status: CliniqueStatus)? {
        switch self {
        case .settled: (String(localized: "Redescendue"), .good)
        case .rose: (String(localized: "Remontée"), .watch)
        case .noted: nil
        }
    }

    var sentence: String {
        switch self {
        case .settled:
            String(localized: "La douleur est retombée pendant la nuit. Ta séance du jour reste prévue, chargée en douceur.")
        case .rose:
            String(localized: "La douleur a monté pendant la nuit. On protège la zone aujourd’hui : rien qui la charge directement.")
        case .noted:
            String(localized: "Noté. Ce point rejoint le suivi de la zone.")
        }
    }
}

/// The words of the sheet, kept out of the view so they are tested.
enum MorningZoneReadout {
    static func title(_ check: MorningZoneCheck) -> String {
        String(localized: "\(check.zoneTitle), ce matin")
    }

    static func subtitle(_ check: MorningZoneCheck) -> String {
        String(localized: "Après \(check.sessionName) d’hier")
    }

    /// « 4/10 · modérée »
    static func evening(_ severity: Int) -> String {
        "\(severity)/10 · \(ZoneSeverityTint.caption(severity).lowercased())"
    }
}

/// The sheet a tap on the morning push opens: one question on the zone's 0–10 scale, against last
/// evening's reading, then what the answer changes. Follows its mock-up (2026-12-04): a white
/// sheet in ink, the status pill the one colour.
struct MorningZoneCheckSheet: View {
    let check: MorningZoneCheck
    var client: any PostSessionCheckInServing = PostSessionCheckInClient()
    let tokenProvider: () async throws -> String
    /// « Alléger la suite »: opens « Ajuster le planning » with the reason said.
    let onAdapt: (String) -> Void

    private enum Phase: Equatable {
        case asking
        case answered(severity: Int, outcome: MorningZoneOutcome, adaptFocus: String?)
    }

    @State private var selection: Int?
    @State private var phase = Phase.asking
    @State private var isSaving = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.bottom, 22)
                switch phase {
                case .asking: question
                case let .answered(severity, outcome, _): answer(severity: severity, outcome: outcome)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 30)
            .padding(.bottom, SharpitSpacing.lg)
            .animation(SharpitMotion.reveal, value: phase)
        }
        .background(SharpitColor.card)
        .cliniqueSheetCross { dismiss() }
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            CliniqueSheetTitle(MorningZoneReadout.title(check))
                .fixedSize(horizontal: false, vertical: true)
            Text(MorningZoneReadout.subtitle(check))
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                .foregroundStyle(SharpitColor.slate)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 22) {
            eveningRow
            CliniqueScale(
                title: String(localized: "Douleur"),
                values: Array(0...10),
                selection: selection,
                word: ZoneSeverityTint.caption,
                ends: (String(localized: "Aucune"), String(localized: "Insupportable"))
            ) { selection = $0 }
            if failed {
                Text("L'enregistrement a échoué. Réessaie.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.statusAlertForeground)
            }
        }
        .transition(.opacity)
    }

    /// Last evening's reading, the one the morning is compared with.
    private var eveningRow: some View {
        HStack(spacing: SharpitSpacing.sm) {
            SharpitRowIcon.tile("moon")
            VStack(alignment: .leading, spacing: 2) {
                Text("Hier soir, après la séance")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                Text(MorningZoneReadout.evening(check.eveningSeverity))
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .overlay(
            RoundedRectangle(cornerRadius: SharpitTokens.cardShapeRadius, style: .continuous)
                .strokeBorder(SharpitColor.divider, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private func answer(severity: Int, outcome: MorningZoneOutcome) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let pill = outcome.pill {
                CliniqueStatusPill(pill.text, status: pill.status)
                    .padding(.bottom, 14)
            }
            Text("\(severity)/10")
                .font(SharpitTypography.system(size: 34, weight: .semibold, relativeTo: .largeTitle, digits: true))
                .foregroundStyle(SharpitColor.foreground)
            Text("\(check.eveningSeverity)/10 hier soir")
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
                .foregroundStyle(SharpitColor.slate)
                .padding(.bottom, 16)
            Text(outcome.sentence)
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private var actions: some View {
        switch phase {
        case .asking:
            SharpitBareActions {
                Button {
                    Task { await save() }
                } label: {
                    Text(isSaving ? String(localized: "Enregistrement…") : String(localized: "Enregistrer"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                .disabled(selection == nil || isSaving)
            }
        case let .answered(_, _, adaptFocus?):
            SharpitBareActions {
                Button {
                    dismiss()
                    onAdapt(adaptFocus)
                } label: {
                    Text("Alléger la suite").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                Button("Plus tard") { dismiss() }
                    .buttonStyle(CliniqueButtonStyle(kind: .plain))
            }
        case .answered:
            SharpitBareActions {
                Button {
                    dismiss()
                } label: {
                    Text("C’est noté").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
            }
        }
    }

    private func save() async {
        guard let severity = selection else { return }
        isSaving = true
        failed = false
        defer { isSaving = false }
        do {
            let status = try await SharpitRetry.run {
                try await client.answerMorning(check, severity: severity, token: try await tokenProvider())
            }
            SharpitMotion.run {
                phase = .answered(
                    severity: severity,
                    outcome: MorningZoneOutcome(overnight: status.overnight),
                    adaptFocus: status.adaptFocus
                )
            }
        } catch {
            failed = true
        }
    }
}
