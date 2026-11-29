import SwiftUI

/// « Modifiée ce matin »: the line under a session's title when an accepted proposal rewrote it.
/// A tap opens what changed (`SessionChangeSheet`): the session is overwritten in place, so without
/// it the athlete sees a tempo where they planned an endurance run and no reason why.
struct SessionChangeLine: View {
    let change: V1PlannedSessionChange
    @State private var isShowingDetail = false

    var body: some View {
        Button {
            isShowingDetail = true
        } label: {
            HStack(spacing: SharpitSpacing.sm) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SessionChangeReadout.when(change.at))
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.foreground)
                    Text(change.summary)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .accessibilityHidden(true)
            }
            .cliniqueCard()
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityHint(String(localized: "Montre ce qui a changé et pourquoi"))
        .sheet(isPresented: $isShowingDetail) {
            SessionChangeSheet(change: change)
        }
    }
}

/// What a recalibration did to a session: before and after, figure by figure, then the coach's why.
struct SessionChangeSheet: View {
    let change: V1PlannedSessionChange
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    CliniqueStatusPill(SessionChangeReadout.direction(change.direction), status: .unknown)
                    CliniqueSheetTitle(String(localized: "Ce qui a changé"))
                    Text(SessionChangeReadout.when(change.at))
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.slate)
                }
                let rows = SessionChangeReadout.rows(change)
                if !rows.isEmpty {
                    table(rows)
                }
                if !change.why.isEmpty {
                    words(String(localized: "Pourquoi"), change.why)
                }
                if let before = change.from.description, before != change.to.description {
                    words(String(localized: "Déroulé prévu avant"), before)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 30)
            .padding(.bottom, SharpitSpacing.lg)
        }
        .background(SharpitColor.card)
        .cliniqueSheetCross { dismiss() }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    /// Three columns — what, before, after — the after in ink, the before slate.
    private func table(_ rows: [SessionChangeReadout.Row]) -> some View {
        VStack(spacing: 0) {
            line(String(), String(localized: "Avant"), String(localized: "Après"), isHeader: true)
            ForEach(rows, id: \.label) { row in
                CliniqueDivider()
                line(row.label, row.before, row.after, isHeader: false)
            }
        }
    }

    private func line(_ label: String, _ before: String, _ after: String, isHeader: Bool) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            Text(label)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(before)
                .font(isHeader ? SharpitTypography.meta : SharpitTypography.body)
                .foregroundStyle(SharpitColor.slate)
                .strikethrough(!isHeader && before != after, color: SharpitColor.slate)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(after)
                .font(isHeader ? SharpitTypography.meta : SharpitTypography.bodyEmphasis)
                .foregroundStyle(isHeader ? SharpitColor.slate : SharpitColor.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func words(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

nonisolated enum SessionChangeReadout {
    struct Row: Hashable {
        let label: String
        let before: String
        let after: String
    }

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

    static func direction(_ direction: V1PlannedSessionChange.Direction) -> String {
        switch direction {
        case .down: String(localized: "Allégée")
        case .up: String(localized: "Renforcée")
        }
    }

    /// The figures either side knows, « — » where one side does not.
    static func rows(_ change: V1PlannedSessionChange) -> [Row] {
        let intensity = { (value: String?) in value.map { CoachProposal.intensityLabels[$0] ?? $0.capitalized } }
        let duration = { (value: Double?) in value.map { SharpitFigureFormat.duration(minutes: $0) } }
        let load = { (value: Double?) in value.map { "\(Int($0.rounded()))" } }
        return [
            row(String(localized: "Intensité"), intensity(change.from.intensity), intensity(change.to.intensity)),
            row(String(localized: "Durée"), duration(change.from.durationMin), duration(change.to.durationMin)),
            row(String(localized: "Charge"), load(change.from.load), load(change.to.load)),
        ].compactMap { $0 }
    }

    private static func row(_ label: String, _ before: String?, _ after: String?) -> Row? {
        guard before != nil || after != nil else { return nil }
        return Row(label: label, before: before ?? "—", after: after ?? "—")
    }
}
