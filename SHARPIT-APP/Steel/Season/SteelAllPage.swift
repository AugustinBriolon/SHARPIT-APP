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
            (activities, failure, hasAnswer) = (merged, nil, true)
        } catch is CancellationError {
        } catch {
            if activities.isEmpty { failure = SharpitErrorGuidance.message(for: error, subject: String(localized: "L’historique")) }
        }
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
    @Namespace private var doors

    init(store: SteelSeasonStore, usualDay: Double?, open: @escaping SteelOpener) {
        self.store = store
        self.usualDay = usualDay
        self.open = open
        _history = State(initialValue: SteelHistory(desk: store.desk))
    }

    var body: some View {
        let shown = filter.apply(to: history.activities)
        SteelLeaf(small: small, back: String(localized: "Saison")) {
            search.padding(.top, 14)
            SteelWordFlow {
                SteelSentence(String(localized: "Montre"), size: 22)
                GlassMenu(sportName, size: 22, choices: sports)
                GlassMenu(lengthName, size: 22, choices: lengths)
            }
            .padding(.top, 18)
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(ActivityHistory.weeks(shown)) { week in
                    SteelHead(title: week.title, trailing: week.summary.replacingOccurrences(of: " · ", with: ", ")).padding(.top, 28).padding(.bottom, 4)
                    ForEach(week.activities) { row($0) }
                }
                foot(isEmpty: shown.isEmpty)
            }
        }
        .task { await history.load() }
        .steelDone($done, desk: store.desk, usualDay: usualDay, back: String(localized: "Tes séances"), doors: doors) { opening in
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
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).opacity(0.7)
            TextField("Cherche une séance", text: $filter.query, prompt: Text("Cherche une séance").foregroundStyle(.primary.opacity(0.62))).font(SteelType.label).submitLabel(.search).autocorrectionDisabled()
            if !filter.query.isEmpty {
                Button { filter.query = "" } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).frame(width: 44, height: 44).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Effacer")
            }
        }
        .padding(.leading, 18).padding(.trailing, 6)
        .frame(minHeight: 52)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var sportName: String { filter.sport?.label.lowercasedFirst ?? String(localized: "tous les sports") }
    private var lengthName: String { filter.effortTime == .any ? String(localized: "de toute durée.") : filter.effortTime.label.lowercasedFirst + "." }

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

    private func row(_ activity: V1ActivityListItem) -> some View {
        let name = SteelSessionReading.titled(activity.plannedSession?.title ?? activity.title, sport: activity.type).name
        return Button { done = SteelDoneOpening(id: activity.id) } label: {
            SteelItem(name: name, note: SteelWords.date(activity.date), mark: SteelEngraving(mark: .symbol(activity.type.steelSymbol), ink: activity.type.steelInk, isLit: true)) {
                VStack(alignment: .trailing, spacing: 1) {
                    SteelItemValue(text: activity.duration.map { SteelWords.duration(Int(($0 / 60).rounded())) } ?? "")
                    if let metres = activity.distanceM, metres > 0 {
                        Text(SteelMeasureWords.kilometres(metres)).font(SteelType.font(14, relativeTo: .subheadline)).opacity(0.78)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .matchedTransitionSource(id: AnyHashable(activity.id), in: doors)
    }

    @ViewBuilder
    private func foot(isEmpty: Bool) -> some View {
        if history.hasMore, !isEmpty {
            ProgressView().frame(maxWidth: .infinity, minHeight: 60)
                .onAppear { Task { await history.loadMore() } }
                .id(history.activities.count)
        } else if isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if let failure = history.failure {
                    Text(failure).font(SteelType.label).opacity(0.82)
                    GlassWord(String(localized: "réessayer ?"), size: 20) { Task { await history.load() } }
                } else if !history.hasAnswer {
                    Text("Je lis tes séances").font(SteelType.label).opacity(0.82)
                } else if filter.isActive {
                    Text("Rien ne correspond.").font(SteelType.label).opacity(0.82)
                    if history.hasMore { GlassWord(String(localized: "Chercher plus loin"), size: 20) { Task { await history.loadMore() } } }
                } else {
                    Text("Tes séances arriveront ici.").font(SteelType.label).opacity(0.82)
                }
            }
            .padding(.top, 34)
        }
    }
}
