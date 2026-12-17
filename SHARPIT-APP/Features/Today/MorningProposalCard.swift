import SwiftUI

/// The night's proposal for today's session, under the verdict: the change in one line, why in one
/// sentence, the planned session drawn under the proposed one and the figures that move, then one
/// tap to take it or keep the plan. « Voir le détail » opens the body's measures behind it, with
/// the same answer (`docs/adr/0074`). It shows only while the server waits for an answer.
struct MorningProposalCard: View {
    let proposal: V1TodayMorningProposal
    /// Opens the morning check-in, which refines the proposal; nil where it cannot be opened.
    var onCheckIn: (() -> Void)?
    let onAnswer: (_ accept: Bool) -> Void

    @State private var isShowingDetail = false

    private var invitesCheckIn: Bool { proposal.checkInDone == false && onCheckIn != nil }

    private var hue: Color {
        proposal.sessionType.flatMap(V1ActivityType.init(rawValue:)).map { SharpitSportTone.hue(for: $0) } ?? SharpitColor.foreground
    }

    var body: some View {
        let title = MorningProposalReadout.title(proposal)
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            VStack(alignment: .leading, spacing: SharpitSpacing.xxs) {
                Text(MorningProposalReadout.eyebrow(proposal.direction))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                Text(title)
                    .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3, digits: true))
                    .tracking(-0.3)
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                Text(proposal.why)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let shapes = proposal.shapes {
                SessionCompareChart(shapes: shapes, hue: hue)
                    .padding(.top, SharpitSpacing.xxs)
            }
            if let changes = proposal.changes, !changes.isEmpty {
                SessionChangeFigures(rows: SessionChangeReadout.beyond(title, changes))
            }

            VStack(spacing: 0) {
                detailLink
                if invitesCheckIn, let onCheckIn {
                    CliniqueDivider()
                    checkInInvitation(onCheckIn)
                }
            }
            .overlay(alignment: .top) { CliniqueDivider() }

            answers { onAnswer($0) }
        }
        .cliniqueCard()
        .sheet(isPresented: $isShowingDetail) {
            SessionChangeSheet(detail: SessionChangeDetail(proposal), hue: hue) {
                answers { accept in
                    isShowingDetail = false
                    onAnswer(accept)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, SharpitSpacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SharpitColor.card)
                .overlay(alignment: .top) { CliniqueDivider() }
            }
        }
    }

    private var detailLink: some View {
        Button { isShowingDetail = true } label: {
            link(
                symbol: "waveform.path.ecg",
                title: proposal.evidence?.isEmpty == false
                    ? String(localized: "Voir tes mesures et le détail")
                    : String(localized: "Voir le détail")
            )
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityHint(String(localized: "Ouvre les mesures de ton corps et les deux déroulés"))
    }

    private func answers(_ answer: @escaping (_ accept: Bool) -> Void) -> some View {
        HStack(spacing: SharpitSpacing.md) {
            Button(proposal.direction == .down ? String(localized: "Alléger") : String(localized: "Augmenter")) { answer(true) }
                .buttonStyle(.cliniquePrimary)
            Button("Garder le plan") { answer(false) }
                .buttonStyle(.cliniquePlain)
        }
    }

    /// Read from the night alone so far: the check-in adds how the athlete feels.
    private func checkInInvitation(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            link(symbol: "face.smiling", title: String(localized: "Affine avec ton check-in du matin"))
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityHint("Lue sur ta nuit seulement. Ouvre le check-in du matin")
    }

    private func link(symbol: String, title: String) -> some View {
        HStack(spacing: SharpitSpacing.xs) {
            Image(systemName: symbol)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(title)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SharpitColor.slate)
                .accessibilityHidden(true)
        }
        .font(SharpitTypography.meta)
        .foregroundStyle(SharpitColor.foreground)
        .frame(minHeight: SharpitSpacing.minimumTouchTarget)
        .contentShape(.rect)
    }
}

nonisolated enum MorningProposalReadout {
    static func eyebrow(_ direction: V1TodayMorningProposal.Direction) -> String {
        direction == .down ? String(localized: "Ta nuit propose d'alléger") : String(localized: "Ta nuit permet d'en faire plus")
    }

    /// The heart of the change: « 3 × 8 min tempo » from the server's summary, whose figures the
    /// table under it repeats; the two headlines from a server that sends no table.
    static func title(_ proposal: V1TodayMorningProposal) -> String {
        guard let changes = proposal.changes, !changes.isEmpty, !proposal.changeSummary.isEmpty
        else { return change(from: proposal.from, to: proposal.to) }
        return SessionChangeReadout.heart(proposal.changeSummary)
    }

    /// « Endurance 75 min → Récupération 55 min »: the whole change, for the card's one line.
    static func change(from: V1TodayMorningProposal.Side, to: V1TodayMorningProposal.Side) -> String {
        "\(headlineParts(from).joined(separator: " ")) → \(headlineParts(to).joined(separator: " "))"
    }

    /// « Endurance » and « 35 min », either alone, or « Séance » when the server sent neither.
    static func headlineParts(_ side: V1TodayMorningProposal.Side) -> [String] {
        let parts = [side.intensityLabel, side.durationMin.map { "\($0) min" }].compactMap { $0 }
        return parts.isEmpty ? [String(localized: "Séance")] : parts
    }
}
