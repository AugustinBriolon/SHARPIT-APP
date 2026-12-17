import Charts
import SwiftUI

/// The night behind the day's sleep score: the score, time in bed and asleep, the sleep
/// coach and tonight's bedtime, the structure of the night, the sleep bank, then the
/// last fourteen nights.
struct SleepView: View {
    @State private var store: DayResourceStore<V1SleepResponse>
    @State private var showsTargets = false
    /// The night's course from Apple Health, with the day it belongs to: a night is never
    /// drawn with another one's course.
    @State private var course: (dayId: String, segments: [HealthSleepSample]) = ("", [])
    /// The day whose course is being read from Apple Health: its place is held meanwhile.
    @State private var readingCourseFor: String?
    private let day: Date
    private let tokenProvider: () async throws -> String
    private let profileClient: any AthleteProfileServing
    private let syncClient: any SyncServing

    init(
        client: any SleepServing,
        tokenProvider: @escaping () async throws -> String,
        day: Date = .now,
        dataDaysClient: any DataDaysServing = SharpitClient(),
        syncClient: any SyncServing = SharpitClient(),
        profileClient: any AthleteProfileServing = AthleteProfileClient()
    ) {
        self.day = day
        self.syncClient = syncClient
        self.tokenProvider = tokenProvider
        self.profileClient = profileClient
        _store = State(initialValue: DayResourceStore(
            failureMessage: String(localized: "Ton sommeil n'a pas pu être chargé."),
            tokenProvider: tokenProvider,
            day: day,
            dataDays: { try await dataDaysClient.dataDays(domain: .sleep, from: $0, to: $1, token: $2) },
            fetch: { try await client.sleep(trainingDayId: $0, token: $1) }
        ))
    }

    /// Pulls the providers — the night may simply not have arrived yet — then reads every day again.
    private func syncAndReload() async {
        if let token = try? await tokenProvider() {
            _ = try? await syncClient.sync(token: token)
        }
        await store.reloadAll()
    }

    var body: some View {
        DayDetailScaffold(
            title: String(localized: "Sommeil"),
            emptySymbol: "moon.zzz",
            unavailableTitle: String(localized: "Sommeil indisponible"),
            store: store,
            content: { sleep in
                SleepSections(
                    sleep: sleep,
                    segments: sleep.trainingDayId == course.dayId ? course.segments : [],
                    isReadingCourse: readingCourseFor == sleep.trainingDayId
                )
            },
            emptyAction: (title: String(localized: "Synchroniser maintenant"), run: syncAndReload),
            wash: .sleep,
            dayLabel: SleepSheetReadout.nightLabel
        )
        // The sleep targets, set where they are read — right of the title, beside « Aujourd'hui ».
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // One action: the button itself, not a menu holding it.
                Button { showsTargets = true } label: {
                    Label("Objectifs de sommeil", systemImage: "target")
                }
            }
        }
        // Read for the day on screen, not only the one the page opened on.
        .task(id: store.selectedDay) {
            let selected = store.selectedDay
            let reader = HealthKitReader()
            guard reader.isAvailable else { return }
            let dayId = TrainingDayId.today(now: selected)
            readingCourseFor = dayId
            let segments = await reader.sleepSegments(nightEndingOn: selected)
            course = (dayId, segments)
            if readingCourseFor == dayId { readingCourseFor = nil }
        }
        .sheet(isPresented: $showsTargets, onDismiss: { Task { await store.load() } }) {
            SleepTargetsSheet(profileClient: profileClient, tokenProvider: tokenProvider)
        }
    }
}

/// The column itself, apart from its scroll view so it can be rendered on its own.
struct SleepSections: View {
    let sleep: V1SleepResponse
    var segments: [HealthSleepSample] = []
    var isReadingCourse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SleepHero(sleep: sleep, segments: segments, isReadingCourse: isReadingCourse)
            if sleep.history.contains(where: { $0.minutes != nil }) {
                SleepHistorySection(history: sleep.history, targetMin: sleep.targetMin, selected: sleep.trainingDayId)
                    .padding(.top, 18)
            }
            VStack(alignment: .leading, spacing: SharpitSpacing.section) {
                SleepShapeSection(sleep: sleep)
                SleepCoachCard(sleep: sleep)
                SleepBankSection(sleep: sleep)
            }
            .padding(.top, SharpitSpacing.section)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, SharpitSpacing.xl)
    }
}

