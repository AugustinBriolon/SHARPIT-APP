#if DEBUG
import SwiftUI

// Mock-ups of 2026-12-26, for the athlete's word: sleep, recovery and effort on one frame. The answer, what
// explains it, what to do, then the time behind. `-SharpitSteelDemo sleepdraft|recoverydraft|effortdraft`.

enum SteelDrafts {
    static func page(_ state: SteelDemo) -> AnyView? {
        [.sleepdraft, .recoverydraft, .effortdraft].contains(state) ? AnyView(SteelDraftHost(state: state)) : nil
    }
}

private struct SteelDraftHost: View {
    let state: SteelDemo
    @State private var store = SteelBodyDemo.store()
    @State private var isReady = false

    var body: some View {
        ZStack {
            if isReady {
                switch state {
                case .sleepdraft: SteelSleepDraft(store: store)
                case .recoverydraft: SteelRecoveryDraft(store: store)
                default: SteelEffortDraft(store: store)
                }
            }
        }
        .task {
            await store.day.load()
            await store.load()
            await store.readNight(store.day.today.dayId)
            isReady = true
        }
    }
}

// MARK: - The frame

/// The answer: one figure, large, and what it means beside it.
private struct SteelAnswer: View {
    let value: String
    var of: String?
    let says: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).font(SteelType.font(52, weight: .semibold, relativeTo: .largeTitle)).tracking(-2)
                if let of { Text(of).font(SteelType.font(19, relativeTo: .title3)).foregroundStyle(SharpitColor.slate) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            SteelSentence(says, size: 22)
        }
        .accessibilityElement(children: .combine)
        .padding(.top, 8)
    }
}

/// One thing that explains the answer: its name, its figure, where it stands, what it is read against.
private struct SteelCause: View {
    let name: String
    let value: String
    let note: String
    let place: Double?
    let usual: ClosedRange<Double>
    let ink: SteelInk

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(SteelType.font(17, weight: .medium))
                Spacer(minLength: 12)
                Text(value).font(SteelType.font(17, weight: .semibold)).contentTransition(.numericText())
            }
            SteelMarks(ink: ink.color, place: place, usual: usual).frame(height: 18)
            Text(note).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

private struct SteelPart<Content: View>: View {
    let title: String
    var trailing: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: title, trailing: trailing)
            content
        }
        .padding(.top, 36)
    }
}

/// A line that opens what is behind it.
private struct SteelSetting: View {
    let name: String
    let value: String

    var body: some View {
        SteelItem(name: name) {
            HStack(spacing: 8) {
                Text(value).font(SteelType.font(17)).foregroundStyle(SharpitColor.slate)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(SharpitColor.slate)
            }
        }
    }
}

// MARK: - Sleep

/// The night on one line: each stage has its name, its time and its share of the night on the same row, and the
/// blocks are tied, so the eye follows the sleeper down and up.
private struct SteelNightStair: View {
    let course: SteelNightCourse
    let stages: V1SleepStages
    private static let row: CGFloat = 46, names: CGFloat = 92

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                ForEach(SteelNightCourse.Depth.allCases, id: \.self) { depth in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(depth.minutes(in: stages).map(SteelBodyWords.minutes) ?? "—").font(SteelType.font(16, weight: .semibold)).tracking(-0.4)
                        Text(depth.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                    }
                    .frame(width: Self.names, height: Self.row, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            Canvas { context, size in draw(in: context, size: size) }.steelTraced(duration: 1).accessibilityHidden(true)
        }
        .frame(height: Self.row * 4)
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let tall: CGFloat = 20
        func middle(_ depth: SteelNightCourse.Depth) -> CGFloat { Self.row * (CGFloat(depth.rawValue) + 0.5) }
        for depth in SteelNightCourse.Depth.allCases {
            context.fill(Path(CGRect(x: 0, y: middle(depth) - 0.5, width: size.width, height: 1)), with: .color(SharpitColor.divider))
        }
        for (before, after) in zip(course.stretches, course.stretches.dropFirst()) {
            let x = size.width * after.from
            var tie = Path()
            tie.move(to: CGPoint(x: x, y: middle(before.depth)))
            tie.addLine(to: CGPoint(x: x, y: middle(after.depth)))
            context.stroke(tie, with: .linearGradient(Gradient(colors: [before.depth.ink.color, after.depth.ink.color].map { $0.opacity(0.35) }), startPoint: CGPoint(x: x, y: middle(before.depth)), endPoint: CGPoint(x: x, y: middle(after.depth))), lineWidth: 1.5)
        }
        for stretch in course.stretches {
            let block = CGRect(x: size.width * stretch.from, y: middle(stretch.depth) - tall / 2, width: max(4, size.width * (stretch.to - stretch.from)), height: tall)
            context.fill(Path(roundedRect: block, cornerRadius: min(6, block.width / 2)), with: .color(stretch.depth.ink.color))
        }
    }
}

