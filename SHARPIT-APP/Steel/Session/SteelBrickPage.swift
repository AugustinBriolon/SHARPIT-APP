import SwiftUI

/// Sports done one after the other without a pause: one line for the whole, then each leg, and between
/// them the change that makes it a brick.
struct SteelBrickPage: View {
    let desk: SteelSessionDesk
    /// The days that already hold something, and what keeps a strength leg followed on the iPhone.
    let taken: Set<Date>
    let usualDay: Double?
    let close: () -> Void
    let finish: () -> GuidedStrengthFinishContext?
    let open: SteelOpener

    private let given: PlanBrick
    /// As a leg's own page last left them.
    @State private var legs: [V1PlannedSessionItem]
    @State private var linking: V1PlannedSessionItem?
    @State private var opened: V1PlannedSessionItem?

    private var brick: PlanBrick { PlanBrick(id: given.id, legs: legs, isMissed: given.isMissed) }

    init(
        desk: SteelSessionDesk, brick: PlanBrick, taken: Set<Date> = [], usualDay: Double?, close: @escaping () -> Void,
        finish: @escaping () -> GuidedStrengthFinishContext? = { nil }, open: @escaping SteelOpener
    ) {
        self.desk = desk
        self.taken = taken
        self.finish = finish
        self.usualDay = usualDay
        self.close = close
        self.open = open
        given = brick
        _legs = State(initialValue: brick.legs)
    }

    var body: some View {
        if legs.isEmpty { Color.clear.steelPage().onAppear(perform: close) } else { page }
    }

    private var page: some View {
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
            .steelColumn(.reading)
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .steelBar(SteelWords.moment(brick.date, hour: SteelSessionReading.clock(brick.legs[0].startTime)), isKey: brick.isKey, choices: links) {
            open(.discuss(CoachDiscuss.describe(.plannedSession(sessionId: brick.legs[0].id), name: chain)))
        }
        .steelPage()
        .onChange(of: given) { _, fresh in legs = fresh.legs }
        .steelPush(item: $opened) { leg in
            SteelPlannedPage(desk: desk, item: leg, taken: taken, usualDay: usualDay, close: close, finish: finish, open: open) { changed in
                withAnimation(.smooth) { legs = Self.legs(legs, replacing: leg.id, with: changed, on: given.date) }
            }
        }
        .steelSheet(item: $linking) { leg in
            SteelLinkPage(item: leg, desk: desk) {
                linking = nil
                open(.sessionDone)
                close()
            }
        }
    }

    /// A leg deleted or moved to another day leaves the brick; the last one, moved, is still what the page shows.
    static func legs(_ legs: [V1PlannedSessionItem], replacing id: String, with changed: V1PlannedSessionItem?, on day: Date) -> [V1PlannedSessionItem] {
        legs.compactMap { leg in
            guard leg.id == id else { return leg }
            guard let changed, legs.count == 1 || Calendar.current.isDate(changed.date, inSameDayAs: day) else { return nil }
            return changed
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
            Button { opened = leg } label: {
                HStack(spacing: 10) {
                    SteelHead(title: leg.displayType, trailing: leg.durationMin.map(SteelWords.duration))
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).opacity(0.6).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Ouvre cette séance")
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
