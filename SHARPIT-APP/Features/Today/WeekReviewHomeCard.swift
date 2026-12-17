import SwiftUI

/// The last week's review, brought to Résumé for the three days after it is written (the athlete's
/// call, 2026-12-17: the review lived one tap deep in Plan). Its title, the week's load day by day,
/// and three figures; a tap opens the whole review.
struct WeekReviewHomeCard: View {
    let review: V1WeeklyReview
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Ton bilan est prêt")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
                Text(WeeklyReviewReadout.title(weekStart: review.weekStart))
                    .font(SharpitTypography.cardTitle)
                    .foregroundStyle(SharpitColor.foreground)
                    .multilineTextAlignment(.leading)
                if let load = review.stats?.dailyLoad, load.contains(where: { $0 != nil }) {
                    WeekLoadBars(load: load)
                }
                let figures = WeekReviewHomeReadout.figures(review.stats)
                if !figures.isEmpty {
                    HStack(alignment: .top, spacing: SharpitSpacing.md) {
                        ForEach(figures, id: \.label) { figure in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(figure.value)
                                    .font(SharpitTypography.system(size: 19, weight: .semibold, relativeTo: .title3))
                                    .monospacedDigit()
                                    .foregroundStyle(SharpitColor.foreground)
                                Text(figure.label)
                                    .font(SharpitTypography.meta)
                                    .foregroundStyle(SharpitColor.slate)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .cliniqueCard()
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityHint(Text("Ouvre le bilan de la semaine"))
    }
}

/// Seven bars, Monday to Sunday, the week's load, each day's initial under it; a day without
/// data is a short grey stub.
private struct WeekLoadBars: View {
    let load: [Double?]
    private static let days = ["L", "M", "M", "J", "V", "S", "D"]

    var body: some View {
        let peak = max(load.compactMap { $0 }.max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(load.prefix(7).enumerated()), id: \.offset) { index, value in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill((value ?? 0) > 0 ? SharpitColor.foreground : SharpitColor.divider)
                        .frame(width: 14, height: max(4, 40 * CGFloat((value ?? 0) / peak)))
                        .frame(height: 40, alignment: .bottom)
                    Text(Self.days[index])
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }
}

nonisolated enum WeekReviewHomeReadout {
    struct Figure: Equatable {
        let value: String
        let label: String
    }

    /// Shown for three days after the review was written, and only on today's page.
    static func isFresh(_ review: V1WeeklyReview, now: Date = .now) -> Bool {
        guard let written = review.generatedAt else { return false }
        let age = now.timeIntervalSince(written)
        return age >= 0 && age < 3 * 24 * 3600
    }

    /// Sessions, time, and the load against the week before.
    static func figures(_ stats: V1WeeklyStats?) -> [Figure] {
        guard let stats else { return [] }
        var figures: [Figure] = []
        if let done = stats.sessionsCompleted ?? stats.sessionsDone {
            let value = stats.sessionsPlanned.map { "\(done)/\($0)" } ?? "\(done)"
            figures.append(Figure(value: value, label: String(localized: "séances")))
        }
        if let minutes = stats.totalDurationMin, minutes > 0 {
            let hours = Int(minutes) / 60, rest = Int(minutes) % 60
            figures.append(Figure(value: hours > 0 ? "\(hours) h \(String(format: "%02d", rest))" : "\(rest) min", label: String(localized: "d'effort")))
        }
        if let total = stats.totalLoad, let previous = stats.prevTotalLoad, previous > 0 {
            let change = Int(((total - previous) / previous * 100).rounded())
            figures.append(Figure(value: change > 0 ? "+\(change) %" : "\(change) %", label: String(localized: "de charge")))
        }
        return figures
    }
}
