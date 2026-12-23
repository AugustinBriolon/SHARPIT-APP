import SwiftUI

/// Sports done one after the other without a pause: one line for the whole, then each leg, and between
/// them the change that makes it a brick.
struct SteelBrickPage: View {
    let desk: SteelSessionDesk
    let brick: PlanBrick
    let usualDay: Double?
    let back: String
    let flight: SteelFlight
    let close: () -> Void
    let open: SteelOpener

    @State private var isAsking = false
    @State private var linking: V1PlannedSessionItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.zIndex(2)
                SteelWordFlow {
                    SteelSentence(chain + (brick.totalDurationMin == nil ? "." : ","), size: 26).steelLands(.name, size: 26)
                    if let minutes = brick.totalDurationMin {
                        SteelSentence(SteelWords.longDuration(minutes) + ".", size: 26).steelLands(.length, size: 26, edge: 1)
                    }
                }
                .padding(.top, 14)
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
                .opacity(flight.words)
            }
            .steelColumn()
            .padding(.top, 10)
            .padding(.bottom, 110)
        }
        .steelScroll()
        .steelPullsClosed(close: close)
        .overlay(alignment: .bottom) {
            SteelLeafBar(back: back, close: close) {
                open(.discuss(CoachDiscuss.describe(.plannedSession(sessionId: brick.legs[0].id), name: chain)))
            }
            .opacity(flight.words)
        }
        .fullScreenCover(item: $linking) { leg in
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

    private var head: some View {
        HStack(spacing: 8) {
            Text(SteelWords.moment(brick.date, hour: SteelSessionReading.clock(brick.legs[0].startTime)))
                .font(SteelType.font(15, weight: .medium, relativeTo: .subheadline)).steelLands(.when, size: 15)
            if brick.isKey {
                Image(systemName: "key.fill").font(.system(size: 11, weight: .semibold)).rotationEffect(.degrees(-45)).opacity(0.8 * flight.words)
                    .accessibilityLabel("séance clé")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
        .padding(.trailing, 60)
        .overlay(alignment: .topTrailing) {
            Button { withAnimation(.snappy) { isAsking.toggle() } } label: {
                SteelKnob(symbol: brick.legs[0].activityType.steelSymbol, diameter: 36).frame(width: 54, height: 54).contentShape(.circle)
            }
            .buttonStyle(.plain)
            .steelLands(.ball, size: 36)
            .accessibilityLabel(chain)
            .accessibilityHint("Relier chaque sport à ton activité")
            .offset(x: 10, y: -14)
            .overlay(alignment: .topTrailing) {
                Color.clear.frame(width: 286, height: 1).steelChoices(links, isOpen: $isAsking, width: 286, from: 0.9, drop: 46)
            }
        }
    }

    private var links: [SteelChoice] {
        brick.legs.map { leg in
            SteelChoice(title: String(localized: "\(leg.displayType) déjà fait"), effect: String(localized: "Relier à ton activité")) {
                withAnimation(.snappy) { isAsking = false }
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
                            Image(systemName: leg.activityType.steelSymbol).font(.system(size: 17, weight: .medium)).opacity(0.8)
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