// MARK: - The night

/// The night as its mock-up reads it: a status pill, the time asleep, the score against the
/// need, the night's course by stage, then each stage on a line.
private struct SleepHero: View {
    let sleep: V1SleepResponse
    var segments: [HealthSleepSample] = []
    var isReadingCourse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 8) {
                CliniqueStatusPill(sleep.adequacy.label, status: SleepSheetReadout.status(sleep.adequacy.key))
                Text(SleepReadout.duration(sleep.durationMin))
                    .font(SharpitTypography.system(size: 44, weight: .semibold, relativeTo: .largeTitle, digits: true))
                    .tracking(-1.5)
                    .foregroundStyle(sleep.durationMin == nil ? SharpitColor.slate : SharpitColor.foreground)
                Text(SleepSheetReadout.scoreLine(sleep))
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 18)
            .accessibilityElement(children: .combine)

            if sleep.nightStatus == .present {
                night
                stages.padding(.top, 14)
            } else {
                Text(sleep.nightStatus == .pending
                     ? String(localized: "La nuit n'est pas encore synchronisée.")
                     : String(localized: "Aucune nuit enregistrée pour ce jour."))
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.slate)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// The night's two ends and the time in bed, always (the athlete's call, 2026-12-17: they went
    /// missing once the course was drawn), then its course: Apple Health's when it holds it, else one
    /// estimated from the night's totals, said as such, with where the real one comes from.
    @ViewBuilder
    private var night: some View {
        VStack(alignment: .leading, spacing: 14) {
            SleepFigures(figures: [
                (String(localized: "Couché"), SleepReadout.clock(sleep.bedtimeMin)),
                (String(localized: "Levé"), SleepReadout.clock(sleep.wakeMin)),
                (String(localized: "Au lit"), SleepReadout.duration(SleepReadout.timeInBed(bedtime: sleep.bedtimeMin, wake: sleep.wakeMin))),
            ])
            // One slot of one height whatever the course's state — recorded, being read, estimated or
            // none — so a day turned or a read answered never moves the page (the athlete's remark,
            // 2026-12-17). Its caption says which it is, on one line.
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .top) {
                    if !segments.isEmpty {
                        SleepTimeline(segments: segments)
                            .transition(.opacity)
                    } else if let estimate = SleepCourseEstimate.segments(sleep) {
                        SleepTimeline(segments: estimate, isEstimate: true)
                            .transition(.opacity)
                    } else {
                        SleepTimeline.placeholder
                    }
                }
                .frame(height: SleepTimeline.height, alignment: .top)
                .animation(SharpitMotion.fade, value: segments.isEmpty)
                Label {
                    Text(SleepSheetReadout.courseCaption(segments: segments, isReading: isReadingCourse, canEstimate: SleepCourseEstimate.segments(sleep) != nil))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } icon: {
                    Image(systemName: segments.isEmpty ? "info.circle" : "applewatch")
                }
                .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption))
                .foregroundStyle(SharpitColor.slate)
            }
        }
    }

    /// Each stage on a line — its mark, its name beside its share of the sleep, its length —
    /// then the time awake.
    private var stages: some View {
        VStack(spacing: 0) {
            CliniqueDivider()
            ForEach([SleepReadout.Stage.deep, .light, .rem]) { stage in
                stageRow(
                    tone: stage.tone, label: stage.label,
                    detail: SleepSheetReadout.share(stage.minutes(in: sleep.stages), of: sleep.stages),
                    value: SleepReadout.duration(stage.minutes(in: sleep.stages))
                )
                CliniqueDivider()
            }
            stageRow(
                tone: SleepReadout.TimelineLevel.awake.tone, label: String(localized: "Éveils"),
                detail: SleepSheetReadout.awakenings(segments), value: SleepReadout.duration(sleep.stages.awakeMin)
            )
            CliniqueDivider()
        }
    }

    private func stageRow(tone: Color, label: String, detail: String?, value: String) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(tone)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            (Text(label).foregroundStyle(SharpitColor.foreground)
                + Text(detail.map { " \($0)" } ?? "").foregroundStyle(SharpitColor.slate))
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .body, digits: true))
            Spacer(minLength: SharpitSpacing.xs)
            Text(value)
                .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .body, digits: true))
                .foregroundStyle(SharpitColor.foreground)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}

