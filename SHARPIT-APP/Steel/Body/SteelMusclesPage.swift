import SwiftUI

/// How fresh each muscle is, and when it will be ready: the body in colours, time under it for a finger to slide, then every
/// muscle with its round (mock-up chosen by the athlete, 2027-01-02, `docs/adr/0129`).
struct SteelMusclesPage: View {
    let store: SteelBodyStore

    @State private var turntable = SteelTurntable(facing: 0.35)
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
    /// The muscle touched on the body, or on its round.
    @State private var chosen: String?
    /// Where the finger left the time; nil at now.
    @State private var moment: Date?

    private static let top = "muscles.top"

    private var read: [V1MuscleFreshnessEntry] { store.muscles.reading?.muscles ?? [] }
    private var course: SteelMuscleCourse? { SteelMuscleCourse(store.muscles.reading?.timeline) }

    var body: some View {
        let course = course, at = moment ?? openOn(course), muscles = at.flatMap { at in course?.entries(at: at, from: read) } ?? read
        ScrollViewReader { page in
            SteelLeaf(small: String(localized: "Tes muscles"), width: .wide, sky: .flame) {
                SteelSides(lift: SharpitSpacing.xl) {
                    SteelHuman(muscles: muscles, shape: SteelHumanShape(store.sex, chosen: shape), turntable: turntable, chosen: chosen, canZoom: true) { muscle in
                        withAnimation(.snappy) { chosen = muscle == chosen ? nil : muscle }
                    }
                    .frame(height: 430)
                    .background(alignment: .bottom) { SteelFloor() }
                    .padding(.horizontal, -24)
                    .id(Self.top)
                    sentence(muscles, course, at)
                    if let course, let muscle = chosen.flatMap({ course.freshness[$0] == nil ? nil : $0 }) ?? course.lead {
                        SteelMuscleRail(course: course, muscle: muscle, moment: Binding(get: { moment ?? openOn(course) }, set: { moment = $0 })).padding(.top, SharpitSpacing.md)
                    }
                } trailing: {
                    if let entry = muscles.first(where: { $0.muscle == chosen }) { about(entry, course, at) }
                    groups(muscles, course, at) { muscle in
                        withAnimation(.snappy) {
                            chosen = muscle == chosen ? nil : muscle
                            page.scrollTo(Self.top, anchor: .top)
                        }
                        if let chosen { show(chosen) }
                    }
                    BodyCredit().padding(.top, SharpitSpacing.xl)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                SteelDayTitle(day: store.muscles.trainingDayId, name: { $0 == TrainingDayId.today() ? String(localized: "Tes muscles") : TrainingDayId.displayName($0) }) { day in
                    moment = nil
                    Task { await store.muscles.show(day: day) }
                }
            }
        }
        .task { await store.muscles.load() }
        // Santé and the coach speak of the muscles as they are now.
        .onDisappear { Task { await store.muscles.show(day: TrainingDayId.today()) } }
    }

    /// A day gone by opens on its evening, today on now.
    private func openOn(_ course: SteelMuscleCourse?) -> Date? {
        guard !store.muscles.isToday, let course, let day = store.muscles.reading.flatMap({ try? Date("\($0.trainingDayId)T23:59:59Z", strategy: .iso8601) }) else { return nil }
        return min(day, course.span.upperBound)
    }

    private func isNow(_ course: SteelMuscleCourse?, _ at: Date?) -> Bool { store.muscles.isToday && (at == nil || at == course?.now) }

    /// Turns the body round when the muscle chosen is on its other side.
    private func show(_ name: String) {
        guard let muscle = Muscle(rawValue: name) else { return }
        let isBehind = cos(turntable.angle) < 0, sides = [true, false].filter { front in MuscleOutlines.muscles(front: front).contains { $0.0 == muscle } }
        if !sides.contains(!isBehind) { turntable.face(isBehind ? 0.35 : .pi + 0.35) }
    }

    // MARK: - What it says

    private func sentence(_ muscles: [V1MuscleFreshnessEntry], _ course: SteelMuscleCourse?, _ at: Date?) -> some View {
        let said = said(muscles, course, at)
        return VStack(spacing: SharpitSpacing.xxs) {
            Text(said.title).font(SteelType.font(26, weight: .semibold, relativeTo: .title)).tracking(-0.5)
            if let note = said.note { Text(note).font(SteelType.font(16)).foregroundStyle(SharpitColor.slate) }
            if case .failed = store.muscles.phase, !store.hasMuscles { GlassWord(String(localized: "réessayer ?"), size: 16) { Task { await store.muscles.load() } } }
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        // Two lines and two always have their room: the rail must not move under the finger.
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .top)
        .padding(.top, SharpitSpacing.xs)
        .accessibilityElement(children: .combine)
    }

    private func said(_ muscles: [V1MuscleFreshnessEntry], _ course: SteelMuscleCourse?, _ at: Date?) -> (title: String, note: String?) {
        if let entry = muscles.first(where: { $0.muscle == chosen }) {
            guard entry.state != .calibrating else { return (MuscleFreshnessReadout.name(entry), String(localized: "pas encore lu")) }
            return ("\(MuscleFreshnessReadout.name(entry)), \(entry.freshnessPct) %", course.map { SteelMuscleWords.ready([entry.muscle], in: $0, after: at ?? $0.now) })
        }
        let tired = MuscleFreshnessReadout.ranked(muscles).filter { $0.state == .fatigued || $0.state == .exhausted }.map(\.muscle)
        if store.hasMuscles, let course { return SteelMuscleWords.said(of: tired, in: course, at: at ?? course.now) }
        if store.hasMuscles { return (tired.isEmpty ? String(localized: "Tous tes muscles sont prêts.") : SteelMuscleWords.places(tired).map { String(localized: "Encore un peu pour \($0).") } ?? String(localized: "Plusieurs muscles récupèrent."), nil) }
        if case .failed(let message) = store.muscles.phase { return (String(localized: "Je n’arrive pas à les lire"), message) }
        return (String(localized: "Après ta prochaine séance, chaque muscle aura son état ici."), nil)
    }

    // MARK: - The one touched

    @ViewBuilder
    private func about(_ entry: V1MuscleFreshnessEntry, _ course: SteelMuscleCourse?, _ at: Date?) -> some View {
        if let course, entry.overriddenAt == nil, entry.freshnessPct < 97 {
            let sources = course.sources(of: entry.muscle, at: at ?? course.now)
            if !sources.isEmpty {
                SteelPart(title: String(localized: "D’où vient sa fatigue")) {
                    ForEach(sources) { source in
                        let ink = source.session?.type.steelInk ?? .slate
                        HStack(spacing: 14) {
                            Image(systemName: source.session?.type.steelSymbol ?? "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(ink.color).frame(width: 30)
                            VStack(spacing: 6) {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(source.session?.type.label ?? String(localized: "Les jours d’avant")).font(SteelType.font(16, weight: .medium))
                                    if let session = source.session { Text(SteelMuscleWords.day(session.at, from: course.now)).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                                    Spacer(minLength: 0)
                                    Text("\(Int((source.share * 100).rounded())) %").font(SteelType.font(16, weight: .semibold)).monospacedDigit().contentTransition(.numericText())
                                }
                                GeometryReader { proxy in
                                    Capsule().fill(SharpitColor.slate.opacity(0.18))
                                    Capsule().fill(ink.color).frame(width: max(7, proxy.size.width * source.share))
                                }
                                .frame(height: 7)
                            }
                        }
                        .padding(.top, SharpitSpacing.sm)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        // Said for now, and held two days: at another moment it would change today's.
        if isNow(course, at) {
            SteelPart(title: String(localized: "Comment tu le sens ?")) {
                SteelWordFlow(gap: 8) {
                    ForEach(MuscleFreshnessReadout.feelings, id: \.freshnessPct) { feeling in
                        let isSaid = entry.overriddenAt != nil && entry.freshnessPct == feeling.freshnessPct
                        Button { say(entry, feeling.freshnessPct) } label: {
                            HStack(spacing: 7) {
                                Circle().fill(SteelColor.heat(SteelFreshness.heat(feeling.freshnessPct))).frame(width: 10, height: 10)
                                Text(feeling.label).fontWeight(isSaid ? .semibold : .medium)
                                if isSaid { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)) }
                            }
                            .font(SteelType.font(16)).padding(.horizontal, 15).frame(minHeight: 44).contentShape(.capsule)
                        }
                        .buttonStyle(.plain).steelGlass().accessibilityAddTraits(isSaid ? .isSelected : [])
                    }
                    if entry.overriddenAt != nil { SteelSoftButton(String(localized: "Revenir au calcul"), symbol: "arrow.counterclockwise") { say(entry, nil) } }
                }
                .padding(.top, SharpitSpacing.sm)
            }
        }
    }

    // MARK: - All of them

    @ViewBuilder
    private func groups(_ muscles: [V1MuscleFreshnessEntry], _ course: SteelMuscleCourse?, _ at: Date?, choose: @escaping (String) -> Void) -> some View {
        // In the order of now: while time slides, a muscle only changes group.
        let order = MuscleFreshnessReadout.ranked(read).map(\.muscle)
        let known = order.compactMap { name in muscles.first { $0.muscle == name && $0.state != .calibrating } }
        let tired = known.filter { $0.freshnessPct < SteelMuscleCourse.ready }, ready = known.filter { $0.freshnessPct >= SteelMuscleCourse.ready }
        if !tired.isEmpty { group(String(localized: "Encore fatigués"), tired, choose) }
        if !ready.isEmpty { group(String(localized: "Prêts"), ready, choose) }
    }

    private func group(_ title: String, _ entries: [V1MuscleFreshnessEntry], _ choose: @escaping (String) -> Void) -> some View {
        SteelPart(title: title) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: SharpitSpacing.xs, alignment: .top)], spacing: SharpitSpacing.md) {
                ForEach(entries) { entry in
                    Button { choose(entry.muscle) } label: { round(entry) }
                        .buttonStyle(.sharpitPressable)
                        .contextMenu { if store.muscles.isToday { SteelHeldChoices(choices: feelings(entry)) } }
                }
            }
            .padding(.top, SharpitSpacing.sm)
        }
    }

