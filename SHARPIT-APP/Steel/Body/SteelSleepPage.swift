import SwiftUI

/// The night: its length and why, its course, tonight, and the two weeks behind.
struct SteelSleepPage: View {
    let store: SteelBodyStore
    let open: SteelOpener

    /// The night turned to; nil stays on Jour's day.
    @State private var turned: String?
    @State private var isAiming = false
    @State private var isSettingBed = false
    @State private var bed = Date.now
    /// Five minutes a mark.
    @State private var aim = 96

    private var shown: String { turned ?? store.day.today.dayId }

    var body: some View {
        SteelDayLeaf(
            day: shown, name: Self.name, marker: store.day.marker(.sleep),
            openCoach: { open(.discuss(CoachDiscussContext(target: .morningBrief(trainingDayId: shown), label: Self.name(shown), symbol: "moon.zzz"))) },
            refresh: { await store.day.read(shown) }, select: { turned = $0 }
        ) { page($0) }
        .task { if store.profile == nil { await store.load() } }
        .task(id: shown) {
            await store.readNight(shown)
            await store.turn(to: shown)
            for day in [shown] + SteelDayStore.beside(shown) { await store.readNight(day) }
        }
    }

    @ViewBuilder
    private func page(_ day: String) -> some View {
        let sleep = store.day.reads[day]?.sleep
        if let sleep, let minutes = sleep.durationMin {
            SteelWhy(lead: SteelBodyWords.minutes(minutes) + ",", word: SteelBodyWords.night(sleep) ?? "", reasons: reasons(sleep)).padding(.top, 8)
            night(sleep).padding(.top, 20)
            tonight(sleep).padding(.top, 34)
            habits(sleep).padding(.top, 26)
            nights(sleep).padding(.top, 36)
        } else {
            if sleep == nil {
                SteelDayPending(isAsked: store.day.reads[day]?.isAsked == true, what: String(localized: "Je lis ta nuit")) { Task { await store.day.read(day) } }
            } else {
                SteelSentence(sleep?.nightStatus == .pending ? String(localized: "Ta nuit n’est pas encore arrivée.") : String(localized: "Pas de nuit enregistrée."), size: 26).padding(.top, 8)
            }
            if let sleep {
                tonight(sleep).padding(.top, 34)
                nights(sleep).padding(.top, 36)
            }
        }
        goal(sleep).padding(.top, 26)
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
            sleep.stages.awakeMin.flatMap { awake in awake >= 20 ? (String(localized: "\(SteelBodyWords.minutes(awake)) éveillé"), String(localized: "Une fois couché")) : nil },
            sleep.bedtimeMin.map { bed in
                (String(localized: "Couché à \(SteelBodyWords.clock(bed))"), sleep.recommendedBedtimeMin.map { String(localized: "\(SteelBodyWords.clock($0)) conseillé") } ?? String(localized: "L’heure lue par ta montre"))
            },
            sleep.score.map { score in
                (String(localized: "\(Int(score.rounded())) sur 100"), sleep.averages.score.map { String(localized: "\(Int($0.rounded())) en moyenne sur sept nuits") } ?? String(localized: "La note de cette nuit"))
            },
        ].compactMap(\.self) + sleep.insights.map { ($0.title, $0.detail) }
    }

    @ViewBuilder
    private func night(_ sleep: V1SleepResponse) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let course = store.courses[sleep.trainingDayId]
            if let course {
                SteelNight(course: course).frame(height: 170)
                SteelEnds(from: hour(course.start), to: hour(course.end)).padding(.top, 4)
            }
            if SteelNightCourse.Depth.allCases.contains(where: { $0.minutes(in: sleep.stages) != nil }) { stages(sleep.stages).padding(.top, 18) }
            // Never passed off as read: the watch's course reaches the iPhone through Apple Health only.
            if course?.isEstimate == true { Text("Déroulé estimé : ta montre ne l’a pas donné à Apple Santé.").font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, 12) }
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
                    Text(depth.name).font(SteelType.font(12, relativeTo: .caption)).foregroundStyle(SharpitColor.slate)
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
            let need = sleep.sleepNeededMin ?? sleep.recommendedDurationMin
            SteelWhy(lead: String(localized: "Ce soir, couche-toi vers"), word: SteelBodyWords.clock(bed) + ".", reasons: [
                need.map { (String(localized: "\(SteelBodyWords.minutes($0)) de sommeil"), String(localized: "Ce qu’il te faut cette nuit")) },
                sleep.sleepNeededContributors.flatMap { $0.debtBoostMin >= 5 ? (String(localized: "+ \(SteelBodyWords.minutes($0.debtBoostMin)) de dette"), String(localized: "Tes dernières nuits")) : nil },
                sleep.sleepNeededContributors.flatMap { $0.strainBoostMin >= 5 ? (String(localized: "+ \(SteelBodyWords.minutes($0.strainBoostMin)) d’effort"), String(localized: "Ta journée d’entraînement")) : nil },
                sleep.tonight?.tomorrow.flatMap { next in next.startTime.map { ("\(next.sportLabel), \(SteelSessionReading.clock($0).map(SteelWords.clock) ?? $0)", String(localized: "Demain")) } },
            ].compactMap(\.self), size: 22)
        }
    }

    private func habits(_ sleep: V1SleepResponse) -> some View {
        SteelPairs {
            if let debt = sleep.debt14Min {
                SteelWideRule(name: String(localized: "Dette"), value: debt < 5 ? String(localized: "aucune") : SteelBodyWords.minutes(debt), note: String(localized: "sur deux semaines"), place: min(1, debt / 300), usual: 0...0.3, ink: .sky)
            }
            if let swing = sleep.regularityMin {
                SteelWideRule(name: String(localized: "Régularité"), value: "± " + SteelBodyWords.minutes(swing), note: String(localized: "à ton coucher"), place: min(1, swing / 120), usual: 0...0.36, ink: .sky)
            }
        }
    }

    // MARK: - Two weeks

    @ViewBuilder
    private func nights(_ sleep: V1SleepResponse) -> some View {
        let last = Array(sleep.history.suffix(14))
        if last.count > 2 {
            VStack(alignment: .leading, spacing: 14) {
                SteelHead(title: String(localized: "Tes \(last.count) dernières nuits"), trailing: String(localized: "objectif \(SteelBodyWords.minutes(sleep.targetMin))"))
                SteelBars(
                    values: last.map(\.minutes),
                    names: last.enumerated().map { index, night in
                        (last.count - 1 - index).isMultiple(of: 3) ? TrainingDayId.date(night.date).map { String(Calendar.current.component(.day, from: $0)) } ?? "" : ""
                    },
                    ink: .sky, shown: last.firstIndex { $0.date == sleep.trainingDayId }, aim: sleep.targetMin, choose: { turned = last[$0].date }
                )
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(last.compactMap(\.minutes).isEmpty ? "" : String(localized: "\(SteelBodyWords.minutes(last.compactMap(\.minutes).reduce(0, +) / Double(max(1, last.compactMap(\.minutes).count)))) en moyenne"))
        }
    }

    @ViewBuilder
    private func goal(_ sleep: V1SleepResponse?) -> some View {
        if let profile = store.profile {
            let kept = profile.sleepTargetMinutes ?? Int(sleep?.targetMin ?? 480)
            SteelWordFlow {
                SteelSentence(String(localized: "Je vise"), size: 22)
                GlassWord(String(localized: "\(SteelWords.duration(isAiming ? aim * 5 : kept)) par nuit."), size: 22) {
                    aim = kept / 5
                    isAiming = true
                }
                .steelRule(String(localized: "Ton sommeil visé"), value: $aim, in: 60...132, unit: .fiveMinutes, isPresented: $isAiming)
            }
            .onChange(of: isAiming) { _, isOpen in if !isOpen, aim != kept / 5 { store.aim(sleepMinutes: aim * 5) } }
            bedtime(profile).padding(.top, 8)
        }
    }

    /// A bedtime of one's own; without one, SharpIt works it out each evening.
    private func bedtime(_ profile: V1AthleteProfile) -> some View {
        SteelWordFlow {
            SteelSentence(String(localized: "Je me couche"), size: 22)
            GlassWord(profile.sleepBedtimeTargetMin.map { String(localized: "à \(SteelBodyWords.clock(Double($0))).") } ?? String(localized: "à l’heure conseillée."), size: 22) {
                bed = SleepTargetsSheet.date(fromMinutes: profile.sleepBedtimeTargetMin ?? 1_350)
                isSettingBed = true
            }
            .steelPopover(isPresented: $isSettingBed, width: 300) {
                VStack(spacing: 12) {
                    DatePicker("Ton heure de coucher", selection: $bed, displayedComponents: .hourAndMinute).datePickerStyle(.wheel).labelsHidden()
                    Button("Garder cette heure") { keepBed(SleepTargetsSheet.minutes(from: bed)) }.buttonStyle(.steelCold)
                    if profile.sleepBedtimeTargetMin != nil { GlassWord(String(localized: "Suivre l’heure conseillée"), size: 15) { keepBed(nil) } }
                }
                .padding(16)
            }
        }
    }

    private func keepBed(_ minutes: Int?) {
        isSettingBed = false
        store.aim(bedtime: minutes)
    }
}
