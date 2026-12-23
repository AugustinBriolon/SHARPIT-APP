import SwiftUI

/// The night: its length and why, its course, tonight, and the two weeks behind.
struct SteelSleepPage: View {
    let store: SteelBodyStore
    let back: String
    let open: SteelOpener

    @State private var isAiming = false
    /// Five minutes a mark.
    @State private var aim = 96

    private var sleep: V1SleepResponse? { store.day.sleep }

    var body: some View {
        SteelLeaf(small: small, back: back, openCoach: { open(.coach) }) {
            if let sleep, let minutes = sleep.durationMin {
                SteelWhy(lead: SteelBodyWords.minutes(minutes) + ",", word: SteelBodyWords.night(sleep) ?? "", reasons: reasons(sleep)).padding(.top, 8)
                night(sleep).padding(.top, 20)
                tonight(sleep).padding(.top, 34)
                habits(sleep).padding(.top, 26)
                nights(sleep).padding(.top, 36)
            } else {
                SteelSentence(sleep?.nightStatus == .pending || sleep == nil ? String(localized: "Ta nuit n’est pas encore arrivée.") : String(localized: "Pas de nuit enregistrée."), size: 26).padding(.top, 8)
                if let sleep {
                    tonight(sleep).padding(.top, 34)
                    nights(sleep).padding(.top, 36)
                }
            }
            goal.padding(.top, 26)
        }
        .task {
            if store.profile == nil { await store.load() }
            await store.readNight()
        }
        .onChange(of: store.day.sleep) { Task { await store.readNight() } }
    }

    /// « Nuit du 21 au 22 décembre ».
    private var small: String {
        guard let morning = sleep.flatMap({ TrainingDayId.date($0.trainingDayId) }), let evening = Calendar.current.date(byAdding: .day, value: -1, to: morning) else { return String(localized: "Ta nuit") }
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
        ].compactMap(\.self)
    }

    @ViewBuilder
    private func night(_ sleep: V1SleepResponse) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let course = store.course {
                SteelNight(course: course).frame(height: 170)
                SteelEnds(from: hour(course.start), to: hour(course.end)).padding(.top, 4)
            }
            if SteelNightCourse.Depth.allCases.contains(where: { $0.minutes(in: sleep.stages) != nil }) { stages(sleep.stages).padding(.top, 18) }
            // Never passed off as read: the watch's course reaches the iPhone through Apple Health only.
            if store.course?.isEstimate == true { Text("Déroulé estimé : ta montre ne l’a pas donné à Apple Santé.").font(SteelType.caption).opacity(0.78).padding(.top, 12) }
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
                Text(depth.minutes(in: stages).map(SteelBodyWords.minutes) ?? "—").font(SteelType.font(19, weight: .medium)).tracking(-0.6)
                HStack(spacing: 5) {
                    Circle().fill(depth.ink.color).frame(width: 7, height: 7)
                    Text(depth.name).font(SteelType.font(12, relativeTo: .caption)).opacity(0.8)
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
        if store.day.today.isToday, let bed = sleep.tonight?.bedtimeMin ?? sleep.recommendedBedtimeMin {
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
                SteelWideRule(name: String(localized: "Dette"), value: debt < 5 ? String(localized: "aucune") : SteelBodyWords.minutes(debt), note: String(localized: "sur deux semaines"), place: min(1, debt / 300), usual: 0...0.3, ink: .indigo)
            }
            if let swing = sleep.regularityMin {
                SteelWideRule(name: String(localized: "Régularité"), value: "± " + SteelBodyWords.minutes(swing), note: String(localized: "à ton coucher"), place: min(1, swing / 120), usual: 0...0.36, ink: .indigo)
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
                    ink: .indigo, shown: last.count - 1, aim: sleep.targetMin
                )
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(last.compactMap(\.minutes).isEmpty ? "" : String(localized: "\(SteelBodyWords.minutes(last.compactMap(\.minutes).reduce(0, +) / Double(max(1, last.compactMap(\.minutes).count)))) en moyenne"))
        }
    }

    @ViewBuilder
    private var goal: some View {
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
        }
    }
}
