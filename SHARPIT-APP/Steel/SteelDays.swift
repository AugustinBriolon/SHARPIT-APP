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
            .sheet(isPresented: $isPicking) { month }
    }

    private var month: some View {
        let weeks = SharpitWeeks(offsets: SharpitWeeks.history)
        func pick(_ date: Date) { select(TrainingDayId.today(now: date)) }
        return SharpitCalendarSheet(
            title: String(localized: "Jour"), initial: date, weeks: weeks, range: weeks.selectableDates.lowerBound...Date.now,
            marks: SharpitCalendarMark.dataMarks(in: weeks) { marker?[TrainingDayId.today(now: $0)] },
            legend: marker == nil ? [] : [(.filled, String(localized: "Données")), (.muted, String(localized: "Aucune donnée"))],
            onPick: pick, onToday: { pick(.now) }
        )
        .task { await marker?.ensure(around: date) }
    }
}

/// A title that opens something: its words and the system's own chevron.
struct SteelTitleLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        HStack(spacing: 5) {
            Text(title).font(SteelType.font(15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8).contentTransition(.identity)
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
    var openCoach: (() -> Void)?
    var refresh: (() async -> Void)?
    /// False where a graph chooses the day: the page then stays put.
    var turns = true
    let select: (String) -> Void
    /// Drawn for the day shown and, while a finger turns it, for the days beside.
    @ViewBuilder let content: (String) -> Content

    var body: some View {
        ScrollView { column(day) }
            .scrollsToTop(whenChanged: day)
            .scrollDismissesKeyboard(.interactively)
            .steelScroll()
            .modifier(SteelRefresh(refresh: refresh))
            .modifier(SteelTurning(isOn: turns, day: day, select: select, beside: column))
            .steelBar(name(day), openCoach: openCoach)
            .toolbar { ToolbarItem(placement: .principal) { SteelDayTitle(day: day, name: name, marker: marker, select: select) } }
            .steelPage()
    }

    private func column(_ day: String) -> some View {
        VStack(alignment: .leading, spacing: 0) { content(day) }.steelColumn().padding(.top, 4).padding(.bottom, 32)
    }
}

private struct SteelTurning<Beside: View>: ViewModifier {
    let isOn: Bool
    let day: String
    let select: (String) -> Void
    let beside: (String) -> Beside

    func body(content: Content) -> some View {
        if isOn { content.steelDays(day, select: select, beside: beside) } else { content.transaction(value: day) { $0.animation = nil } }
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
        // The page that comes is already in place: only its words change, all at once.
        transaction(value: date) { $0.animation = nil }
            .daySwipe(day: date, turn: step, onSelect: select) { date in
                // Stilled inside the scroll view: around it, the page would jump to its place while the other slides.
                ScrollView { beside(date).transaction { ($0.animation, $0.disablesAnimations) = (nil, true) } }.steelScroll().scrollDisabled(true)
            }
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
        .padding(.top, 8)
    }
}
