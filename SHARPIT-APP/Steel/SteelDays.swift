import SwiftUI

// Pages that show one day: a finger turns them sideways, their date opens the month.

/// The day a page shows, in the middle of its bar. Touched, it opens the month, where a mark says which
/// days hold something.
struct SteelDayTitle: View {
    let day: String
    var name: (String) -> String = TrainingDayId.displayName
    var marker: DataDaysMarker?
    let select: (String) -> Void

    @State private var isPicking = false

    private var date: Date { TrainingDayId.date(day) ?? .now }

    var body: some View {
        Button { isPicking = true } label: { SteelTitleLabel(name(day)) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Choisir un autre jour, ou glisser pour la veille")
            .steelPopover(isPresented: $isPicking, width: 340) { month }
    }

    private var month: some View {
        let weeks = SharpitWeeks(offsets: SharpitWeeks.history)
        func pick(_ date: Date) {
            isPicking = false
            select(TrainingDayId.today(now: date))
        }
        return SteelMonth(
            initial: date, weeks: weeks, range: weeks.selectableDates.lowerBound...Date.now,
            marks: SharpitCalendarMark.dataMarks(in: weeks) { marker?[TrainingDayId.today(now: $0)] },
            legend: marker == nil ? [] : [(.filled, String(localized: "Données")), (.muted, String(localized: "Aucune donnée"))],
            pick: pick, goToToday: { pick(.now) }
        )
        .task { await marker?.ensure(around: date) }
    }
}

/// The month out of the date it changes: touched, a day answers and the month goes.
struct SteelMonth: View {
    let initial: Date
    let weeks: SharpitWeeks
    var range: ClosedRange<Date>?
    let marks: [Date: SharpitCalendarMark]
    let legend: [(mark: SharpitCalendarMark, name: String)]
    let pick: (Date) -> Void
    let goToToday: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SharpitCalendarView(calendar: weeks.calendar, range: range ?? weeks.selectableDates, selected: initial, marks: marks, onPick: pick)
            HStack(spacing: 12) {
                ForEach(legend, id: \.name) { entry in
                    HStack(spacing: 5) {
                        SharpitCalendarMarkSwatch(mark: entry.mark)
                        Text(entry.name)
                    }
                }
                Spacer(minLength: 0)
                Button("Aujourd’hui", action: goToToday).font(SteelType.font(16, weight: .semibold)).foregroundStyle(SharpitColor.foreground).frame(minHeight: 44)
            }
            .font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 10).padding(.top, SharpitSpacing.sm).padding(.bottom, 4)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// A title that opens something: its words and the system's own chevron.
struct SteelTitleLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 5) {
            Text(title).font(SteelType.font(16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.identity)
            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

/// A page opened from another that shows one day.
struct SteelDayLeaf<Content: View>: View {
    let day: String
    var name: (String) -> String = TrainingDayId.displayName
    var marker: DataDaysMarker?
    var width = SteelWidth.reading
    var openCoach: (() -> Void)?
    var refresh: (() async -> Void)?
    /// The hue of the sky behind its head; nil lays it on the bare sheet.
    var sky: SteelInk?
    let select: (String) -> Void
    /// Drawn for the day shown and, while a finger turns it, for the days beside.
    @ViewBuilder let content: (String) -> Content
    @State private var drift = SteelSkyDepth()

    var body: some View {
        ScrollView { column(day) }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, depth in if sky != nil { drift.depth = depth } }
            .scrollsToTop(whenChanged: day)
            .scrollDismissesKeyboard(.interactively)
            .steelScroll()
            .modifier(SteelRefresh(refresh: refresh))
            .steelDays(day, select: select, beside: column)
            .steelBar(name(day), openCoach: openCoach)
            .toolbar { ToolbarItem(placement: .principal) { SteelDayTitle(day: day, name: name, marker: marker, select: select) } }
            .background { if let sky { SteelSky(ink: sky, drift: drift) } }
            .steelPage()
    }

    private func column(_ day: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { content(day) }.steelColumn(width).padding(.top, SharpitSpacing.xxs).padding(.bottom, 32)
    }
}

private struct SteelRefresh: ViewModifier {
    let refresh: (() async -> Void)?

    func body(content: Content) -> some View {
        if let refresh { content.refreshable { await refresh() } } else { content }
    }
}

extension View {
    /// Turns the page to the day before or after, as `DaySwipe` does. The page beside is drawn whole at
    /// once, its drawings not traced under the finger; `beside` gives what its scroll view holds.
    func steelDays<Beside: View>(_ day: String, select: @escaping (String) -> Void, @ViewBuilder beside: @escaping (String) -> Beside) -> some View {
        steelTurns(
            TrainingDayId.date(day) ?? .now, step: { DaySwipe.day(after: $0, from: $1) }, select: { select(TrainingDayId.today(now: $0)) }
        ) { beside(TrainingDayId.today(now: $0)) }
    }

    func steelTurns<Beside: View>(
        _ date: Date, step: @escaping (DaySwipe.Step, Date) -> Date?, select: @escaping (Date) -> Void, @ViewBuilder beside: @escaping (Date) -> Beside
    ) -> some View {
        modifier(SteelTurned(date: date))
            .daySwipe(day: date, turn: step, onSelect: select) { date in
                // Stilled inside the scroll view: around it, the page would jump to its place while the other slides.
                ScrollView { beside(date).environment(\.steelIsBeside, true).environment(\.steelIsTurned, true).transaction { ($0.animation, $0.disablesAnimations) = (nil, true) } }.steelScroll().scrollDisabled(true)
            }
    }
}

/// The page that comes is already in place: its words and its drawings change all at once. An animation bound to a
/// value ignores a nil one from above, and slid the rules over the words: it has to be disabled.
private struct SteelTurned: ViewModifier {
    let date: Date
    @State private var opened: Date?
    @State private var hasTurned = false

    func body(content: Content) -> some View {
        content
            .environment(\.steelIsTurned, hasTurned || opened.map { $0 != date } ?? false)
            .transaction(value: date) { ($0.animation, $0.disablesAnimations) = (nil, true) }
            .onAppear { if opened == nil { opened = date } }
            .onChange(of: date) { hasTurned = true }
    }
}

/// A day being read, or that could not be.
struct SteelDayPending: View {
    let isAsked: Bool
    let what: String
    let retry: () -> Void

    var body: some View {
        Group {
            if isAsked {
                SteelWordFlow {
                    SteelSentence(String(localized: "Je n’y arrive pas,"), size: 26)
                    GlassWord(String(localized: "réessayer ?"), action: retry)
                }
            } else {
                SteelSentence(what, size: 26)
            }
        }
        .padding(.top, SharpitSpacing.xs)
    }
}
