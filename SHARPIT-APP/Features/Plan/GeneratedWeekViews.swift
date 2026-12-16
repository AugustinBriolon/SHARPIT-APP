import SwiftUI

/// The week the coach writes, on the same rail as Plan's: a day a line, its sport's tile once a
/// session lands on it. One view from the first second to « Ajouter »: while it is written the days
/// fill where they will stay, so the finished week is the wait completed, not another screen.
struct GeneratedWeekTimeline: View {
    /// Every day asked for, the free ones included.
    let days: [String]
    let sessions: [V1GeneratedSession]
    /// Still being written: the days after the last session are not known to be free yet.
    var isWriting = false
    /// Indices kept for the plan.
    var selection: Set<Int> = []
    /// The server's safety verdict per index, when it has one.
    var verdicts: [Int: V1GateVerdict] = [:]
    var onToggle: (Int) -> Void = { _ in }

    @State private var opened: V1GeneratedSession?

    var body: some View {
        let rows = GeneratedWeekReadout.rows(days: days, sessions: sessions, isWriting: isWriting)
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                HStack(alignment: .top, spacing: SharpitSpacing.sm) {
                    PlanRailMark(
                        mark: mark(row),
                        above: index == 0 ? .none : .plain,
                        below: index == rows.count - 1 ? .none : .plain,
                        isFollowUp: row.rank > 0
                    )
                    VStack(spacing: 0) {
                        line(row)
                        if index < rows.count - 1 { CliniqueDivider() }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(SharpitMotion.arrival, value: sessions.count)
        .modifier(ProposedSessionPresenter(opened: $opened))
        .accessibilityElement(children: .contain)
    }

    private func mark(_ row: GeneratedWeekReadout.Row) -> PlanRailMark.Mark {
        guard let index = row.sessionIndex else { return .day(.rest) }
        return .session(sessions[index].type, isWriting || isKept(index) ? .ahead : .rest)
    }

    private func isKept(_ index: Int) -> Bool {
        selection.contains(index) && verdicts[index]?.isRejected != true
    }

    @ViewBuilder
    private func line(_ row: GeneratedWeekReadout.Row) -> some View {
        if let index = row.sessionIndex {
            let verdict = verdicts[index]
            GeneratedSessionRow(
                session: sessions[index],
                day: GeneratedWeekReadout.overline(sessions[index], rank: row.rank),
                isKept: isWriting ? nil : isKept(index),
                note: verdict?.isRejected == true
                    ? verdict?.reason ?? String(localized: "Écartée par le contrôle de sécurité.")
                    : verdict?.reason,
                canToggle: verdict?.isRejected != true,
                onOpen: isWriting ? nil : { opened = sessions[index] },
                onToggle: { onToggle(index) }
            )
            .transition(.opacity)
        } else {
            HStack(spacing: SharpitSpacing.xs) {
                Text(row.isAwaited ? GeneratedWeekReadout.dayLabel(row.day) : String(localized: "\(GeneratedWeekReadout.dayLabel(row.day)) · Repos"))
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
                if row.isNext {
                    Capsule().fill(SharpitColor.tile)
                        .frame(width: 112, height: 12)
                        .sharpitPlaceholderPulse(index: 0)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 14)
            .accessibilityElement(children: .combine)
        }
    }
}

/// One proposed session on the rail: its day, its own name, its length and load. The line opens the
/// session; the check at its end, a button of its own, says whether it goes into the plan.
struct GeneratedSessionRow: View {
    let session: V1GeneratedSession
    let day: String
    /// Nil while the week is being written: nothing to choose yet.
    var isKept: Bool?
    /// A caution from the safety check, or why it set the session aside.
    var note: String?
    var canToggle = true
    var onOpen: (() -> Void)?
    var onToggle: () -> Void = {}

    var body: some View {
        HStack(alignment: .center, spacing: SharpitSpacing.xs) {
            if let onOpen {
                Button(action: onOpen) { words }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityHint("Ouvre le détail de la séance")
            } else {
                words
            }
            if let isKept, canToggle {
                Button(action: onToggle) {
                    Image(systemName: isKept ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24, weight: .regular))
                        .foregroundStyle(isKept ? SharpitColor.foreground : SharpitColor.outline)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel(session.title)
                .accessibilityValue(isKept ? Text("Gardée") : Text("Écartée"))
                .accessibilityAddTraits(isKept ? .isSelected : [])
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(day)
                .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                .foregroundStyle(SharpitColor.slate)
            HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.xs) {
                Text(PlanTimelineReadout.name(session.title, sport: session.type))
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                if session.isKey { CliniqueStatusPill(String(localized: "Clé"), status: .pro) }
            }
            Text(GeneratedWeekReadout.detail(session))
                .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote, digits: true))
                .foregroundStyle(SharpitColor.slate)
            if let note {
                Text(note)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
                    .foregroundStyle(canToggle ? SharpitColor.slate : SharpitColor.statusAlertMark)
                    .lineLimit(3)
            }
        }
        .opacity(isKept == false ? 0.55 : 1)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The wait while the coach writes: where the server really is, what it read of the athlete, and
/// the week filling day by day. Nothing here runs on a timer, and the model's raw reasoning is
/// never shown.
struct GeneratingWeekView: View {
    let days: [String]
    let drafts: [V1GeneratedSession]
    let stage: V1PlanStage
    var facts: [V1PlanFact] = []
    /// The app cannot reach the server: the week goes on being written there.
    var isCutOff = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                Text(GeneratedWeekReadout.stageTitle(stage, written: drafts.count))
                    .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title, digits: true))
                    .tracking(-0.4)
                    .foregroundStyle(SharpitColor.foreground)
                    .contentTransition(.numericText())
                    .accessibilityAddTraits([.isHeader, .updatesFrequently])
                StageBar(stage: stage)
                Text(isCutOff
                    ? "Tu es hors ligne. Ta semaine continue de s'écrire, tu la retrouveras ici."
                    : "Moins d'une minute. Tu peux fermer : une notification te dira quand c'est prêt.")
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !facts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SharpitFieldLabel(String(localized: "Ce que le coach a lu"))
                    ForEach(facts.prefix(5), id: \.self) { fact in
                        Label {
                            Text(GeneratedWeekReadout.fact(fact))
                                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
                                .foregroundStyle(SharpitColor.foreground)
                                .lineLimit(1)
                        } icon: {
                            Image(systemName: fact.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(SharpitColor.slate)
                                .frame(width: 22)
                        }
                    }
                }
                .transition(.opacity)
            }
            GeneratedWeekTimeline(days: days, sessions: drafts, isWriting: true)
        }
        .animation(SharpitMotion.fade, value: stage)
        .animation(SharpitMotion.fade, value: facts)
    }
}

