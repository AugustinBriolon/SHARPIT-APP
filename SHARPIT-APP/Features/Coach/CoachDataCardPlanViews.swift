import Charts
import SwiftUI

/// The day's food against its goals: energy read big over its bar, then a line per macro. A
/// figure without a goal is said alone — no bar, never « / 0 ». The hue sits on the bars only.
struct CoachNutritionDayFigures: View {
    let day: CoachDataCard.NutritionDay
    let isShown: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(SharpitFigureFormat.kcal(day.calories.consumed))
                        .font(SharpitTypography.system(size: 30, weight: .semibold, relativeTo: .title, digits: true))
                        .tracking(-0.8)
                        .foregroundStyle(SharpitColor.foreground)
                    Text(verbatim: CoachDataCardFormat.goalSuffix(day.calories, unit: "kcal"))
                        .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                }
                if let share = CoachDataCardFormat.intakeShare(day.calories) {
                    SharpitBarTrack(fraction: isShown ? share : 0, tone: SharpitColor.pillarNutrition)
                        .frame(height: 8)
                        .animation(SharpitMotion.gated(.easeOut(duration: 0.6).delay(0.1)), value: isShown)
                }
            }
            .accessibilityElement(children: .combine)
            CliniqueDivider()
            VStack(spacing: 12) {
                macro(String(localized: "Protéines"), day.protein)
                macro(String(localized: "Glucides"), day.carbohydrates)
                macro(String(localized: "Lipides"), day.fat)
            }
        }
    }

    private func macro(_ title: String, _ intake: CoachDataCard.Intake) -> some View {
        CoachFigureBar(
            title: title,
            figure: SharpitFigureFormat.kcal(intake.consumed),
            rest: CoachDataCardFormat.goalSuffix(intake, unit: "g"),
            share: CoachDataCardFormat.intakeShare(intake),
            hue: SharpitColor.pillarNutrition,
            isShown: isShown
        )
    }
}

/// The training load as Plan's « Forme » reads it: net form big and signed, chronic form and
/// acute fatigue beside each other, then the net form's curve over its zero line.
struct CoachTrainingLoadFigures: View {
    let load: CoachDataCard.TrainingLoad

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(TrainingLoadReadout.signed(load.form))
                    .font(SharpitTypography.system(size: 30, weight: .semibold, relativeTo: .title, digits: true))
                    .tracking(-0.8)
                    .foregroundStyle(SharpitColor.foreground)
                Text("forme nette")
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                    .foregroundStyle(SharpitColor.slate)
            }
            .accessibilityElement(children: .combine)
            HStack(alignment: .top, spacing: SharpitSpacing.md) {
                figure(String(localized: "Forme chronique"), load.fitness)
                figure(String(localized: "Fatigue aiguë"), load.fatigue)
            }
            if load.calibrating {
                Text("En calibration")
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                    .foregroundStyle(SharpitColor.slate)
            } else if load.formSeries.count > 1 {
                curve
            }
        }
    }

    private func figure(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                .foregroundStyle(SharpitColor.slate)
            Text(CoachDataCardFormat.score(value))
                .font(SharpitTypography.system(size: 19, weight: .semibold, relativeTo: .title3, digits: true))
                .foregroundStyle(SharpitColor.foreground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Net form day by day, oldest first, the zero line always in view.
    private var curve: some View {
        let series = Array(load.formSeries.enumerated())
        return Chart {
            RuleMark(y: .value(String(localized: "Forme nette"), 0))
                .foregroundStyle(SharpitColor.outline)
                .lineStyle(SharpitChartStyle.gridStroke)
            ForEach(series, id: \.offset) { index, form in
                LineMark(x: .value(String(localized: "Jour"), index), y: .value(String(localized: "Forme nette"), form))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let last = series.last {
                PointMark(x: .value(String(localized: "Jour"), last.offset), y: .value(String(localized: "Forme nette"), last.element))
                    .foregroundStyle(SharpitColor.foreground)
                    .symbolSize(36)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0]) { _ in
                AxisValueLabel().font(SharpitTypography.meta).foregroundStyle(SharpitColor.slate)
            }
        }
        .chartLegend(.hidden)
        .frame(height: 72)
        .accessibilityLabel("Courbe de forme sur six semaines")
    }
}

/// The seven days ahead, a line a day between hairlines: the day, then what is planned on it —
/// the sport's glyph in its hue, the session, its length or the mark of one already done. A free
/// day reads « Repos »; today's name is in ink, as on Plan's rail.
struct CoachWeekAheadRows: View {
    let days: [CoachDataCard.WeekDay]

    @ScaledMetric(relativeTo: .caption) private var dayColumn: CGFloat = 56
    @ScaledMetric(relativeTo: .caption) private var glyphColumn: CGFloat = 20

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                if index > 0 { CliniqueDivider() }
                row(day)
            }
        }
    }

    private func row(_ day: CoachDataCard.WeekDay) -> some View {
        let isToday = APIDate.day(day.trainingDayId).map(Calendar.current.isDateInToday) ?? false
        return HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
            Text(CoachDataCardFormat.day(day.trainingDayId).capitalizedFirst)
                .font(SharpitTypography.system(size: 13, weight: isToday ? .semibold : .regular, relativeTo: .caption, digits: true))
                .foregroundStyle(isToday ? SharpitColor.foreground : SharpitColor.slate)
                .lineLimit(1)
                .frame(width: dayColumn, alignment: .leading)
            if day.sessions.isEmpty {
                Text("Repos")
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(day.sessions.enumerated()), id: \.offset) { _, session in
                        line(session)
                    }
                }
            }
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    private func line(_ session: CoachDataCard.WeekSession) -> some View {
        let sport = V1ActivityType(rawValue: session.type.uppercased()) ?? .other
        return HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
            Image(sharpitSymbol: sport.symbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SharpitSportTone.hue(for: sport))
                .frame(width: glyphColumn)
                .accessibilityLabel(sport.label)
                .accessibilityHidden(session.title == nil)
            Text(session.title ?? sport.label)
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                .foregroundStyle(SharpitColor.foreground)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if session.completed {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SharpitColor.slate)
                    .accessibilityLabel(Text("Fait"))
            } else if let minutes = session.durationMin, let whole = Int(exactly: minutes.rounded()) {
                Text(PlanWeekTotals.duration(minutes: whole))
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                    .foregroundStyle(SharpitColor.slate)
            }
        }
    }
}
