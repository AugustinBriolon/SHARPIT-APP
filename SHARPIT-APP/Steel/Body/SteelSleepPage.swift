import SwiftUI

/// The night: its length and why, its course with the heart under it, tonight, then each measure against what is
/// usual, what weighs on sleep, and the time behind (mock-up chosen by the athlete, 2027-01-01).
struct SteelSleepPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// The night turned to; nil stays on Jour's day.
    @State var turned: String?
    @State private var isAiming = false
    @State private var isSettingBed = false
    @State private var bed = Date.now
    /// The hour set and not sent yet.
    @State private var unsent: Int?
    /// Whether an hour was already set as the panel opened: a button coming in meanwhile moved the wheels.
    @State private var hadBed = false
    /// Five minutes a mark.
    @State private var aim = 96

    /// How far back the graph looks, kept from a day to the next.
    @State private var reach = SteelSpan.month
    @State private var opened: Opened?
    /// As wide as the names of `SteelNightStair`, so that the hours stand under its drawing.
    @ScaledMetric(relativeTo: .callout) private var stageNames: CGFloat = 92
    private var shown: String { turned ?? store.day.today.dayId }

    var body: some View {
        SteelDayLeaf(
            day: shown, name: Self.name, marker: store.day.marker(.sleep), width: .wide,
            openCoach: { open(.discuss(CoachDiscussContext(target: .morningBrief(trainingDayId: shown), label: Self.name(shown), symbol: "moon.zzz"))) },
            refresh: { await store.day.read(shown) }, select: { turned = $0 }
        ) { page($0) }
        .steelPush(item: $opened) { opened in
            switch opened {
            case .measure(let measure, let day): SteelSleepMeasurePage(store: store, measure: measure, day: day)
            case .marker(let key): SteelMarkerPage(store: store, key: key)
            }
        }
        .task { if store.profile == nil { await store.load() } }
        .task(id: shown) {
            await store.readNight(shown)
            await store.turn(to: shown)
            for day in [shown] + SteelDayStore.beside(shown) { await store.readNight(day) }
        }
    }

    /// The page of a measure touched: the heart already has one.
    enum Opened: Hashable {
        case measure(V1SleepMeasure, day: String)
        case marker(V1HealthMarker.Key)
    }

    @ViewBuilder
    private func page(_ day: String) -> some View {
        let sleep = store.day.reads[day]?.sleep
        if let sleep, let minutes = sleep.durationMin {
            SteelSides(lift: 28) {
            SteelAnswer(value: SteelBodyWords.minutes(minutes), of: String(localized: "sur \(SteelBodyWords.minutes(sleep.targetMin))")) {
                let said = SteelSleepWords.night(sleep)
                SteelWhy(lead: said.lead, word: said.word, reasons: reasons(sleep), size: 19)
            }
            night(sleep).padding(.top, SharpitSpacing.md)
            tonight(sleep)
            } trailing: {
                if let reading = sleep.reading {
                    trends(reading, day: sleep.trainingDayId)
                    weights(reading)
                } else {
                    habits(sleep)
                }
                past(sleep)
                settings(sleep)
            }
        } else {
            if sleep == nil {
                SteelDayPending(isAsked: store.day.reads[day]?.isAsked == true, what: String(localized: "Je lis ta nuit")) { Task { await store.day.read(day) } }
            } else {
                SteelSentence(sleep?.nightStatus == .pending ? String(localized: "Ta nuit n’est pas encore arrivée.") : String(localized: "Pas de nuit enregistrée."), size: 26).padding(.top, SharpitSpacing.xs)
            }
            if let sleep {
                tonight(sleep)
                past(sleep)
            }
            settings(sleep)
        }
    }

    /// « Nuit du 21 au 22 décembre ».
    private static func name(_ day: String) -> String {
        guard let morning = TrainingDayId.date(day), let evening = Calendar.current.date(byAdding: .day, value: -1, to: morning) else { return String(localized: "Ta nuit") }
        let isOneMonth = Calendar.current.isDate(morning, equalTo: evening, toGranularity: .month)
        let first = isOneMonth ? evening.formatted(.dateTime.day().locale(AppLanguage.locale)) : SteelSeasonWords.day(evening)
        return String(localized: "Nuit du \(first) au \(SteelSeasonWords.day(morning))")
    }

    private func reasons(_ sleep: V1SleepResponse) -> [(name: String, detail: String)] {
        [
            sleep.targetDeltaMin.map { delta in
                (abs(delta) < 10 ? String(localized: "Ton objectif est tenu") : delta < 0 ? String(localized: "\(SteelBodyWords.minutes(-delta)) de moins que ton objectif") : String(localized: "\(SteelBodyWords.minutes(delta)) de plus que ton objectif"),
                 String(localized: "\(SteelBodyWords.minutes(sleep.targetMin)) visées"))
            },
            facts(sleep),
            sleep.stages.awakeMin.flatMap { awake in awake >= 20 ? (String(localized: "\(SteelBodyWords.minutes(awake)) éveillé"), String(localized: "Une fois couché")) : nil },
            sleep.bedtimeMin.map { bed in
                (String(localized: "Couché à \(SteelBodyWords.clock(bed))"), sleep.recommendedBedtimeMin.map { String(localized: "\(SteelBodyWords.clock($0)) conseillé") } ?? String(localized: "L’heure lue par ta montre"))
            },
            sleep.reading == nil ? nil : sleep.regularityMin.map { swing in
                (String(localized: "Coucher à ± \(SteelBodyWords.minutes(swing))"), swing <= 43 ? String(localized: "Régulier sur deux semaines") : String(localized: "Il change beaucoup sur deux semaines"))
            },
            sleep.score.map { score in
                (String(localized: "\(Int(score.rounded())) sur 100"), sleep.averages.score.map { String(localized: "\(Int($0.rounded())) en moyenne sur sept nuits") } ?? String(localized: "La note de cette nuit"))
            },
        ].compactMap(\.self) + sleep.insights.map { ($0.title, $0.detail) }
    }

    /// « 8 h 37 au lit », « 89 % du temps endormi, 3 réveils ».
    private func facts(_ sleep: V1SleepResponse) -> (name: String, detail: String)? {
        let figures = SteelNightFigures.facts(sleep, wakings: store.courses[sleep.trainingDayId]?.wakings).map { "\($0.value) \($0.name)" }
        return figures.first.map { ($0, figures.dropFirst().joined(separator: ", ")) }
    }

    @ViewBuilder
    private func night(_ sleep: V1SleepResponse) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let course = store.courses[sleep.trainingDayId]
            if let course {
                SteelNightStair(course: course, stages: sleep.stages, heart: sleep.reading?.heart ?? [])
                SteelEnds(from: hour(course.start), to: hour(course.end)).padding(.leading, stageNames + 8).padding(.top, 2)
            } else if SteelNightCourse.Depth.allCases.contains(where: { $0.minutes(in: sleep.stages) != nil }) {
                stages(sleep.stages)
            }
            // Never passed off as read: the watch's course reaches the iPhone through Apple Health only.
            if course?.isEstimate == true { Text("Déroulé estimé : ta montre ne l’a pas donné à Apple Santé.").font(SteelType.caption).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm) }
        }
    }

    private func hour(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
    }

    private func stages(_ stages: V1SleepStages) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 8) { stageFigures(stages) }
            VStack(alignment: .leading, spacing: 14) { stageFigures(stages) }
        }
    }

    private func stageFigures(_ stages: V1SleepStages) -> some View {
        ForEach(SteelNightCourse.Depth.allCases, id: \.self) { depth in
            VStack(alignment: .leading, spacing: 1) {
                Text(depth.minutes(in: stages).map(SteelBodyWords.minutes) ?? "—").font(SteelType.font(16, weight: .medium)).tracking(-0.6)
                HStack(spacing: 5) {
                    Circle().fill(depth.ink.color).frame(width: 7, height: 7)
                    Text(SteelNightFigures.name(depth, of: stages)).font(SteelType.font(12, relativeTo: .caption)).foregroundStyle(SharpitColor.slate)
                }
            }
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Tonight

    @ViewBuilder
    private func tonight(_ sleep: V1SleepResponse) -> some View {
        if sleep.trainingDayId == TrainingDayId.today(), let bed = sleep.tonight?.bedtimeMin ?? sleep.recommendedBedtimeMin {
            let need = sleep.sleepNeededMin ?? sleep.recommendedDurationMin, more = sleep.sleepNeededContributors
            SteelPart(title: String(localized: "Ce soir"), trailing: sleep.tonight?.tomorrow.map(tomorrow)) {
                SteelWhy(lead: String(localized: "Couche-toi vers"), word: SteelBodyWords.clock(bed) + ".", reasons: [
                    need.map { (String(localized: "\(SteelBodyWords.minutes($0)) de sommeil"), String(localized: "Ce qu’il te faut cette nuit")) },
                    more.flatMap { $0.debtBoostMin >= 5 ? (String(localized: "+ \(SteelBodyWords.minutes($0.debtBoostMin)) de dette"), String(localized: "Tes dernières nuits")) : nil },
                    more.flatMap { $0.strainBoostMin >= 5 ? (String(localized: "+ \(SteelBodyWords.minutes($0.strainBoostMin)) d’effort"), String(localized: "Ta journée d’entraînement")) : nil },
                ].compactMap(\.self), size: 19)
                .padding(.top, SharpitSpacing.xs)
                if let need, let calm = sleep.tonight?.windDownStartMin ?? sleep.windDownStartMin {
                    SteelEvening(windDown: calm, bed: bed, asleep: need).padding(.top, SharpitSpacing.md)
                } else if let need {
                    Text((more?.debtBoostMin ?? 0) >= 5
                        ? String(localized: "\(SteelBodyWords.minutes(need)) à dormir, dont \(SteelBodyWords.minutes(more?.debtBoostMin ?? 0)) pour rattraper ta dette.")
                        : String(localized: "\(SteelBodyWords.minutes(need)) à dormir."))
                        .font(SteelType.label).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xs)
                }
            }
        }
    }

    private func tomorrow(_ next: V1SleepTonight.Tomorrow) -> String {
        let hour = next.startTime.map { SteelSessionReading.clock($0).map(SteelWords.clock) ?? $0 }
        return [String(localized: "\(next.sportLabel) demain"), hour].compactMap(\.self).joined(separator: ", ")
    }

    // MARK: - Against the athlete's own months

    @ViewBuilder
    private func trends(_ reading: V1SleepReading, day: String) -> some View {
        let measures = reading.measures.filter { $0.key != .unknown }
        if !measures.isEmpty {
            SteelPart(title: String(localized: "Face à ton habitude"), trailing: String(localized: "1 mois")) {
                ForEach(measures) { measure in
                    Button { opened = opening(measure, day: day) } label: { SteelSleepTrend(measure: measure, isLast: measure == measures.last) }.buttonStyle(.sharpitPressable)
                }
            }
        }
    }

    private func opening(_ measure: V1SleepMeasure, day: String) -> Opened {
        switch measure.key {
        case .hrv where store.marker(.hrv) != nil: .marker(.hrv)
        case .restingHr where store.marker(.restingHr) != nil: .marker(.restingHr)
        default: .measure(measure, day: day)
        }
    }

    @ViewBuilder
    private func weights(_ reading: V1SleepReading) -> some View {
        let weights = reading.weights.filter { $0.key != .unknown }
        if !weights.isEmpty {
            SteelPart(title: String(localized: "Ce qui joue sur ton sommeil"), trailing: String(localized: "3 mois")) { SteelSleepWeights(weights: weights) }
        }
    }

    /// Against an older server, which reads no month.
    @ViewBuilder
    private func habits(_ sleep: V1SleepResponse) -> some View {
        if sleep.debt14Min != nil || sleep.regularityMin != nil {
            SteelPart(title: String(localized: "Sur deux semaines")) {
                if let debt = sleep.debt14Min {
                    SteelCause(
                        name: String(localized: "Dette de sommeil"), value: debt < 5 ? String(localized: "aucune") : SteelBodyWords.minutes(debt),
                        note: debt <= 90 ? String(localized: "Sous 1 h 30, rien d’inquiétant") : String(localized: "Au-dessus de 1 h 30, à rattraper"), place: min(1, debt / 300), usual: 0...0.3, ink: .sky
                    )
                }
                if let swing = sleep.regularityMin {
                    SteelCause(
                        name: String(localized: "Heure de coucher"), value: "± " + SteelBodyWords.minutes(swing), note: swing <= 43 ? String(localized: "Régulière") : String(localized: "Elle change beaucoup"),
                        place: min(1, swing / 120), usual: 0...0.36, ink: .sky
                    )
                }
            }
        }
    }

    // MARK: - Through time

    private func past(_ sleep: V1SleepResponse) -> some View {
        SteelPart(title: String(localized: "Dans le temps")) {
            SteelTimeline(
                points: store.track(.sleep, on: sleep.trainingDayId), ink: .sky, look: .bars, aim: sleep.targetMin, says: SteelBodyWords.minutes,
                chosen: Binding(get: { sleep.trainingDayId }, set: { turned = $0 }), reach: $reach
            )
            .padding(.top, SharpitSpacing.sm)
        }
    }

    // MARK: - What is aimed at

    @ViewBuilder
    private func settings(_ sleep: V1SleepResponse?) -> some View {
        if let profile = store.profile {
            let kept = profile.sleepTargetMinutes ?? Int(sleep?.targetMin ?? 480)
            SteelPart(title: String(localized: "Tes réglages")) {
                Button {
                    aim = kept / 5
                    isAiming = true
                } label: { SteelSetting(name: String(localized: "Sommeil visé"), value: SteelWords.duration(isAiming ? aim * 5 : kept)) }
                    .buttonStyle(.sharpitPressable)
                    .steelRule(String(localized: "Ton sommeil visé"), value: $aim, in: 60...132, unit: .fiveMinutes, isPresented: $isAiming)
                    .onChange(of: isAiming) { _, isOpen in if !isOpen, aim != kept / 5 { store.aim(sleepMinutes: aim * 5) } }
                bedtime(profile)
            }
        }
    }

    /// A bedtime of one's own; without one, SharpIt works it out each evening.
    private func bedtime(_ profile: V1AthleteProfile) -> some View {
        Button {
            bed = SleepTargetFormat.date(fromMinutes: profile.sleepBedtimeTargetMin ?? 1_350)
            hadBed = profile.sleepBedtimeTargetMin != nil
            isSettingBed = true
        } label: {
            SteelSetting(name: String(localized: "Heure de coucher"), value: (unsent ?? profile.sleepBedtimeTargetMin).map { SteelBodyWords.clock(Double($0)) } ?? String(localized: "conseillée"))
        }
        .buttonStyle(.sharpitPressable)
        .steelPopover(isPresented: $isSettingBed, width: 300) {
            VStack(spacing: 12) {
                DatePicker("Ton heure de coucher", selection: Binding(get: { bed }, set: { (bed, unsent) = ($0, SleepTargetFormat.minutes(from: $0)) }), displayedComponents: .hourAndMinute).datePickerStyle(.wheel).labelsHidden()
                if hadBed { GlassWord(String(localized: "Suivre l’heure conseillée"), size: 14) { followAdvice() } }
            }
            .padding(16)
        }
        .task(id: unsent) {
            guard unsent != nil else { return }
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { sendBed() }
        }
        .onChange(of: isSettingBed) { _, isOpen in if !isOpen { sendBed() } }
        .onDisappear { sendBed() }
    }

    /// Sent once the wheels have rested, or as the panel closes, with no button to confirm it (the athlete,
    /// 2026-12-26). Never at each turn: the hours then the minutes were two writes, and the older could land last.
    private func sendBed() {
        guard let minutes = unsent else { return }
        unsent = nil
        store.aim(bedtime: minutes)
    }

    private func followAdvice() {
        unsent = nil
        isSettingBed = false
        store.aim(bedtime: nil)
    }
}
