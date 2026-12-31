import SwiftUI

/// Behind the score: what was asked, how much of it was done, and what the reading found.
struct SteelMatchPage: View {
    let store: SteelDoneStore
    /// The line the plan is drawn behind; nil when nothing it asked can be laid under one.
    let line: (measure: SteelMeasure, ghost: SteelDoneGhost)?

    @State private var held = SteelHeld<Double>()

    /// What the data show of the gap; the coach's own points when it only said those.
    static func found(in analysis: V1PlannedSessionAnalysis) -> [SteelFindingsPage.Part] {
        let parts = SteelFindingsPage.parts(of: analysis)
        let facts = parts.filter { $0.lines == analysis.remarks }
        return facts.isEmpty ? parts.filter { [analysis.strengths, analysis.improvements].contains($0.lines) } : facts
    }

    var body: some View {
        if let recording = store.recording, let analysis = recording.detail.plannedSession?.analysis, let score = analysis.complianceScore {
            page(recording, analysis, score: Int(score.rounded()))
        }
    }

    private func page(_ recording: SteelRecording, _ analysis: V1PlannedSessionAnalysis, score: Int) -> some View {
        let asked = store.asked
        let verdict = SteelComparison.verdict(analysis), parts = asked.map { SteelComparison.parts(recording, asked: $0) } ?? [], found = Self.found(in: analysis)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: SharpitSpacing.md) {
                    SteelScoreRing(score: score, size: 132)
                    VStack(spacing: 4) {
                        SteelSentence("\(verdict.lead) \(verdict.word)", size: 19).multilineTextAlignment(.center)
                        if let name = asked?.title ?? recording.detail.plannedSession?.title { Text(name).font(SteelType.label).foregroundStyle(SharpitColor.slate) }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, SharpitSpacing.md)
                if !parts.isEmpty || line != nil {
                    SteelCardGroup(title: String(localized: "Ce qui était demandé")) {
                        if !parts.isEmpty {
                            SteelDoneCard {
                                ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                                    if index > 0 { CliniqueDivider() }
                                    row(part)
                                }
                            }
                        }
                        if let line {
                            SteelDoneCard(title: line.measure.kind.name) {
                                SteelDoneLine(recording: recording, measure: line.measure, morph: SteelMorph(from: nil, to: line.measure), ghost: line.ghost, held: held)
                            } accessory: { SteelReadMoment(recording: recording, measure: line.measure, held: held) }
                        }
                    }
                }
                if !found.isEmpty {
                    SteelCardGroup(title: String(localized: "Ce qui a joué")) {
                        SteelDoneCard {
                            ForEach(found, id: \.title) { part in
                                ForEach(Array(part.lines.enumerated()), id: \.offset) { _, line in SteelFoundLine(symbol: part.symbol, text: line) }
                            }
                        }
                    }
                }
                Text(note(analysis)).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.md)
            }
            .steelCardColumn(.reading)
        }
        .steelScroll()
        .steelBar(String(localized: "Conformité au plan"))
        .steelPage(isOfCards: true)
    }

    /// A score worked out without the coach says so itself, among what was found.
    private func note(_ analysis: V1PlannedSessionAnalysis) -> String {
        let whole = String(localized: "100 veut dire : la séance exactement comme demandée.")
        return analysis.strengths?.isEmpty == false ? whole + " " + String(localized: "La note est une estimation de ton coach.") : whole
    }

    @ViewBuilder
    private func row(_ part: SteelComparison.Part) -> some View {
        switch part {
        case .minutes(let done, let asked):
            amount(String(localized: "Durée"), String(localized: "\(done) min"), done, asked, note: gap(done - asked))
        case .target(let held, let asked, let band):
            amount(String(localized: "Temps dans la cible"), String(localized: "\(held) min"), held, asked, note: band)
        case .exercises(let done, let asked, let missed):
            amount(String(localized: "Exercices"), "\(done)", done, asked, note: missed.isEmpty ? nil : String(localized: "Pas faits : \(missed.joined(separator: ", "))"))
        }
    }

    private func gap(_ minutes: Int) -> String {
        switch minutes {
        case 0: String(localized: "Comme prévu")
        case ..<0: String(localized: "\(-minutes) min de moins")
        default: String(localized: "\(minutes) min de plus")
        }
    }

    private func amount(_ name: String, _ value: String, _ done: Int, _ asked: Int, note: String?) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SteelBeside(alignment: .firstTextBaseline, spacing: 4) {
                Text(name).font(SteelType.row).frame(maxWidth: .infinity, alignment: .leading)
                Text(value).font(SteelType.font(19, weight: .semibold, relativeTo: .title3))
                Text("sur \(asked)").font(SteelType.note).foregroundStyle(SharpitColor.slate)
            }
            .monospacedDigit()
            SteelShareBar(share: Double(done) / Double(max(1, asked)), color: SteelColor.fill, tall: 12)
            if let note { Text(note).font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One thing found in a session, behind its sign.
struct SteelFoundLine: View {
    let symbol: String
    let text: String
    var most: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).frame(width: 22, height: 22).background(SteelShareBar.track, in: .circle).accessibilityHidden(true)
            Text(text).font(SteelType.font(16)).lineSpacing(2).lineLimit(most).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