struct SteelSleepDraft: View {
    let store: SteelBodyStore

    var body: some View {
        let day = store.day.today.dayId
        SteelLeaf(small: String(localized: "Nuit du 25 au 26 décembre")) {
            if let sleep = store.day.reads[day]?.sleep, let minutes = sleep.durationMin {
                SteelAnswer(value: SteelBodyWords.minutes(minutes), of: "sur \(SteelBodyWords.minutes(sleep.targetMin))", says: "Une nuit courte et agitée.")
                if let course = store.courses[day] {
                    SteelNightStair(course: course, stages: sleep.stages).padding(.top, 22)
                    SteelEnds(from: clock(course.start), to: clock(course.end)).padding(.leading, 104).padding(.top, 2)
                }
                SteelPart(title: "Ce soir", trailing: "Course demain, 12 h 45") {
                    SteelWordFlow {
                        SteelSentence("Couche-toi vers", size: 22)
                        GlassWord("22 h 30.", size: 22) {}
                    }
                    .padding(.top, 8)
                    Text("8 h 25 à dormir, dont 25 min pour rattraper ta dette.").font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, 6)
                }
                SteelPart(title: "Sur deux semaines") {
                    SteelCause(name: "Dette de sommeil", value: "1 h 20", note: "Sous 1 h 30, rien d’inquiétant", place: 0.27, usual: 0...0.3, ink: .sky).padding(.top, 4)
                    SteelCause(name: "Heure de coucher", value: "± 29 min", note: "Régulière", place: 0.24, usual: 0...0.36, ink: .sky)
                }
                SteelPart(title: "Dans le temps") {
                    SteelTimeline(points: store.track(.sleep, on: day), ink: .sky, look: .bars, aim: sleep.targetMin, says: SteelBodyWords.minutes).padding(.top, 10)
                }
                SteelPart(title: "Tes réglages") {
                    SteelSetting(name: "Sommeil visé", value: "8 h")
                    SteelSetting(name: "Heure de coucher", value: "conseillée")
                }
            }
        }
    }

    private func clock(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SteelWords.clock(Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60)
    }
}

// MARK: - Recovery

struct SteelRecoveryDraft: View {
    let store: SteelBodyStore

    var body: some View {
        let day = store.day.today.dayId
        SteelLeaf(small: "Samedi 26 décembre") {
            SteelAnswer(value: "55", of: "sur 100", says: "Reste facile aujourd’hui.")
            SteelStraight(at: 0.55, range: 0.6...1, ink: .moss).padding(.top, 10)
            SteelEnds(from: "à plat", to: "prêt").padding(.top, 2)
            SteelPart(title: "Ce qui te freine") {
                SteelCause(name: "Ta nuit", value: "6 h 36", note: "1 h 24 de moins que visé", place: 0.5, usual: 0.6...1, ink: .sky).padding(.top, 4)
                SteelCause(name: "Variabilité du cœur", value: "56 ms", note: "62 à 74 d’habitude", place: 0.17, usual: 0.32...0.68, ink: .moss)
            }
            SteelPart(title: "Ce qui te porte") {
                SteelCause(name: "Ton entraînement", value: "84", note: "Bien dosé ces derniers jours", place: 0.84, usual: 0.6...1, ink: .copper).padding(.top, 4)
            }
            SteelWordFlow {
                SteelSentence("Et toi, tu te sens", size: 22)
                GlassWord("comment ?", size: 22) {}
            }
            .padding(.top, 34)
            SteelPart(title: "Dans le temps") {
                GlassMenu("Variabilité du cœur", size: 17, choices: [SteelChoice(title: "Variabilité du cœur", isChosen: true), SteelChoice(title: "Pouls au repos"), SteelChoice(title: "Stress")]).padding(.top, 10)
                SteelTimeline(points: store.track(.heart, on: day), ink: .moss, floor: 3.5, says: { "\(Int($0.rounded())) ms" }).padding(.top, 10)
            }
        }
    }
}

