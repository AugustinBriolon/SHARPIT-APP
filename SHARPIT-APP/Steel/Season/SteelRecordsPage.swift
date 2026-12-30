import SwiftUI

/// One best mark at a time: its figure, its place among the others, and what came close.
struct SteelRecordsPage: View {
    let store: SteelSeasonStore
    let usualDay: Double?
    let open: SteelOpener

    @State private var sport: RecordSport
    @State private var index: Int?
    @State private var done: SteelDoneOpening?
    /// The other record whose best marks are shown.
    @State private var unfolded: String?

    /// A distance run or a duration held at full power.
    struct Mark: Identifiable, Equatable {
        var id: String
        var label: String
        var figure: String
        var unit: String?
        var note: String
        /// Its height on the line: the higher, the stronger.
        var strength: Double
        var entries: [V1RecordEntry]
        var activityId: String?
    }

    init(store: SteelSeasonStore, usualDay: Double?, sport: RecordSport = .run, open: @escaping SteelOpener) {
        self.store = store
        self.usualDay = usualDay
        self.open = open
        _sport = State(initialValue: sport)
    }

    var body: some View {
        let marks = Self.marks(of: store.records.records, for: sport)
        let shown = marks.indices.contains(index ?? -1) ? index ?? 0 : Self.opening(marks)
        SteelLeaf(small: String(localized: "Tes records")) {
            if let records = store.records.records, !records.isEmpty {
                SteelAsk(lead: marks.isEmpty ? "" : sport.label + ",", word: (marks.isEmpty ? sport.label : marks[shown].label) + ".", choices: sports(records, shown: shown), size: 26)
                .padding(.top, SharpitSpacing.xs)
                if !marks.isEmpty {
                    figure(marks[shown]).padding(.top, SharpitSpacing.lg)
                    if marks.count > 1 { SteelMarksLine(marks: marks, ink: sport.activityType.steelInk, shown: shown) { pick($0, of: marks) }.padding(.top, SharpitSpacing.xl) }
                    close(marks[shown]).padding(.top, SharpitSpacing.xl)
                }
                others(records).padding(.top, SharpitSpacing.xl)
            } else {
                empty.padding(.top, SharpitSpacing.xs)
            }
        }
        .task { await store.records.load() }
        .steelDone($done, desk: store.desk, usualDay: usualDay, open: open)
    }

    @ViewBuilder
    private var empty: some View {
        if case .failed(let message) = store.records.phase {
            SteelWordFlow {
                SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                GlassWord(String(localized: "réessayer ?")) { Task { await store.records.load() } }
            }
            Text(message).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
        } else {
            SteelSentence(store.records.records == nil ? String(localized: "Je lis tes records") : String(localized: "Tes records arriveront avec tes séances."), size: 26)
        }
    }

    // MARK: - Choosing

    /// One word for both: a sport opens its marks.
    private func sports(_ records: V1Records, shown: Int) -> [SteelChoice] {
        RecordSport.allCases.map { option in
            let marks = Self.marks(of: records, for: option).enumerated().map { place, mark in
                SteelChoice(title: mark.label, effect: [mark.figure, mark.unit].compactMap(\.self).joined(separator: " "), isChosen: option == sport && place == shown) {
                    withAnimation(.smooth) { (sport, index) = (option, place) }
                }
            }
            return SteelChoice(title: option.label, isChosen: option == sport, children: marks) { withAnimation(.smooth) { (sport, index) = (option, nil) } }
        }
    }

    private func pick(_ place: Int, of marks: [Mark]) {
        guard place != index, marks.indices.contains(place) else { return }
        SharpitHaptics.play(.notch(major: false))
        withAnimation(.snappy(duration: 0.24)) { index = place }
    }

    // MARK: - Saying

