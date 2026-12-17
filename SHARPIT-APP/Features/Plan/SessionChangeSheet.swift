import SwiftUI

/// « Modifiée ce matin »: the card under a session's title when an accepted proposal rewrote it.
/// It shows the change itself, the old session under the new one, and a tap opens the rest: the
/// session is overwritten in place, so without it the athlete sees a tempo where they planned an
/// endurance run and no reason why.
struct SessionChangeCard: View {
    let change: V1PlannedSessionChange
    let hue: Color
    @State private var isShowingDetail = false

    var body: some View {
        Button {
            isShowingDetail = true
        } label: {
            VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                HStack(alignment: .center, spacing: SharpitSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(SessionChangeReadout.when(change.at))
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                        Text(change.shapes == nil ? change.summary : SessionChangeReadout.heart(change.summary))
                            .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body, digits: true))
                            .foregroundStyle(SharpitColor.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
                if let shapes = change.shapes {
                    SessionCompareChart(shapes: shapes, hue: hue)
                }
            }
            .multilineTextAlignment(.leading)
            .cliniqueCard()
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityHint(String(localized: "Montre ce qui a changé et pourquoi"))
        .sheet(isPresented: $isShowingDetail) {
            SessionChangeSheet(detail: SessionChangeDetail(change), hue: hue)
        }
    }
}

/// A change to read in full, waiting for an answer or already taken: one page for both.
nonisolated struct SessionChangeDetail {
    let eyebrow: String
    let summary: String
    let why: String
    let rows: [V1SessionChangeRow]
    let shapes: V1SessionShapes?
    let signalsTitle: String
    let signals: [V1BodySignal]
    /// The steps of each version, in words.
    let steps: [(title: String, text: String)]

    /// The change itself: « 3 × 8 min tempo ».
    var title: String { rows.isEmpty ? summary : SessionChangeReadout.heart(summary) }

    init(_ change: V1PlannedSessionChange) {
        eyebrow = SessionChangeReadout.when(change.at)
        summary = change.summary
        why = change.why
        rows = SessionChangeReadout.rows(change)
        shapes = change.shapes
        signalsTitle = String(localized: "Ce que disait ton corps")
        signals = change.evidence
        // The page under the sheet lists the new steps.
        let before = change.from.description.flatMap { $0 == change.to.description ? nil : $0 }
        steps = before.map { [(String(localized: "Déroulé prévu avant"), $0)] } ?? []
    }

    init(_ proposal: V1TodayMorningProposal) {
        eyebrow = MorningProposalReadout.eyebrow(proposal.direction)
        summary = proposal.changeSummary
        why = proposal.why
        rows = proposal.changes ?? []
        shapes = proposal.shapes
        signalsTitle = String(localized: "Ce que dit ton corps")
        signals = proposal.evidence ?? []
        steps = [
            (String(localized: "Déroulé proposé"), proposal.to.description),
            (String(localized: "Déroulé prévu"), proposal.from.description),
        ].compactMap { title, text in text.flatMap { $0.isEmpty ? nil : (title, $0) } }
    }
}

/// What a recalibration does to a session: the old one under the new, the figures that move, then
/// the body's own measures behind it.
struct SessionChangeSheet<Actions: View>: View {
    let detail: SessionChangeDetail
    let hue: Color
    /// The answer, when the change still waits for one.
    @ViewBuilder var actions: Actions
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                    Text(detail.title)
                        .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title, digits: true))
                        .tracking(-0.5)
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !detail.why.isEmpty {
                        prose(detail.why)
                    }
                }
                VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                    if let shapes = detail.shapes {
                        SessionCompareChart(shapes: shapes, hue: hue, height: 112, rises: true)
                        Text("Largeur : durée. Hauteur : effort. Surface : charge.")
                            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    SessionChangeFigures(rows: SessionChangeReadout.beyond(detail.title, detail.rows))
                }
                if !detail.signals.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        sectionTitle(detail.signalsTitle)
                        BodySignalList(signals: detail.signals)
                    }
                }
                ForEach(detail.steps, id: \.title) { step in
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

    /// When it happened, on a strip of its own: the figures scroll under it, not under the cross.
    private var heading: some View {
        Text(detail.eyebrow)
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

extension SessionChangeSheet where Actions == EmptyView {
    init(detail: SessionChangeDetail, hue: Color) {
        self.init(detail: detail, hue: hue) { EmptyView() }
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

    /// The server's own rows; on an older change, the figures either side knows, « — » where one
    /// side does not.
    static func rows(_ change: V1PlannedSessionChange) -> [V1SessionChangeRow] {
        if !change.changes.isEmpty { return change.changes }
        let intensity = { (value: String?) in value.map { CoachProposal.intensityLabels[$0] ?? $0.capitalized } }
        let duration = { (value: Double?) in value.map { SharpitFigureFormat.duration(minutes: $0) } }
        let load = { (value: Double?) in value.map { "\(Int($0.rounded()))" } }
        return [
            row(String(localized: "Intensité"), intensity(change.from.intensity), intensity(change.to.intensity)),
            row(String(localized: "Durée"), duration(change.from.durationMin), duration(change.to.durationMin)),
            row(String(localized: "Charge"), load(change.from.load), load(change.to.load)),
        ].compactMap { $0 }
    }

    private static func row(_ label: String, _ before: String?, _ after: String?) -> V1SessionChangeRow? {
        guard before != nil || after != nil else { return nil }
        return V1SessionChangeRow(label: label, from: before ?? "—", to: after ?? "—")
    }
}