/// What shaped the score, as thin bars in the sleep hue, the night's efficiency last.
private struct SleepShapeSection: View {
    let sleep: V1SleepResponse

    var body: some View {
        let parts = SleepReadout.components(sleep.breakdown)
        let inBed = SleepReadout.timeInBed(bedtime: sleep.bedtimeMin, wake: sleep.wakeMin)
        if sleep.nightStatus == .present, !parts.isEmpty {
            VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                SleepSectionTitle(String(localized: "Ce qui l'a façonné"))
                ForEach(parts, id: \.label) { part in
                    row(part.label, "\(Int(part.value.rounded()))", fraction: part.value / 100)
                }
                if let asleep = sleep.durationMin, let inBed, inBed > 0 {
                    row(String(localized: "Efficacité"), SleepReadout.efficiency(asleep: asleep, inBed: inBed), fraction: asleep / inBed)
                }
            }
        }
    }

    private func row(_ label: String, _ value: String, fraction: Double) -> some View {
        HStack(spacing: SharpitSpacing.md) {
            Text(label)
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .body))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 120, alignment: .leading)
            SharpitBarTrack(fraction: fraction, tone: SharpitColor.pillarSleep)
                .frame(height: 4)
            Text(value)
                .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .body, digits: true))
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize()
                .frame(minWidth: 44, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A section's name on the sheet.
private struct SleepSectionTitle: View {
    let title: String
    var trailing: String? = nil
    var pill: (label: String, status: CliniqueStatus)? = nil

    init(_ title: String, trailing: String? = nil, pill: (String, CliniqueStatus)? = nil) {
        self.title = title
        self.trailing = trailing
        self.pill = pill.map { (label: $0.0, status: $0.1) }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: SharpitSpacing.xs)
            if let trailing {
                Text(trailing)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                    .foregroundStyle(SharpitColor.slate)
            }
            if let pill {
                CliniqueStatusPill(pill.label, status: pill.status)
            }
        }
    }
}

/// How the night reads at the head of its sheet.
enum SleepSheetReadout {
    /// Where a stage's lane sits, awake on top and deep sleep at the foot.
    static func laneOffset(_ level: SleepReadout.TimelineLevel) -> CGFloat {
        switch level {
        case .awake: 0
        case .rem: 25
        case .light: 50
        case .deep: 76
        }
    }

    /// A share of tonight's need: the usual need or what one cause adds to it.
    struct NeedPart: Identifiable, Equatable {
        let label: String
        let minutes: Double
        let opacity: Double
        var id: String { label }
    }

    /// Tonight's need cut by what makes it up; the usual need alone when nothing adds to it.
    static func needParts(need: Double, contributors: V1SleepNeededContributors?) -> [NeedPart] {
        let boosts: [(String, Double, Double)] = [
            (String(localized: "dette"), contributors?.debtBoostMin ?? 0, 0.6),
            (String(localized: "effort"), contributors?.strainBoostMin ?? 0, 0.4),
            (String(localized: "efficacité"), contributors?.efficiencyBoostMin ?? 0, 0.25),
        ].filter { $0.1 > 0 }
        let base = max(need - boosts.map(\.1).reduce(0, +), 0)
        return [NeedPart(label: String(localized: "habituel \(SleepReadout.duration(base))"), minutes: base, opacity: 1)]
            + boosts.map { NeedPart(label: "\($0.0) +\(Int($0.1.rounded())) min", minutes: $0.1, opacity: $0.2) }
    }

    /// A night against the need, in minutes, with its day's initial.
    struct Gap: Identifiable, Equatable {
        let id: String
        let day: String
        let minutes: Double
    }

    /// The last seven nights that were recorded, each against the need.
    static func gaps(_ history: [V1SleepNight], targetMin: Double) -> [Gap] {
        history.suffix(7).compactMap { night in
            guard let minutes = night.minutes else { return nil }
            return Gap(id: night.date, day: dayInitial(night.date), minutes: minutes - targetMin)
        }
    }