    private func figure(_ mark: Mark) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(mark.figure).font(SteelType.font(56, weight: .semibold, relativeTo: .largeTitle)).tracking(-2).contentTransition(.numericText())
                if let unit = mark.unit { Text(unit).font(SteelType.font(26, weight: .semibold, relativeTo: .title3)) }
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            Text(mark.note).font(SteelType.label).foregroundStyle(SharpitColor.slate)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func close(_ mark: Mark) -> some View {
        if mark.entries.count > 1 {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Tes meilleurs : \(mark.label)")).padding(.bottom, 4)
                ForEach(mark.entries.prefix(5)) { entry in
                    row(name: entry.displayValue, value: SteelSeasonWords.day(entry.date), note: entry.title, id: entry.activityId)
                }
            }
        } else if let id = mark.activityId {
            SteelSoftButton(String(localized: "Voir la séance")) { done = SteelDoneOpening(id: id) }
        }
    }

    @ViewBuilder
    private func others(_ records: V1Records) -> some View {
        let kinds = records.categories(for: sport).filter { !$0.entries.isEmpty }
        if !kinds.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Autres records")).padding(.bottom, 4)
                ForEach(kinds) { kind in
                    if kind.entries.count > 1 {
                        ranking(kind)
                    } else if let best = kind.entries.first {
                        row(name: kind.label, value: best.displayValue, note: SteelSeasonWords.day(best.date), id: best.activityId)
                    }
                }
            }
        }
    }

    /// Its best mark, and at the touch the ones behind it, each opening its session.
    @ViewBuilder
    private func ranking(_ kind: V1RecordCategory) -> some View {
        let isOpen = unfolded == kind.key
        if let best = kind.entries.first {
            Button { withAnimation(.snappy(duration: 0.28)) { unfolded = isOpen ? nil : kind.key } } label: {
                SteelItem(name: kind.label, note: SteelSeasonWords.day(best.date)) {
                    HStack(spacing: 8) {
                        SteelItemValue(text: best.displayValue)
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).opacity(0.6).rotationEffect(.degrees(isOpen ? 180 : 0))
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? String(localized: "Ouvert") : String(localized: "Fermé"))
            if isOpen {
                VStack(spacing: 0) {
                    ForEach(kind.entries.prefix(5)) { entry in
                        row(name: entry.displayValue, value: SteelSeasonWords.day(entry.date), note: entry.title, id: entry.activityId)
                    }
                }
                .padding(.leading, 16)
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func row(name: String, value: String, note: String?, id: String?) -> some View {
        if let id {
            Button { done = SteelDoneOpening(id: id) } label: { SteelItem(name, value, note: note, opens: true) }.buttonStyle(.plain)
                .onAppear { store.desk.recordings.prepare([id]) }
        } else {
            SteelItem(name, value, note: note)
        }
    }

    // MARK: - Reading

    static func marks(of records: V1Records?, for sport: RecordSport) -> [Mark] {
        guard let records else { return [] }
        switch sport {
        case .run:
            return records.runBests.sorted { $0.meters < $1.meters }.compactMap { best in
                guard let first = best.entries.first, first.value > 0 else { return nil }
                let pace = first.value / Double(best.meters) * 1_000
                return Mark(
                    id: "run-\(best.meters)", label: best.label, figure: first.displayValue,
                    note: String(localized: "\(SteelMeasureWords.clock(pace)) au kilomètre, \(SteelSeasonWords.day(first.date))"),
                    strength: -pace, entries: best.entries, activityId: first.activityId
                )
            }
        case .bike:
            return records.powerCurve.sorted { $0.seconds < $1.seconds }.map { point in
                Mark(
                    id: "bike-\(point.seconds)", label: point.label, figure: "\(Int(point.watts.rounded()))", unit: String(localized: "watts"),
                    note: [SteelSeasonWords.day(point.date), point.title].compactMap(\.self).joined(separator: ", "),
                    strength: point.watts, entries: [], activityId: point.activityId
                )
            }
        case .swim: return []
        }
    }

    /// The five kilometres, the twenty minutes: the marks an athlete compares; else the middle one.
    static func opening(_ marks: [Mark]) -> Int {
        marks.firstIndex { ["run-5000", "bike-1200"].contains($0.id) } ?? marks.count / 2
    }
}

/// Every mark of a sport on one line, from the shortest to the longest; the finger goes from one to the
/// next.
private struct SteelMarksLine: View {
    let marks: [SteelRecordsPage.Mark]
    let ink: SteelInk
    let shown: Int
    let pick: (Int) -> Void

    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { proxy in
                let points = SteelCurve.points(marks.map(\.strength), in: proxy.size)
                ZStack(alignment: .topLeading) {
                    SteelCurve(values: marks.map(\.strength), ink: ink, endsWithBead: false)
                    ForEach(Array(points.enumerated()), id: \.offset) { place, point in
                        let side: CGFloat = place == shown ? 34 : 18
                        SteelBall(tint: place == shown ? ink.color : nil)
                            .padding(-SteelBall.margin)
                            .frame(width: side, height: side)
                            .position(point)
                    }
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    if let near = points.indices.min(by: { abs(points[$0].x - touch.location.x) < abs(points[$1].x - touch.location.x) }) { pick(near) }
                })
            }
            .frame(height: 150)
            HStack {
                Text(marks.first?.label ?? "")
                Spacer()
                Text(marks.last?.label ?? "")
            }
            .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
        .accessibilityElement()
        .accessibilityLabel("Tes records")
        .accessibilityValue(marks.indices.contains(shown) ? "\(marks[shown].label), \(marks[shown].figure)" : "")
        .accessibilityAdjustableAction { pick(shown + ($0 == .increment ? 1 : -1)) }
    }
}
