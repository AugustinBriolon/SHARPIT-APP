import SwiftUI

/// How the app words and colours a muscle's freshness; the figures are the web's (SHARPIT ADR-151).
enum MuscleFreshnessReadout {
    enum Filter: Hashable, CaseIterable {
        case all, recovered, fatigued, exhausted
    }

    /// How many muscles Santé's card shows.
    static let highlightCount = 6

    static func name(_ entry: V1MuscleFreshnessEntry) -> String { ExerciseAnatomy.muscle(entry.muscle) }

    /// « Fatigué · 45 % », and « · selon toi » while the athlete's word holds.
    static func line(_ entry: V1MuscleFreshnessEntry) -> String {
        let base = "\(word(entry.state)) · \(entry.freshnessPct) %"
        return entry.overriddenAt == nil ? base : base + String(localized: " · selon toi")
    }

    /// What the athlete can say of a muscle (SHARPIT ADR-158), and the freshness it stands for.
    static let feelings: [(label: String, freshnessPct: Int)] = [
        (String(localized: "Frais"), 100),
        (String(localized: "Un peu fatigué"), 70),
        (String(localized: "Fatigué"), 50),
        (String(localized: "Très fatigué"), 25),
    ]

    static func status(_ state: V1MuscleFreshnessEntry.State) -> CliniqueStatus {
        switch state {
        case .recovered: .good
        case .fatigued: .watch
        case .exhausted: .alert
        case .calibrating: .unknown
        }
    }

    static func word(_ state: V1MuscleFreshnessEntry.State) -> String {
        switch state {
        case .recovered: String(localized: "Récupéré")
        case .fatigued: String(localized: "Fatigué")
        case .exhausted: String(localized: "Épuisé")
        case .calibrating: String(localized: "Étalonnage")
        }
    }

    /// What an empty list says: nothing tired is good news, nothing read yet says what fills it.
    static func empty(_ filter: Filter, hasMuscles: Bool) -> (title: String, detail: String?) {
        guard hasMuscles else {
            return (
                String(localized: "Rien à lire pour l'instant"),
                String(localized: "Après ta prochaine séance, chaque muscle aura son état ici.")
            )
        }
        switch filter {
        case .all, .recovered:
            return (String(localized: "Aucun muscle récupéré pour l'instant"), String(localized: "Ils se rechargent : laisse-leur un peu de temps."))
        case .fatigued:
            return (String(localized: "Aucun muscle fatigué"), String(localized: "Tout va bien de ce côté."))
        case .exhausted:
            return (String(localized: "Aucun muscle épuisé"), String(localized: "Tout va bien : tu peux charger normalement."))
        }
    }

    static func filterLabel(_ filter: Filter) -> String {
        switch filter {
        case .all: String(localized: "Tous")
        case .recovered: String(localized: "Récupérés")
        case .fatigued: String(localized: "Fatigués")
        case .exhausted: String(localized: "Épuisés")
        }
    }

    /// The most tired first; a muscle still calibrating says nothing yet, so it goes last.
    static func ranked(_ muscles: [V1MuscleFreshnessEntry], filter: Filter = .all) -> [V1MuscleFreshnessEntry] {
        muscles
            .filter { entry in
                switch filter {
                case .all: true
                case .recovered: entry.state == .recovered
                case .fatigued: entry.state == .fatigued
                case .exhausted: entry.state == .exhausted
                }
            }
            .sorted { lhs, rhs in
                let lhsCalibrating = lhs.state == .calibrating, rhsCalibrating = rhs.state == .calibrating
                if lhsCalibrating != rhsCalibrating { return rhsCalibrating }
                return lhs.freshnessPct < rhs.freshnessPct
            }
    }

    /// Santé's card: the muscles that carry a reading, most tired first; none until two sessions
    /// have calibrated one.
    static func highlights(_ muscles: [V1MuscleFreshnessEntry]) -> [V1MuscleFreshnessEntry] {
        Array(ranked(muscles).filter { $0.state != .calibrating }.prefix(highlightCount))
    }

    /// Lit steps of the five-step bar: 0 % lights one, 100 % all five.
    static func litSteps(_ pct: Int) -> Int { min(5, max(1, Int((Double(pct) / 20).rounded(.up)))) }

