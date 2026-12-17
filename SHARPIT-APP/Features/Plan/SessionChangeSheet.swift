import SwiftUI

/// The morning's proposal in full, before the answer: the planned session under the proposed one,
/// the figures that move, then the body's own measures behind it.
struct SessionChangeSheet<Actions: View>: View {
    let proposal: V1TodayMorningProposal
    let hue: Color
    /// The answer it waits for.
    @ViewBuilder var actions: Actions
    @Environment(\.dismiss) private var dismiss

    /// The steps of each version, in words.
    private var steps: [(title: String, text: String)] {
        [
            (String(localized: "Déroulé proposé"), proposal.to.description),
            (String(localized: "Déroulé prévu"), proposal.from.description),
        ].compactMap { title, text in text.flatMap { $0.isEmpty ? nil : (title, $0) } }
    }

    var body: some View {
        let title = MorningProposalReadout.title(proposal)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                    Text(title)
                        .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title, digits: true))
                        .tracking(-0.5)
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    prose(proposal.why)
                }
                VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                    if let shapes = proposal.shapes {
                        SessionCompareChart(shapes: shapes, hue: hue, height: 112, rises: true)
                        Text("Largeur : durée. Hauteur : effort. Surface : charge.")
                            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    SessionChangeFigures(rows: SessionChangeReadout.beyond(title, proposal.changes ?? []))
                }
                if let signals = proposal.evidence, !signals.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle(String(localized: "Ce que dit ton corps"))
                        BodySignalList(signals: signals)
                    }
                }
                ForEach(steps, id: \.title) { step in
                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle(step.title)
                        prose(step.text.replacingOccurrences(of: " · ", with: "\n"))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, SharpitSpacing.lg)
        }
        .background(SharpitColor.card)
        .safeAreaInset(edge: .top, spacing: 0) { heading }
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .cliniqueSheetCross { dismiss() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    /// What the night says, on a strip of its own: the figures scroll under it, not under the cross.
    private var heading: some View {
        Text(MorningProposalReadout.eyebrow(proposal.direction))
            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
            .foregroundStyle(SharpitColor.slate)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.leading, 24)
            .padding(.trailing, 76)
            .padding(.top, 22)
            .padding(.bottom, SharpitSpacing.xs)
            // The top edge only: past it, the fill covers the whole sheet.
            .background(SharpitColor.card, ignoresSafeAreaEdges: .top)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(SharpitTypography.sectionTitle)
            .tracking(SharpitTypography.sectionTitleTracking)
            .foregroundStyle(SharpitColor.foreground)
            .accessibilityAddTraits(.isHeader)
    }

    private func prose(_ text: String) -> some View {
        Text(text)
            .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
            .lineSpacing(3)
            .foregroundStyle(SharpitColor.slate)
            .fixedSize(horizontal: false, vertical: true)
    }
}

nonisolated enum SessionChangeReadout {
    /// « Modifiée ce matin », « Modifiée hier », « Modifiée le 26 nov. ».
    static func when(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return calendar.component(.hour, from: date) < 12
                ? String(localized: "Modifiée ce matin")
                : String(localized: "Modifiée aujourd’hui")
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Modifiée hier")
        }
        let day = date.formatted(.dateTime.day().month(.abbreviated))
        return String(localized: "Modifiée le \(day)")
    }

    /// The change without its figures: « 3 × 8 min tempo » of « 3 × 8 min tempo · charge 45 → 53 ».
    static func heart(_ summary: String) -> String {
        summary.components(separatedBy: " · ").first ?? summary
    }

    /// The rows left to say under a title that already gives the first one.
    static func beyond(_ title: String, _ rows: [V1SessionChangeRow]) -> [V1SessionChangeRow] {
        guard let first = rows.first, first.delta == nil, title.contains(first.to) else { return rows }
        return Array(rows.dropFirst())
    }

    static func spoken(_ row: V1SessionChangeRow) -> String {
        [String(localized: "\(row.label) : avant \(row.from), après \(row.to)"), row.delta]
            .compactMap { $0 }.joined(separator: ", ")
    }
}