    /// « L », « M »… from a `yyyy-MM-dd` day; empty when it does not read as one.
    static func dayInitial(_ day: String) -> String {
        guard let date = TrainingDayId.date(day) else { return "" }
        return String(date.sharpitFormatted(.dateTime.weekday(.narrow)).prefix(1)).uppercased()
    }

    static func status(_ key: V1SleepAdequacy.Key) -> CliniqueStatus {
        switch key {
        case .excellent, .adequate: .good
        case .insufficient: .watch
        case .severelyInsufficient: .alert
        case .pending, .missing, .unknown: .unknown
        }
    }

    /// « Score 64 / 100 · 1 h 10 de moins que ton besoin »: the score, then the night against
    /// its target when they differ.
    static func scoreLine(_ sleep: V1SleepResponse) -> String {
        var parts: [String] = []
        if let score = sleep.score { parts.append(String(localized: "Score \(Int(score.rounded())) / 100")) }
        if let need = need(sleep.targetDeltaMin) { parts.append(need) }
        return parts.isEmpty ? String(localized: "Pas encore de score") : parts.joined(separator: " · ")
    }

    static func need(_ deltaMin: Double?) -> String? {
        guard let deltaMin, abs(deltaMin) >= 1 else { return nil }
        let length = SleepReadout.duration(abs(deltaMin))
        return deltaMin < 0
            ? String(localized: "\(length) de moins que ton besoin")
            : String(localized: "\(length) de plus que ton besoin")
    }

    /// A stage's share of the sleep, « 19 % »; nil when it was not recorded.
    static func share(_ minutes: Double?, of stages: V1SleepStages) -> String? {
        let total = [stages.deepMin, stages.remMin, stages.lightMin].compactMap { $0 }.reduce(0, +)
        guard let minutes, total > 0 else { return nil }
        return "\(Int((minutes / total * 100).rounded())) %"
    }

    /// « Nuit du 13 nov. »: a day's sleep is the night that ended on it.
    static func nightLabel(_ day: Date) -> String {
        let evening = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        return String(localized: "Nuit du \(evening.sharpitFormatted(.dateTime.day().month(.abbreviated)))")
    }