// MARK: - Effort

struct SteelEffortDraft: View {
    let store: SteelBodyStore

    var body: some View {
        let day = store.day.today.dayId
        SteelLeaf(small: "Samedi 26 décembre") {
            if let effort = store.day.reads[day]?.effort {
                SteelAnswer(value: EffortReadout.strain(effort.strain.score), of: "sur 21", says: "Il te reste de la place.")
                SteelScale(value: effort.strain.score, range: effort.targetBand.map { min($0.low, $0.high)...max($0.low, $0.high) }, ends: 0...21, ink: .indigo).padding(.top, 10)
                if let band = effort.targetBand {
                    Text("Ta zone du jour : \(SteelBodyWords.number(band.low)) à \(SteelBodyWords.number(band.high))").font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, 2)
                }
                SteelPart(title: "D’où il vient") {
                    SteelFacts(facts: [
                        ("\(Int(effort.load.daily.rounded()))", "charge"), (effort.composition.signals.steps.map(EffortReadout.steps) ?? "—", "pas"),
                        (effort.composition.signals.stress.map { "\(Int($0.rounded()))" } ?? "—", "stress sur 100"),
                    ])
                    .padding(.top, 12)
                }
                week(effort)
                fitness(effort)
                SteelPart(title: "Dans le temps", trailing: "charge des séances") {
                    SteelTimeline(points: store.track(.load, on: day), ink: .indigo, look: .bars, says: { "\(Int($0.rounded()))" }).padding(.top, 10)
                }
            }
        }
    }

    @ViewBuilder
    private func week(_ effort: V1EffortResponse) -> some View {
        let days = Array((effort.strainPerformance?.history ?? []).suffix(7))
        if days.count > 1 {
            SteelPart(title: "Ta semaine", trailing: "conseillé en gris") {
                SteelBars(
                    values: days.map(\.strain), asked: days.map(\.high),
                    names: days.map { TrainingDayId.date($0.date).map { $0.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.locale)).replacingOccurrences(of: ".", with: "") } ?? "" },
                    ink: .indigo, shown: days.count - 1, height: 96
                )
                .padding(.top, 14)
            }
        }
    }

    @ViewBuilder
    private func fitness(_ effort: V1EffortResponse) -> some View {
        if let last = effort.pmc.last {
            SteelPart(title: "Ta forme") {
                SteelTwoLines(first: effort.pmc.map(\.ctl), second: effort.pmc.map(\.atl)).frame(height: 130).padding(.top, 12)
                HStack(spacing: 20) {
                    key("Forme \(Int(last.ctl.rounded()))", .sky)
                    key("Fatigue \(Int(last.atl.rounded()))", .flame)
                    Spacer()
                    Text("Fraîcheur \(TrainingLoadReadout.signed(last.tsb))").font(SteelType.caption).foregroundStyle(SharpitColor.slate)
                }
                .padding(.top, 8)
                SteelCause(name: "Montée de la charge", value: EffortReadout.ramp(effort.load.acwr), note: "Au bon rythme entre 0,9 et 1,3", place: min(1, max(0, (effort.load.acwr - 0.4) / 1.4)), usual: 0.36...0.64, ink: .moss).padding(.top, 8)
            }
        }
    }

    private func key(_ name: String, _ ink: SteelInk) -> some View {
        HStack(spacing: 6) {
            Circle().fill(ink.color).frame(width: 8, height: 8)
            Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        }
    }
}
#endif