    /// Where a muscle sits on the figure's 100 × 200 grid, both sides together.
    static func frame(of muscle: Muscle, front: Bool) -> CGRect {
        let points = MuscleOutlines.muscles(front: front).filter { $0.0 == muscle }.flatMap(\.1.points)
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let minY = points.map(\.y).min(), let maxY = points.map(\.y).max()
        else { return CGRect(x: 0, y: 0, width: 100, height: 200) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// The face of the body a muscle is drawn on, for its icon.
    static func showsFront(_ muscle: Muscle) -> Bool {
        MuscleOutlines.muscles(front: true).contains { $0.0 == muscle }
    }
}

// MARK: - Pieces

/// Five capsules, lit up to the reading in its status' hue.
struct MuscleFreshnessBar: View {
    let entry: V1MuscleFreshnessEntry

    var body: some View {
        let lit = MuscleFreshnessReadout.litSteps(entry.freshnessPct)
        let hue = MuscleFreshnessReadout.status(entry.state).mark
        HStack(spacing: 3) {
            ForEach(0..<5, id: \.self) { step in
                Capsule()
                    .fill(step < lit ? hue.opacity(step == lit - 1 ? 1 : 0.35) : SharpitColor.outline)
                    .frame(width: 8, height: 18)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The muscle on its face of the body, framed close in a round tile, in its status' hue.
struct MuscleFreshnessIcon: View {
    let entry: V1MuscleFreshnessEntry
    private let side: CGFloat = 48

    var body: some View {
        let muscle = Muscle(rawValue: entry.muscle)
        let front = muscle.map(MuscleFreshnessReadout.showsFront) ?? true
        let frame = muscle.map { MuscleFreshnessReadout.frame(of: $0, front: front) }
            ?? CGRect(x: 0, y: 0, width: 100, height: 200)
        // Grid units to points, so the muscle with a margin around it fills the tile.
        let scale = side / (max(frame.width, frame.height) * 1.6)
        let hue = MuscleFreshnessReadout.status(entry.state).mark
        MuscleFigure(front: front) { drawn, _ in drawn == muscle ? hue : nil }
            .frame(width: 100 * scale, height: 200 * scale)
            .offset(x: side / 2 - frame.midX * scale, y: side / 2 - frame.midY * scale)
            .frame(width: side, height: side, alignment: .topLeading)
            .background(SharpitColor.tile.opacity(0.5))
            .clipShape(.circle)
    }
}

/// One muscle: its icon, its name, the state and the figure, the bar.
struct MuscleFreshnessRow: View {
    let entry: V1MuscleFreshnessEntry

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            MuscleFreshnessIcon(entry: entry)
            VStack(alignment: .leading, spacing: 3) {
                Text(MuscleFreshnessReadout.name(entry))
                    .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1)
                Text(MuscleFreshnessReadout.line(entry))
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MuscleFreshnessBar(entry: entry)
        }
        .padding(.vertical, SharpitSpacing.xs)
        .accessibilityElement(children: .combine)
    }
}

/// Both faces of the body, each muscle in its status' hue; calibrating ones stay grey.
struct MuscleFreshnessBodyMap: View {
    let muscles: [V1MuscleFreshnessEntry]

    var body: some View {
        let byMuscle = Dictionary(uniqueKeysWithValues: muscles.map { ($0.muscle, $0) })
        HStack(spacing: SharpitSpacing.lg) {
            ForEach([true, false], id: \.self) { front in
                MuscleFigure(front: front) { muscle, _ in
                    guard let entry = byMuscle[muscle.rawValue], entry.state != .calibrating else { return nil }
                    return MuscleFreshnessReadout.status(entry.state).mark
                }
                .frame(height: 260)
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Fraîcheur de tes muscles, de face et de dos"))
    }
}

// MARK: - Santé's card

/// « Fraîcheur musculaire » in Santé: the most tired muscles, the way to the whole body.
struct MuscleFreshnessCard: View {
    let store: MuscleFreshnessStore

    var body: some View {
        NavigationLink {
            MuscleFreshnessView(store: store)
        } label: {
            VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                HStack {
                    SanteSectionTitle(String(localized: "Fraîcheur musculaire"))
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
                let highlights = MuscleFreshnessReadout.highlights(store.reading?.muscles ?? [])
                if highlights.isEmpty {
                    Text("Deux séances suffisent pour étalonner tes muscles.")
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                        .foregroundStyle(SharpitColor.slate)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: SharpitSpacing.md), GridItem(.flexible())],
                              alignment: .leading, spacing: SharpitSpacing.sm) {
                        ForEach(highlights) { MuscleFreshnessTile(entry: $0) }
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityHint("Ouvre la fraîcheur de tous tes muscles")
    }
}

/// A muscle in the card's grid: the icon, then its name, its figure and its bar stacked.
private struct MuscleFreshnessTile: View {
    let entry: V1MuscleFreshnessEntry

    var body: some View {
        HStack(spacing: SharpitSpacing.xs) {
            MuscleFreshnessIcon(entry: entry)
            VStack(alignment: .leading, spacing: 3) {
                Text(MuscleFreshnessReadout.name(entry))
                    .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(entry.freshnessPct) %")
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                MuscleFreshnessBar(entry: entry)
                    .scaleEffect(0.8, anchor: .leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(MuscleFreshnessReadout.word(entry.state)), \(entry.freshnessPct) %")
    }
}

// MARK: - The page

/// Every muscle on a day: the body map, a filter by state, the list most tired first.
struct MuscleFreshnessView: View {
    let store: MuscleFreshnessStore
    @State private var filter: MuscleFreshnessReadout.Filter = .all

    var body: some View {
        Group {
            switch store.phase {
            case .unauthorized:
                SharpitStateMessage.sessionExpired()
            case .failed(let message):
                SharpitStateMessage.failed(message) { Task { await store.load() } }
            case .loading, .loaded:
                content
            }
        }
        .cliniqueSheet(wash: .neutral, height: 240)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                DayDetailDatePicker(
                    selectedDay: TrainingDayId.date(store.trainingDayId) ?? .now,
                    onSelect: { day in Task { await store.show(day: TrainingDayId.today(now: min(day, .now))) } }
                )
            }
        }
        .task { await store.load() }
    }

    private var content: some View {
        let muscles = store.reading?.muscles ?? []
        return ScrollView {
            VStack(alignment: .leading, spacing: SharpitSpacing.section) {
                Text("Fraîcheur musculaire")
                    .font(SharpitTypography.sectionTitle)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                MuscleFreshnessBodyMap(muscles: muscles)
                SharpitSegmentedControl(
                    selection: $filter,
                    options: MuscleFreshnessReadout.Filter.allCases.map {
                        .init(value: $0, label: MuscleFreshnessReadout.filterLabel($0))
                    }
                )
                let ranked = MuscleFreshnessReadout.ranked(muscles, filter: filter)
                if ranked.isEmpty, store.reading != nil {
                    let empty = MuscleFreshnessReadout.empty(filter, hasMuscles: !muscles.isEmpty)
                    SharpitAllClear(title: empty.title, detail: empty.detail)
                        .transition(.opacity)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(ranked.enumerated()), id: \.element.id) { index, entry in
                            if index > 0 { CliniqueDivider() }
                            if store.isToday {
                                // Today only: how a muscle feels is said for now, held 48 h.
                                Menu {
                                    Section(String(localized: "Comment le sens-tu ?")) {
                                        ForEach(MuscleFreshnessReadout.feelings, id: \.freshnessPct) { feeling in
                                            Button(feeling.label) {
                                                Task { await store.adjust(muscle: entry.muscle, to: feeling.freshnessPct) }
                                            }
                                        }
                                    }
                                    if entry.overriddenAt != nil {
                                        Button(String(localized: "Revenir au calcul")) {
                                            Task { await store.adjust(muscle: entry.muscle, to: nil) }
                                        }
                                    }
                                } label: {
                                    MuscleFreshnessRow(entry: entry)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint(String(localized: "Dis comment tu sens ce muscle"))
                            } else {
                                MuscleFreshnessRow(entry: entry)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, SharpitSpacing.pageInset)
            .padding(.vertical, SharpitSpacing.md)
            .redacted(reason: store.reading == nil ? .placeholder : [])
        }
        .scrollsToTop(whenChanged: store.trainingDayId)
    }
}
