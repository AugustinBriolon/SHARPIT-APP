import SwiftUI

/// « Ta semaine est prête »: the plan was running out, SharpIt wrote the next week (ADR-095).
/// A card of its own (the athlete's call, 2026-12-17: the one-line panel read as a notice): the
/// week's sessions as the title, when it starts, what happens if it is left alone, and one button
/// that opens it in Plan's generator.
struct PlanHorizonCard: View {
    let horizon: V1TodayPlanHorizon
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
                Text("Ta semaine est prête")
                    .font(SharpitTypography.meta)
            }
            .foregroundStyle(SharpitColor.slate)
            Text(PlanHorizonReadout.title(horizon))
                .font(SharpitTypography.cardTitle)
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
            Text(PlanHorizonReadout.subtitle(horizon))
                .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
            Button("Voir ma semaine", action: onOpen)
                .buttonStyle(CliniqueButtonStyle(kind: .primary))
                .padding(.top, SharpitSpacing.xxs)
                .accessibilityHint("Ouvre la semaine proposée")
        }
        .cliniqueCard()
    }
}

enum PlanHorizonReadout {
    /// « 4 séances dès lundi 21 déc. ».
    static func title(_ horizon: V1TodayPlanHorizon) -> String {
        let count = String(localized: "\(horizon.sessionCount) séance\(horizon.sessionCount > 1 ? "s" : "")")
        guard let day = TrainingDayId.date(horizon.startDate) else { return count }
        let label = day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated).locale(SharpitLocale.current))
        return String(localized: "\(count) dès \(label)")
    }

    /// What happens if nothing is touched: the server adds it the day before.
    static func subtitle(_ horizon: V1TodayPlanHorizon) -> String {
        String(localized: "Garde celles qui te vont. Sans retouche, elle s'ajoute telle quelle la veille.")
    }
}