    /// « Écrans coupés à 21 h 40 · besoin 8 h 10 »; nil when neither is known.
    static func tonightLine(_ sleep: V1SleepResponse) -> String? {
        var parts: [String] = []
        if let windDown = sleep.windDownStartMin { parts.append(String(localized: "Écrans coupés à \(SleepReadout.clock(windDown))")) }
        if let need = sleep.sleepNeededMin ?? sleep.recommendedDurationMin { parts.append(String(localized: "besoin \(SleepReadout.duration(need))")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// What the course under it is, in one line: recorded and by what, read, estimated, or missing.
    static func courseCaption(segments: [HealthSleepSample], isReading: Bool, canEstimate: Bool) -> String {
        if let source = segments.first?.source, !source.isEmpty {
            return String(localized: "Enregistré par \(source)")
        }
        if !segments.isEmpty { return String(localized: "Enregistré dans Apple Santé") }
        if isReading { return String(localized: "Lecture d'Apple Santé…") }
        if canEstimate { return String(localized: "Estimé · ouvre Garmin Connect pour le déroulé réel") }
        return String(localized: "Pas de déroulé pour cette nuit")
    }

    /// « 7 h 08 », the mean of the nights read; nil without one.
    static func average(_ minutes: [Double]) -> String? {
        minutes.isEmpty ? nil : SleepReadout.duration(minutes.reduce(0, +) / Double(minutes.count))
    }

    /// « 3 fois »: the stretches awake the watch recorded; nil without the night's course.
    static func awakenings(_ segments: [HealthSleepSample]) -> String? {
        let count = segments.filter { $0.stage == .awake }.count
        guard count > 0 else { return nil }
        return String(localized: "\(count) fois")
    }

    /// The clocks over the night's course: its two ends, and the even hours far enough from
    /// both to be read. Each with its place along the night, 0 to 1.
    static func axis(start: Date, end: Date, calendar: Calendar = .current) -> [(label: String, at: Double)] {
        let span = end.timeIntervalSince(start)
        guard span > 0 else { return [] }
        func clock(_ date: Date) -> String {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return "\(parts.hour ?? 0) h \(String(format: "%02d", parts.minute ?? 0))"
        }
        var marks: [(label: String, at: Double)] = [(clock(start), 0)]
        var hour = calendar.nextDate(after: start, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? end
        while hour < end {
            let at = hour.timeIntervalSince(start) / span
            if calendar.component(.hour, from: hour) % 2 == 0, at > 0.18, at < 0.82 {
                marks.append(("\(calendar.component(.hour, from: hour)) h", at))
            }
            hour = hour.addingTimeInterval(3_600)
        }
        marks.append((clock(end), 1))
        return marks
    }
}

/// Tonight, read at a glance (the athlete's call, 2026-12-17: the section had grown sub-sections):
/// the bedtime big, the screens and the need on one line under it, the need drawn by what makes it
/// up; the coach's reading of the recent nights waits behind « Pourquoi ».
private struct SleepCoachCard: View {
    let sleep: V1SleepResponse
    @State private var showsWhy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SleepSectionTitle(String(localized: "Ce soir"))
                .padding(.bottom, 12)
            if let bedtime = sleep.recommendedBedtimeMin {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Au lit à \(SleepReadout.clock(bedtime))")
                        .font(SharpitTypography.system(size: 34, weight: .semibold, relativeTo: .largeTitle, digits: true))
                        .tracking(-1)
                        .foregroundStyle(SharpitColor.foreground)
                    if let line = SleepSheetReadout.tonightLine(sleep) {
                        Text(line)
                            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
                .accessibilityElement(children: .combine)
                // Drawn only when something adds to the usual need: one full bar says nothing.
                if let need = sleep.sleepNeededMin ?? sleep.recommendedDurationMin,
                   case let parts = SleepSheetReadout.needParts(need: need, contributors: sleep.sleepNeededContributors), parts.count > 1 {
                    SleepNeedBar(parts: parts)
                        .padding(.top, 14)
                }
            }
            if !sleep.insights.isEmpty || sleep.recoveryNote != nil {
                Button {
                    SharpitMotion.run(SharpitMotion.reveal) { showsWhy.toggle() }
                } label: {
                    HStack {
                        Text("Pourquoi")
                            .font(SharpitTypography.bodyEmphasis)
                            .foregroundStyle(SharpitColor.foreground)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SharpitColor.slate)
                            .rotationEffect(.degrees(showsWhy ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .padding(.top, SharpitSpacing.sm)
                .accessibilityValue(showsWhy ? Text("Ouvert") : Text("Fermé"))
                if showsWhy { why.transition(.opacity) }
            }
            CoachStarterList(
                questions: CoachStarters.sleep(
                    debt7Min: sleep.debt7Min, targetDeltaMin: sleep.targetDeltaMin, regularityMin: sleep.regularityMin
                ),
                context: CoachDiscuss.describe(.today)
            )
            .padding(.top, SharpitSpacing.section)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var why: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sleep.insights, id: \.self) { insight in
                CliniqueDivider()
                VStack(alignment: .leading, spacing: 3) {
                    Text(insight.title)
                        .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .body))
                        .foregroundStyle(SharpitColor.foreground)
                    Text(insight.detail)
                        .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                        .lineSpacing(2)
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 14)
                .accessibilityElement(children: .combine)
            }
            if let note = sleep.recoveryNote {
                CliniqueDivider()
                Text(note)
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                    .lineSpacing(2)
                    .foregroundStyle(SharpitColor.slate)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 14)
            }
        }
    }
}

/// Figures side by side between two hairlines, each under its name — the session sheet's row.
private struct SleepFigures: View {
    let figures: [(label: String, value: String)]

    var body: some View {
        VStack(spacing: 0) {
            CliniqueDivider()
            HStack(spacing: 0) {
                ForEach(Array(figures.enumerated()), id: \.offset) { index, figure in
                    if index > 0 {
                        Rectangle().fill(SharpitColor.divider).frame(width: 1, height: 34)
                    }
                    VStack(spacing: 4) {
                        Text(figure.label)
                            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
                            .foregroundStyle(SharpitColor.slate)
                            .lineLimit(1)
                        Text(figure.value)
                            .font(SharpitTypography.system(size: 19, weight: .semibold, relativeTo: .title3, digits: true))
                            .foregroundStyle(SharpitColor.foreground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 14)
            CliniqueDivider()
        }
    }
}

/// Tonight's need as one bar: the usual need, then what the debt, the day's effort and a poor
/// efficiency add to it, each named under with its minutes.
private struct SleepNeedBar: View {
    let parts: [SleepSheetReadout.NeedPart]

    var body: some View {
        let total = max(parts.map(\.minutes).reduce(0, +), 1)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(parts) { part in
                        Capsule()
                            .fill(SharpitColor.pillarSleep.opacity(part.opacity))
                            .frame(width: max((geo.size.width - CGFloat(parts.count - 1) * 2) * part.minutes / total, 4))
                    }
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
            HStack(spacing: 14) {
                ForEach(parts) { part in
                    HStack(spacing: 5) {
                        Circle().fill(SharpitColor.pillarSleep.opacity(part.opacity)).frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(part.label)
                            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                            .lineLimit(1)
                    }
                }
            }
            .minimumScaleFactor(0.8)
        }
    }
}

/// A name, what it rests on, its figure: one line of the sheet.
private struct SleepLine: View {
    let name: String
    var detail: String? = nil
    let value: String

    init(_ name: String, detail: String? = nil, value: String) {
        self.name = name
        self.detail = detail
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
                if let detail {
                    Text(detail)
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            Spacer(minLength: SharpitSpacing.sm)
            Text(value)
                .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .body, digits: true))
                .foregroundStyle(SharpitColor.foreground)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Last night

/// The night's course: one rounded block per stretch of a stage, awake on top and deep sleep at
/// the foot, under the clocks of the night.
private struct SleepTimeline: View {
    let segments: [HealthSleepSample]
    /// Drawn from the night's totals, not recorded: lighter, with a dashed edge.
    var isEstimate = false

    /// The chart's frame: clocks 16 + gap 8 + lanes 96.
    static let height: CGFloat = 120

    /// The chart's frame with quiet lanes in it.
    static var placeholder: some View {
        VStack(spacing: 8) {
            Color.clear.frame(height: 16)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<4, id: \.self) { _ in
                    Capsule().fill(SharpitColor.tile).frame(height: 20).padding(.vertical, 2.5)
                }
            }
            .frame(height: 96, alignment: .top)
        }
        .accessibilityHidden(true)
    }


    var body: some View {
        let blocks = segments.compactMap { segment in
            SleepReadout.TimelineLevel(segment.stage).map { (level: $0, start: segment.start, end: segment.end) }
        }
        if let start = blocks.map(\.start).min(), let end = blocks.map(\.end).max(), end > start {
            let span = end.timeIntervalSince(start)
            VStack(spacing: 8) {
                GeometryReader { geo in
                    ForEach(Array(SleepSheetReadout.axis(start: start, end: end).enumerated()), id: \.offset) { _, mark in
                        Text(mark.label)
                            .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize()
                            .alignmentGuide(.leading) { $0.width * mark.at }
                            .offset(x: geo.size.width * mark.at)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(height: 16)
                GeometryReader { geo in
                    ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(block.level.tone.opacity(isEstimate ? 0.45 : 1))
                            .overlay {
                                if isEstimate {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(block.level.tone, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                                }
                            }
                            .frame(width: max(geo.size.width * block.end.timeIntervalSince(block.start) / span, 4), height: 20)
                            .offset(x: geo.size.width * block.start.timeIntervalSince(start) / span, y: SleepSheetReadout.laneOffset(block.level))
                    }
                }
                .frame(height: 96)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isEstimate ? Text("Déroulé de la nuit, estimé") : Text("Déroulé de la nuit par phase"))
        }
    }
}

// MARK: - Sleep bank

/// What the recent nights owe the athlete: each of the last seven against the need — over it
/// in the sleep hue, under it in the watch one — then the balances and how steady the nights were.
private struct SleepBankSection: View {
    let sleep: V1SleepResponse

    var body: some View {
        let gaps = SleepSheetReadout.gaps(sleep.history, targetMin: sleep.targetMin)
        VStack(alignment: .leading, spacing: 0) {
            SleepSectionTitle(
                String(localized: "Banque de sommeil"),
                pill: sleep.debt7Min.map { $0.rounded() <= 0
                    ? (String(localized: "À l'équilibre"), CliniqueStatus.good)
                    : (String(localized: "En dette"), CliniqueStatus.watch) }
            )
            .padding(.bottom, 14)
            // The week's balance read first and big, then the rest as lines (the athlete's call,
            // 2026-12-17: three cramped columns read as a table to decode).
            VStack(alignment: .leading, spacing: 2) {
                Text(SleepReadout.bankBalance(debtMin: sleep.debt7Min))
                    .font(SharpitTypography.system(size: 34, weight: .semibold, relativeTo: .largeTitle, digits: true))
                    .tracking(-1)
                    .foregroundStyle(SharpitColor.foreground)
                Text("Solde des 7 dernières nuits")
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
            }
            .accessibilityElement(children: .combine)
            .padding(.bottom, 14)
            if !gaps.isEmpty {
                SleepGapChart(gaps: gaps)
                    .padding(.bottom, 14)
            }
            CliniqueDivider()
            SleepLine(String(localized: "Solde 14 jours"), value: SleepReadout.bankBalance(debtMin: sleep.debt14Min))
            CliniqueDivider()
            SleepLine(String(localized: "Régularité du coucher"), value: sleep.regularityMin.map { String(localized: "± \(Int($0.rounded())) min") } ?? "—")
            CliniqueDivider()
            SleepLine(String(localized: "Moyenne 7 jours"), value: SleepReadout.duration(sleep.averages.durationMin))
            CliniqueDivider()
            SleepLine(String(localized: "Score moyen"), value: sleep.averages.score.map { "\(Int($0.rounded()))" } ?? "—")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The last nights around the need: a bar up for a night over it, down for one under it.
private struct SleepGapChart: View {
    let gaps: [SleepSheetReadout.Gap]

    var body: some View {
        let reach = max(gaps.map { abs($0.minutes) }.max() ?? 0, 30)
        VStack(spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                ForEach(gaps) { gap in
                    let height = max(34 * abs(gap.minutes) / reach, 3)
                    VStack(spacing: 0) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(SharpitColor.pillarSleep)
                            .frame(height: gap.minutes >= 0 ? height : 0)
                            .frame(height: 34, alignment: .bottom)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(SharpitColor.statusWatchMark)
                            .frame(height: gap.minutes < 0 ? height : 0)
                            .frame(height: 34, alignment: .top)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .background { Rectangle().fill(SharpitColor.outline).frame(height: 1) }
            HStack(spacing: 8) {
                ForEach(gaps) { gap in
                    Text(gap.day)
                        .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption2))
                        .foregroundStyle(SharpitColor.slate)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Écart au besoin sur les \(gaps.count) dernières nuits")
    }
}

// MARK: - Trends

/// The last nights as bars against the need: the night read is the one in full colour, orange
/// when it fell short.
private struct SleepHistorySection: View {
    let history: [V1SleepNight]
    let targetMin: Double
    var selected: String? = nil

    var body: some View {
        let nights = history.suffix(14)
        let lengths = nights.compactMap(\.minutes)
        let top = max(lengths.max() ?? 0, targetMin, 1) * 1.08
        VStack(alignment: .leading, spacing: 12) {
            SleepSectionTitle(
                nights.count == 1 ? String(localized: "Dernière nuit") : String(localized: "\(nights.count) dernières nuits"),
                trailing: SleepSheetReadout.average(lengths).map { String(localized: "moyenne \($0)") }
            )
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(nights) { night in
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(tone(night))
                        .frame(height: max(70 * (night.minutes ?? 0) / top, night.minutes == nil ? 0 : 4))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 70, alignment: .bottom)
            .background(alignment: .top) {
                Rectangle()
                    .stroke(SharpitColor.outline, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .frame(height: 1)
                    .clipped()
                    .offset(y: 70 * (1 - targetMin / top))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Durée de sommeil sur \(nights.count) nuits, besoin \(SleepReadout.duration(targetMin))")
        }
    }

    private func tone(_ night: V1SleepNight) -> Color {
        guard night.date == (selected ?? history.last?.date) else { return SharpitColor.pillarSleep.opacity(0.22) }
        return (night.minutes ?? 0) >= targetMin ? SharpitColor.pillarSleep : SharpitColor.statusWatchMark
    }
}
