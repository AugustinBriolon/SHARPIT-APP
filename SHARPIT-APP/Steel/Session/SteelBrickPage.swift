import SwiftUI

/// Sports done one after the other without a pause, in the cards of any session to come (`docs/adr/0112`): the
/// whole on one line, then a card a sport, and between them the change that makes it a brick.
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
    @State private var goal: V1Goal?
    /// The head has gone under the bar, which then says the chain.
    @State private var isUnder = false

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
                head.padding(.top, SharpitSpacing.sm)
                SteelSides {
                    SteelCardGroup(title: String(localized: "La séance")) {
                        SteelFiguresCard(figures: figures)
                        lines
                        ForEach(Array(brick.legs.enumerated()), id: \.element.id) { index, leg in
                            if index > 0 { change(to: leg) }
                            self.leg(leg)
                        }
                        if let why = Self.why(brick.legs) { SteelWhyCard(why: why, change: nil, discuss: discuss) }
                    }
                } trailing: {
                    ready
                    muscles
                    if let goal {
                        SteelCardGroup(title: SteelDoneGroup.goal.title(of: .triathlon)) {
                            Button { open(.goal(goal.id)) } label: { SteelGoalCard(title: goal.title, goal: goal) }.buttonStyle(.sharpitPressable)
                        }
                    }
                }
            }
            // Cards stand nearer the edges than words do.
            .padding(.horizontal, -SharpitSpacing.xs)
            .steelColumn(.wide)
            .environment(\.sharpitElevation, .sheet)
            .padding(.top, 2)
            .padding(.bottom, 32)
        }
        .steelScroll()
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 100 } action: { _, next in
            withAnimation(SharpitMotion.gated(.easeOut(duration: 0.2))) { isUnder = next }
        }
        .steelBar(isUnder ? chain : "", choices: links, openCoach: discuss)
        .steelPage(isOfCards: true)
        .task(id: brick.legs.lazy.compactMap(\.goalId).first) { await desk.readGoal(brick.legs.lazy.compactMap(\.goalId).first) { goal = $0 } }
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
    private var chain: String { SteelChainHead.words(brick.legs.map(\.displayType)) }

    private var links: [SteelChoice] {
        brick.legs.map { leg in
            SteelChoice(title: String(localized: "\(leg.displayType) déjà fait"), effect: String(localized: "Relier à ton activité")) {
                linking = leg
            }
        }
    }

    private func discuss() { open(.discuss(CoachDiscuss.describe(.plannedSession(sessionId: brick.legs[0].id), name: chain))) }

    private var hour: Double? { SteelSessionReading.clock(brick.legs[0].startTime) }

    /// Each leg's day is changed on its own page: here it is only said.
    private var head: some View {
        SteelChainHead(name: String(localized: "Enchaînement"), chain: chain, moment: SteelWords.moment(brick.date, hour: hour), isKey: brick.isKey)
    }

    private var figures: [SteelDoneFigure] {
        [
            brick.totalDurationMin.map { SteelDoneFigure(String(localized: "Durée"), SteelWords.duration($0)) },
            brick.totalLoad.map { .load($0, String(localized: "Charge prévue"), usualDay: usualDay) },
        ].compactMap(\.self)
    }

    /// What the coach wrote of each leg, said once when it wrote the same.
    static func why(_ legs: [V1PlannedSessionItem]) -> String? {
        let words = legs.compactMap(\.rationale).filter { !$0.isEmpty }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return words.isEmpty ? nil : words.joined(separator: "\n\n")
    }

    @ViewBuilder
    private var ready: some View {
        let sky = brick.legs.first { PlannedSessionPreview.isAhead($0) && $0.conditions != nil }?.conditions
        let card = sky.flatMap { SteelGroundCard(sport: .triathlon, conditions: $0, hour: hour) }
        let watched = brick.legs.filter { desk.watchState(of: $0) != nil }
        if card != nil || !watched.isEmpty {
            SteelCardGroup(title: String(localized: "Te préparer")) {
                card
                if !watched.isEmpty {
                    SteelDoneCard(title: String(localized: "Sur ta montre")) {
                        VStack(spacing: 0) {
                            ForEach(watched) { leg in
                                SteelWatchRow(desk: desk, item: leg, name: leg.displayType, mark: Self.mark(leg.activityType)).environment(\.steelIsLastRow, leg.id == watched.last?.id)
                            }
                        }
                        .padding(.vertical, -SharpitSpacing.xs)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var muscles: some View {
        let shares = SteelMuscleLoad.portions(of: SteelMuscleLoad.of(brick.legs.map { (sport: $0.activityType, load: $0.load, minutes: Double($0.durationMin ?? 0)) }))
        if !shares.isEmpty {
            SteelCardGroup(title: SteelDoneGroup.muscles.title(of: .triathlon)) { SteelMusclesCard(title: String(localized: "Ce qu’elle va demander"), shares: shares) }
        }
    }

    private static func mark(_ sport: V1ActivityType) -> SteelEngraving { SteelEngraving(mark: .symbol(sport.steelSymbol), ink: sport.steelInk, isLit: true) }

    /// Back to back, a short break where the sport changes.
    @ViewBuilder
    private var lines: some View {
        let shapes = brick.legs.map { SteelLegReading.shape(of: SteelLegReading.legs(of: $0)) }
        let lengths = brick.legs.map { Double($0.durationMin ?? 0) }
        let total = lengths.reduce(0, +)
        if total > 0, shapes.allSatisfy({ $0 != nil }) {
            SteelDoneCard(title: String(localized: "D’un bout à l’autre")) {
                GeometryReader { proxy in
                    let gap: CGFloat = 12
                    let width = proxy.size.width - gap * CGFloat(brick.legs.count - 1)
                    HStack(spacing: gap) {
                        ForEach(Array(brick.legs.enumerated()), id: \.element.id) { index, leg in
                            VStack(spacing: SharpitSpacing.xs) {
                                SteelLine(shape: shapes[index] ?? [], height: 92)
                                Image(systemName: leg.activityType.steelSymbol).font(.system(size: 17, weight: .medium)).foregroundStyle(leg.activityType.steelInk.color).frame(height: 22)
                            }
                            .frame(width: max(24, width * lengths[index] / total))
                        }
                    }
                }
                .frame(height: 122)
                if let hour {
                    HStack {
                        Text(SteelWords.clock(hour))
                        Spacer()
                        Text(SteelWords.clock(hour + total / 60))
                    }
                    .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func leg(_ leg: V1PlannedSessionItem) -> some View {
        SteelDoneCard {
            VStack(alignment: .leading, spacing: 0) {
                Button { opened = leg } label: {
                    HStack(spacing: SharpitSpacing.sm) {
                        Self.mark(leg.activityType)
                        Text(leg.displayType).font(SteelType.font(19, weight: .semibold, relativeTo: .title3)).frame(maxWidth: .infinity, alignment: .leading)
                        if let minutes = leg.durationMin { Text(SteelWords.duration(minutes)).font(SteelType.row).monospacedDigit() }
                        SteelPoint()
                    }
                    .padding(.bottom, SharpitSpacing.sm)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint("Ouvre cette séance")
                ForEach(SteelLegReading.legs(of: leg)) { step in
                    SteelStepRow(leg: step).overlay(alignment: .top) { CliniqueDivider() }.accessibilityElement(children: .combine)
                }
            }
            .padding(.bottom, -SharpitSpacing.xs)
        }
    }

    private func change(to leg: V1PlannedSessionItem) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            Image(systemName: "arrow.left.arrow.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
            Text(leg.activityType == .run ? String(localized: "Change de chaussures, repars tout de suite") : String(localized: "Enchaîne sans pause")).font(SteelType.font(16)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, SharpitSpacing.md)
    }
}

/// The head of sports done one after the other, to come or done.
struct SteelChainHead: View {
    let name: String
    let chain: String
    let moment: String
    var isKey = false

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SteelSportDisc(symbol: V1ActivityType.triathlon.symbolName, ink: .indigo)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: SharpitSpacing.xs) {
                    SteelSportName(name: name, ink: .indigo)
                    if isKey { CliniqueStatusPill(String(localized: "Séance clé"), status: .good) }
                }
                SteelSentence(chain).accessibilityAddTraits(.isHeader)
            }
            Text(moment).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// « Vélo puis course ».
    static func words(_ sports: [String]) -> String {
        sports.enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercasedFirst }.joined(separator: String(localized: " puis "))
    }
}