    private func round(_ entry: V1MuscleFreshnessEntry) -> some View {
        let color = SteelColor.heat(SteelFreshness.heat(entry.freshnessPct))
        return VStack(spacing: 9) {
            ZStack {
                if let muscle = Muscle(rawValue: entry.muscle) { SteelMuscleSign(muscle: muscle, percent: entry.freshnessPct, side: 52) }
                Circle().stroke(SharpitColor.slate.opacity(0.2), lineWidth: 4)
                Circle().trim(from: 0, to: Double(entry.freshnessPct) / 100).stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            .frame(width: 64, height: 64)
            .overlay { if entry.muscle == chosen { Circle().strokeBorder(Color.primary, lineWidth: 2).padding(-6) } }
            VStack(spacing: 0) {
                Text("\(entry.freshnessPct) %").font(SteelType.font(14, weight: .semibold)).monospacedDigit()
                Text(MuscleFreshnessReadout.name(entry)).font(SteelType.caption).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if entry.overriddenAt != nil { Text("selon toi").font(SteelType.caption).foregroundStyle(SharpitColor.slate) }
            }
        }
        .frame(maxWidth: .infinity).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func feelings(_ entry: V1MuscleFreshnessEntry) -> [SteelChoice] {
        MuscleFreshnessReadout.feelings.map { feeling in
            SteelChoice(title: feeling.label, symbol: "circle.fill", isChosen: entry.overriddenAt != nil && entry.freshnessPct == feeling.freshnessPct) { say(entry, feeling.freshnessPct) }
        } + (entry.overriddenAt == nil ? [] : [SteelChoice(title: String(localized: "Revenir au calcul"), symbol: "arrow.counterclockwise") { say(entry, nil) }])
    }

    private func say(_ entry: V1MuscleFreshnessEntry, _ percent: Int?) {
        Task { await store.muscles.adjust(muscle: entry.muscle, to: percent) }
    }
}

/// The muscle on its face of the body, framed close in a round tile, on the colour of its freshness: the
/// shipped page's own sign.
struct SteelMuscleSign: View {
    let muscle: Muscle
    let percent: Int
    var side: CGFloat = 44

    var body: some View {
        let front = MuscleFreshnessReadout.showsFront(muscle), frame = MuscleFreshnessReadout.frame(of: muscle, front: front)
        let scale = side / (max(frame.width, frame.height) * 1.6)
        MuscleFigure(front: front) { drawn, _ in drawn == muscle ? SteelColor.heat(SteelFreshness.heat(percent)) : nil }
            .frame(width: 100 * scale, height: 200 * scale)
            .offset(x: side / 2 - frame.midX * scale, y: side / 2 - frame.midY * scale)
            .frame(width: side, height: side, alignment: .topLeading)
            .background(SharpitColor.tile.opacity(0.5))
            .clipShape(.circle)
            .overlay { Circle().strokeBorder(SharpitColor.divider, lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

/// A muscle's freshness as a length, on its colour.
struct SteelFreshBar: View {
    let percent: Int

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(SharpitColor.divider)
            Capsule().fill(SteelColor.heat(SteelFreshness.heat(percent))).frame(width: max(6, proxy.size.width * Double(percent) / 100))
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// The shadow the body stands on.
struct SteelFloor: View {
    var body: some View {
        Ellipse().fill(.black.opacity(0.16)).frame(width: 130, height: 14).blur(radius: 8).accessibilityHidden(true)
    }
}