/// The four steps of a generation; the one under way breathes.
private struct StageBar: View {
    let stage: V1PlanStage

    var body: some View {
        HStack(spacing: 4) {
            ForEach(V1PlanStage.allCases, id: \.self) { step in
                if step == stage {
                    Capsule().fill(SharpitColor.foreground).sharpitPlaceholderPulse(index: 0)
                } else {
                    Capsule().fill(step.rawValue < stage.rawValue ? SharpitColor.foreground : SharpitColor.tile)
                }
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

/// The finished week before it goes into the plan: its shape, its figures, then its days. Shape and
/// figures count the sessions kept, and move as the athlete sets one aside.
struct ProposedWeekView: View {
    let days: [String]
    let plan: V1GeneratedPlan
    let selected: Set<Int>
    /// The load the plan asked of this week, when there is one to hold it against.
    var targetLoad: Double?
    let onToggle: (Int) -> Void

    private var kept: [V1GeneratedSession] {
        plan.sessions.indices.filter(selected.contains).map { plan.sessions[$0] }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                CliniqueStatusPill(String(localized: "Ta semaine est prête"), status: .good)
                Text(GeneratedWeekReadout.title(plan.sessions) ?? String(localized: "Ta semaine"))
                    .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title, digits: true))
                    .tracking(-0.4)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                if !plan.summary.isEmpty {
                    Text(plan.summary)
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                WeekShape(days: days, sessions: plan.sessions, selected: selected)
                HStack(alignment: .top, spacing: SharpitSpacing.md) {
                    figure("\(kept.count)", String(localized: "Séances"))
                    figure(GeneratedWeekReadout.duration(kept.reduce(0) { $0 + $1.durationMin }), String(localized: "Volume"))
                    figure(
                        "\(Int(kept.reduce(0) { $0 + $1.load }.rounded()))",
                        targetLoad.map { String(localized: "Charge, visée \(Int($0.rounded()))") } ?? String(localized: "Charge")
                    )
                }
            }
            GeneratedWeekTimeline(
                days: days,
                sessions: plan.sessions,
                selection: selected,
                verdicts: Dictionary(uniqueKeysWithValues: plan.sessions.indices.compactMap { index in
                    plan.verdict(at: index).map { (index, $0) }
                }),
                onToggle: onToggle
            )
        }
        .animation(SharpitMotion.fade, value: selected)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(SharpitTypography.system(size: 22, weight: .semibold, relativeTo: .title2, digits: true))
                .foregroundStyle(SharpitColor.foreground)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                .foregroundStyle(SharpitColor.slate)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The week at a glance: a bar a day, as tall as its load, in its sport's hue — where the hard days
/// are and where the rest falls, before a line is read.
private struct WeekShape: View {
    let days: [String]
    let sessions: [V1GeneratedSession]
    let selected: Set<Int>
    private static let height: CGFloat = 64

    var body: some View {
        let peak = max(days.map { day in weights(on: day).reduce(0) { $0 + $1.weight } }.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: days.count > 7 ? 4 : 8) {
            ForEach(days, id: \.self) { day in
                VStack(spacing: 6) {
                    VStack(spacing: 2) {
                        Spacer(minLength: 0)
                        let weights = weights(on: day)
                        if weights.isEmpty {
                            Capsule().fill(SharpitColor.tile).frame(height: 4)
                        }
                        ForEach(weights, id: \.index) { item in
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(selected.contains(item.index)
                                    ? SharpitSportTone.hue(for: sessions[item.index].type)
                                    : SharpitColor.tile)
                                .frame(height: max(6, Self.height * item.weight / peak))
                        }
                    }
                    .frame(height: Self.height)
                    Text(GeneratedWeekReadout.initial(day))
                        .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption2))
                        .foregroundStyle(SharpitColor.slate)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    /// A session without a load (strength) still weighs its time, at an easy hour's rate.
    private func weights(on day: String) -> [(index: Int, weight: Double)] {
        sessions.indices.filter { sessions[$0].date == day }.map { index in
            let session = sessions[index]
            return (index, session.load > 0 ? session.load : session.durationMin * 0.6)
        }
    }
}

/// Opens the session read in full, pushed inside the generator's sheet (HIG: one sheet at a time).
/// A zoom from the row was tried and read as the whole sheet vanishing and another appearing.
private struct ProposedSessionPresenter: ViewModifier {
    @Binding var opened: V1GeneratedSession?

    func body(content: Content) -> some View {
        content.navigationDestination(item: $opened) { session in
            ProposedSessionPage(session: session)
        }
    }
}

/// How a generated week words its lines and its total.
nonisolated enum GeneratedWeekReadout {
    /// « 55 min · charge 68 »; the length alone without a load.
    static func detail(_ session: V1GeneratedSession) -> String {
        [session.durationMin > 0 ? duration(session.durationMin) : nil,
         session.load > 0 ? String(localized: "charge \(Int(session.load.rounded()))") : nil]
            .compactMap(\.self).joined(separator: " · ")
    }

    /// A line of the week: a session, or a day without one.
    struct Row: Identifiable, Equatable {
        let day: String
        var sessionIndex: Int?
        /// 0 for the day's first session.
        var rank = 0
        /// Not written yet: neither a session nor a rest day.
        var isAwaited = false
        /// The one the coach is on.
        var isNext = false

        var id: String { sessionIndex.map { "\(day)-\($0)" } ?? day }
    }

    /// The coach writes in the order of the days: while it does, a day before its last session is
    /// free, a day after it is still to come.
    static func rows(days: [String], sessions: [V1GeneratedSession], isWriting: Bool) -> [Row] {
        let lastWritten = sessions.map(\.date).max() ?? ""
        let next = isWriting ? days.first { $0 > lastWritten } : nil
        return days.flatMap { day -> [Row] in
            let onDay = sessions.indices.filter { sessions[$0].date == day }
            guard onDay.isEmpty else {
                return onDay.enumerated().map { Row(day: day, sessionIndex: $1, rank: $0) }
            }
            return [Row(day: day, isAwaited: isWriting && day > lastWritten, isNext: day == next)]
        }
    }

    /// The days asked for, from the first; a session outside them still gets its line.
    static func days(from start: Date, count: Int, sessions: [V1GeneratedSession] = [], calendar: Calendar = .current) -> [String] {
        let asked = (0..<max(count, 1)).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: start).map { TrainingDayId.today(now: $0) }
        }
        return Set(asked + sessions.map(\.date)).sorted()
    }

    /// « Mar. 22 · 18:30 », « 2ᵉ séance » for another on the same day.
    @MainActor static func overline(_ session: V1GeneratedSession, rank: Int) -> String {
        [rank == 0 ? dayLabel(session.date) : String(localized: "\(rank + 1)ᵉ séance"), session.startTime]
            .compactMap(\.self).joined(separator: " · ")
    }

    @MainActor static func dayLabel(_ day: String) -> String {
        TrainingDayId.date(day).map { PlanTimelineReadout.dayLabel($0) } ?? day
    }

    @MainActor static func initial(_ day: String) -> String {
        TrainingDayId.date(day)?.sharpitFormatted(.dateTime.weekday(.narrow)).uppercased() ?? ""
    }

    static func stageTitle(_ stage: V1PlanStage, written: Int) -> String {
        switch stage {
        case .reading: String(localized: "Le coach lit tes données")
        case .thinking: String(localized: "Le coach construit ta semaine")
        case .writing: written < 2 ? String(localized: "Première séance écrite") : String(localized: "\(written) séances écrites")
        case .checking: String(localized: "Dernier contrôle de sécurité")
        }
    }

    static func fact(_ fact: V1PlanFact) -> String {
        let value = Int((fact.value ?? 0).rounded())
        let label = fact.label ?? ""
        return switch fact.kind {
        case .load: String(localized: "Charge des 7 derniers jours : \(value)")
        case .recovery: String(localized: "Récupération du jour : \(value)")
        case .busyDays: value == 1
            ? String(localized: "1 jour avec des rendez-vous")
            : String(localized: "\(value) jours avec des rendez-vous")
        case .zone: String(localized: "À ménager : \(label)")
        case .travel: String(localized: "Déplacement : \(label)")
        case .goal: fact.value.map { _ in String(localized: "\(label), dans \(value) jours") } ?? label
        case .targetLoad: String(localized: "Charge visée : \(value)")
        }
    }

    /// « Ajouter à mon plan », or how many when some were set aside.
    static func add(_ count: Int) -> String {
        count == 1 ? String(localized: "Ajouter 1 séance") : String(localized: "Ajouter \(count) séances")
    }

    /// « 45 min », « 1 h 30 », « 2 h ».
    static func duration(_ minutes: Double) -> String {
        SharpitFigureFormat.duration(minutes: minutes)
    }

    /// « Semaine du 17 novembre », from the first session's day; nil when it cannot be read.
    @MainActor static func title(_ sessions: [V1GeneratedSession], locale: Locale = SharpitLocale.current) -> String? {
        guard let first = sessions.compactMap({ TrainingDayId.date($0.date) }).min() else { return nil }
        return String(localized: "Semaine du \(first.formatted(.dateTime.day().month(.wide).locale(locale)))")
    }
}
