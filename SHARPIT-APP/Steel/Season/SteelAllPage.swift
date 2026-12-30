import Observation
import SwiftUI

/// The whole history, page by page, as the server gives it.
@Observable
final class SteelHistory {
    private(set) var activities: [V1ActivityListItem]
    private(set) var hasMore = false
    private(set) var failure: String?
    private(set) var hasAnswer: Bool

    private let desk: SteelSessionDesk
    private var isReading = false
    private static let page = 60

    init(desk: SteelSessionDesk) {
        self.desk = desk
        let kept = desk.activities.storedActivityPage(limit: Self.page) ?? []
        activities = kept
        hasAnswer = !kept.isEmpty
    }

    func load() async {
        await read(before: nil)
    }

    /// The sessions before the oldest one shown.
    func loadMore() async {
        guard hasMore, let oldest = activities.last?.date else { return }
        await read(before: oldest)
    }

    private func read(before date: Date?) async {
        guard !isReading else { return }
        isReading = true
        defer { isReading = false }
        do {
            let page = try await desk.activities.activityPage(before: date, limit: Self.page, token: try await desk.tokenProvider())
            let merged = ActivityHistory.merge(date == nil ? [] : activities, with: page)
            // A page that adds nothing ends the history, rather than asking for it again and again.
            hasMore = page.count == Self.page && (date == nil || merged.count > activities.count)
            // The same list set again while a pull ends would leave the page stuck pulled down.
            if merged != activities { activities = merged }
            (failure, hasAnswer) = (nil, true)
        } catch is CancellationError {
        } catch {
            if activities.isEmpty {
                failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "L’historique"))
            } else if date == nil {
                SharpitWriteFailures.shared.reportStaleRead(String(localized: "Historique non actualisé."))
            }
        }
    }

    /// Whether older sessions may still be shown: past the start of the period asked for, none can.
    static func goesOn(hasMore: Bool, oldest: Date?, period: ActivityFilter.Period, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard hasMore, let oldest, let start = period.start(now: now, calendar: calendar) else { return hasMore }
        return oldest >= start
    }
}

/// Every session done, week by week, found by a word, a sport or a length.
struct SteelAllPage: View {
    let store: SteelSeasonStore
    let usualDay: Double?
    let open: SteelOpener

    @State private var history: SteelHistory
    @State private var filter = ActivityFilter()
    @State private var done: SteelDoneOpening?

    init(store: SteelSeasonStore, usualDay: Double?, open: @escaping SteelOpener) {
        self.store = store
        self.usualDay = usualDay
        self.open = open
        _history = State(initialValue: SteelHistory(desk: store.desk))
    }

    var body: some View {
        let shown = filter.apply(to: history.activities)
        SteelLeaf(small: small) {
            search.padding(.top, SharpitSpacing.md)
            SteelWordFlow {
                SteelSentence(String(localized: "Montre"), size: 19)
                GlassMenu(sportName, size: 19, choices: sports)
                GlassMenu(lengthName, size: 19, choices: lengths)
                SteelSentence(filter.period == .all ? String(localized: "sur") : String(localized: "sur les"), size: 19)
                GlassMenu(filter.period.label.lowercasedFirst + ".", size: 19, choices: periods)
            }
            .padding(.top, SharpitSpacing.md)
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(ActivityHistory.weeks(shown)) { week in
                    SteelHead(title: week.title, trailing: week.summary.replacingOccurrences(of: " · ", with: ", ")).padding(.top, SharpitSpacing.xl).padding(.bottom, 4)
                    ForEach(week.activities) { row($0) }
                }
                foot(isEmpty: shown.isEmpty)
            }
        }
        .refreshable { await history.load() }
        .task { await history.load() }
        .steelDone($done, desk: store.desk, usualDay: usualDay) { opening in
            open(opening)
            // Changed or taken away from its own page: the list is read again.
            if case .sessionDone = opening { Task { await history.load() } }
        }
    }

    private var small: String {
        let year = store.thisYear
        return String(localized: "\(year.sessions) séances, \(Int((year.seconds / 3_600).rounded())) h cette année")
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(SharpitColor.slate)
            TextField("Cherche une séance", text: $filter.query, prompt: Text("Cherche une séance").foregroundStyle(SteelColor.prompt)).font(SteelType.label).submitLabel(.search).autocorrectionDisabled()
            if !filter.query.isEmpty {
                Button { filter.query = "" } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Effacer")
            }
        }
        .padding(.leading, 18).padding(.trailing, 6)
        .frame(minHeight: 52)
        .steelTile()
    }

    private var sportName: String { filter.sport?.label.lowercasedFirst ?? String(localized: "tous les sports") }
    private var lengthName: String { filter.effortTime == .any ? String(localized: "de toute durée.").trimmingCharacters(in: ["."]) : filter.effortTime.label.lowercasedFirst }

    private var sports: [SteelChoice] {
        [SteelChoice(title: String(localized: "tous les sports").capitalizedStart, isChosen: filter.sport == nil) { withAnimation(.smooth) { filter.sport = nil } }]
            + ActivityFilter.sports(in: history.activities).map { sport in
                SteelChoice(title: sport.label, isChosen: filter.sport == sport) { withAnimation(.smooth) { filter.sport = sport } }
            }
    }

    private var lengths: [SteelChoice] {
        ActivityFilter.EffortTime.allCases.map { length in
            SteelChoice(title: length.label, isChosen: filter.effortTime == length) { withAnimation(.smooth) { filter.effortTime = length } }
        }
    }

    private var periods: [SteelChoice] {
        ActivityFilter.Period.allCases.map { period in
            SteelChoice(title: period.label, isChosen: filter.period == period) { withAnimation(.smooth) { filter.period = period } }
        }
    }

    private func row(_ activity: V1ActivityListItem) -> some View {
        let name = activity.said.name
        return Button { done = SteelDoneOpening(id: activity.id) } label: {
            SteelItem(name: name, note: SteelWords.date(activity.date), mark: SteelEngraving(mark: .symbol(activity.face.symbol), ink: activity.face.ink, isLit: true)) {
                VStack(alignment: .trailing, spacing: 1) {
                    SteelItemValue(text: activity.duration.map { SteelWords.duration(Int(($0 / 60).rounded())) } ?? "")
                    if let metres = activity.distanceM, metres > 0 {
                        Text(SteelMeasureWords.kilometres(metres)).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .onAppear { store.desk.recordings.prepare([activity.id]) }
    }

    @ViewBuilder
    private func foot(isEmpty: Bool) -> some View {
        let goesOn = SteelHistory.goesOn(hasMore: history.hasMore, oldest: history.activities.last?.date, period: filter.period)
        if goesOn, !isEmpty {
            ProgressView().frame(maxWidth: .infinity, minHeight: 60)
                .onAppear { Task { await history.loadMore() } }
                .id(history.activities.count)
        } else if isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if let failure = history.failure {
                    Text(failure).font(SteelType.label).foregroundStyle(SharpitColor.slate)
                    GlassWord(String(localized: "réessayer ?"), size: 19) { Task { await history.load() } }
                } else if !history.hasAnswer {
                    Text("Je lis tes séances").font(SteelType.label).foregroundStyle(SharpitColor.slate)
                } else if filter.isActive {
                    Text("Rien ne correspond.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
                    if goesOn { GlassWord(String(localized: "Chercher plus loin"), size: 19) { Task { await history.loadMore() } } }
                } else {
                    Text("Tes séances arriveront ici.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
                }
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }
}
