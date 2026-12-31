import SwiftUI

/// What a session was for: the goal, the days left, and where it stands. Without the goal read, its name alone.
struct SteelGoalCard: View {
    let title: String
    let goal: V1Goal?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SteelSessionPart {
            SteelBeside {
                SteelEngraving(mark: .symbol(goal?.kind == .race || goal == nil ? "flag.checkered" : "target"), ink: .indigo, isLit: true, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(SteelType.font(19, weight: .semibold, relativeTo: .title3)).tracking(-0.3).lineLimit(2)
                    if let line { Text(line).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let days = goal?.daysRemaining, days > 0, goal?.isReached == false {
                    VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                        Text("\(days)").font(SteelType.font(26, weight: .semibold, relativeTo: .title3)).tracking(-0.4).monospacedDigit()
                        Text(days == 1 ? String(localized: "jour") : String(localized: "jours")).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                    }
                    .fixedSize()
                }
                SteelPoint()
            }
            if let goal { standing(goal) }
        }
        .accessibilityElement(children: .combine)
    }

    /// « Triathlon L, 2 mai ».
    private var line: String? {
        guard let goal else { return nil }
        let words = [goal.raceFormat.flatMap { title.localizedCaseInsensitiveContains($0) ? nil : $0 }, goal.targetDate.map { SteelSeasonWords.day($0) }].compactMap(\.self)
        return words.isEmpty ? nil : words.joined(separator: ", ")
    }

    @ViewBuilder
    private func standing(_ goal: V1Goal) -> some View {
        let aim = goal.projection?.targetSec ?? RaceTime.targetSeconds(from: goal.targetPerformance)
        if let time = goal.result?.durationSec {
            figures(String(localized: "Ton temps"), time, aim: aim)
        } else if goal.kind == .race, !goal.isReached, (goal.daysRemaining ?? 0) >= 0, let projection = goal.projection {
            let legs = SteelGoalPage.legs(projection)
            if legs.count > 1 { course(legs) }
            figures(String(localized: "Prévu le jour de la course"), projection.finishSec, aim: aim)
            SteelTimeScale(low: projection.lowSec, high: projection.highSec, finish: projection.finishSec, aim: aim, ink: .indigo)
        } else if goal.kind == .race, let aim {
            SteelFigure(name: String(localized: "Ton objectif"), value: SteelSeasonWords.time(aim))
        } else if goal.kind != .race, let share = goal.progressFraction, let now = goal.currentValue, let target = goal.targetValue {
            VStack(spacing: SharpitSpacing.xs) {
                SteelShareBar(share: share, color: SteelInk.indigo.color, tall: 12)
                SteelBeside(alignment: .firstTextBaseline, spacing: 8) {
                    Text(goal.startValue.map { SteelFigureGoal.words($0, unit: goal.unit) } ?? "")
                    Spacer(minLength: 8)
                    Text("\(SteelFigureGoal.words(now, unit: goal.unit)) aujourd’hui").font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline)).foregroundStyle(SharpitColor.foreground)
                    Spacer(minLength: 8)
                    Text(SteelFigureGoal.words(target, unit: goal.unit))
                }
                .font(SteelType.note).foregroundStyle(SharpitColor.slate).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    private func figures(_ name: String, _ time: Double, aim: Double?) -> some View {
        SteelBeside(alignment: .top, spacing: SharpitSpacing.md) {
            SteelFigure(name: name, value: SteelSeasonWords.time(time))
            if let aim { SteelFigure(name: String(localized: "Ton objectif"), value: SteelSeasonWords.time(aim)) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .monospacedDigit()
    }

    /// The race at its true lengths, its sports named under it.
    private func course(_ legs: [SteelLegsTrack.Leg]) -> some View {
        VStack(spacing: SharpitSpacing.xs) {
            SteelTrack(parts: legs.map { .init(amount: $0.seconds, color: $0.sport?.steelInk.color ?? SharpitColor.slate) }, height: 30).padding(.vertical, -SharpitSpacing.xs)
            SteelBeside(alignment: .top, spacing: SharpitSpacing.xs) {
                ForEach(legs.filter { $0.sport != nil }) { leg in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 5) {
                            Circle().fill(leg.sport?.steelInk.color ?? SharpitColor.slate).frame(width: 8, height: 8)
                            Text(leg.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                        }
                        Text(SteelSeasonWords.time(leg.seconds)).font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline)).monospacedDigit()
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
