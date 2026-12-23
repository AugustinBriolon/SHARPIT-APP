import SwiftUI

/// Sports done one after the other without a pause: one line for the whole, then each leg, and between
/// them the change that makes it a brick.
struct SteelBrickPage: View {
    let desk: SteelSessionDesk
    let brick: PlanBrick
    let usualDay: Double?
    let close: () -> Void
    let open: SteelOpener

    @State private var linking: V1PlannedSessionItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SteelTitle(sport: .triathlon) {
                    SteelSentence(brick.chain, size: 26)
                    if let minutes = brick.totalDurationMin { SteelSentence(SteelWords.longDuration(minutes), size: 26).foregroundStyle(SharpitColor.slate) }
                }
                .padding(.top, 10)
                VStack(alignment: .leading, spacing: 0) {
                    lines.padding(.top, 26)
                    ForEach(Array(brick.legs.enumerated()), id: \.element.id) { index, leg in
                        if index > 0 { change(from: brick.legs[index - 1], to: leg) }
                        self.leg(leg).padding(.top, index == 0 ? 26 : 0)
                    }
                    if let load = brick.totalLoad, let usualDay, usualDay > 0 {
                        SteelWideRule.load(load, usualDay: usualDay).frame(maxWidth: 170, alignment: .leading).padding(.top, 34)
                    }
                }
            }
            .steelColumn()
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .steelBar(SteelWords.moment(brick.date, hour: SteelSessionReading.clock(brick.legs[0].startTime)), isKey: brick.isKey, choices: links) {
            open(.discuss(CoachDiscuss.describe(.plannedSession(sessionId: brick.legs[0].id), name: chain)))
        }
        .steelPage()
        .steelSheet(item: $linking) { leg in
            SteelLinkPage(item: leg, desk: desk) {
                linking = nil
                open(.sessionDone)
                close()
            }
        }
    }

    /// « Vélo puis course ».
    private var chain: String {
        brick.legs.map(\.displayType).enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercasedFirst }
            .joined(separator: String(localized: " puis "))
    }

    private var links: [SteelChoice] {
        brick.legs.map { leg in
            SteelChoice(title: String(localized: "\(leg.displayType) déjà fait"), effect: String(localized: "Relier à ton activité")) {
                linking = leg
            }
        }
    }

    /// Back to back, a short break where the sport changes.
    @ViewBuilder
    private var lines: some View {
        let shapes = brick.legs.map { SteelLegReading.shape(of: SteelLegReading.legs(of: $0)) }
        let lengths = brick.legs.map { Double($0.durationMin ?? 0) }
        let total = lengths.reduce(0, +)
        if total > 0, shapes.allSatisfy({ $0 != nil }) {
            GeometryReader { proxy in
                let gap: CGFloat = 9
                let width = proxy.size.width - gap * CGFloat(brick.legs.count - 1)
                HStack(spacing: gap) {
                    ForEach(Array(brick.legs.enumerated()), id: \.element.id) { index, leg in
                        VStack(spacing: 12) {
                            SteelLine(shape: shapes[index] ?? [], height: 120)
                            Image(systemName: leg.activityType.steelSymbol).font(.system(size: 17, weight: .medium)).foregroundStyle(SharpitColor.slate)
                        }
                        .frame(width: max(24, width * lengths[index] / total))
                    }
                }
            }
            .frame(height: 154)
            .accessibilityHidden(true)
        }
    }

    private func leg(_ leg: V1PlannedSessionItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: leg.displayType, trailing: leg.durationMin.map(SteelWords.duration)).padding(.bottom, 6)
            ForEach(SteelLegReading.legs(of: leg)) { step in
                SteelItem(step.name, step.aim ?? step.dose, note: step.aim == nil ? nil : step.dose)
            }
        }
    }

    private func change(from: V1PlannedSessionItem, to: V1PlannedSessionItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "arrow.down").font(.system(size: 14, weight: .semibold))
            Text(to.activityType == .run ? String(localized: "Change de chaussures, repars tout de suite") : String(localized: "Enchaîne sans pause")).font(SteelType.label)
        }
        .padding(.vertical, 16)
        .accessibilityElement(children: .combine)
    }
}
