import SwiftUI

/// Everything the coach read in a session, in the order it is useful.
struct SteelFindingsPage: View {
    let analysis: V1PlannedSessionAnalysis
    let small: String

    struct Part: Equatable {
        let title: String
        let symbol: String
        let lines: [String]
    }

    static func parts(of analysis: V1PlannedSessionAnalysis) -> [Part] {
        [
            Part(title: String(localized: "Ce qui est tenu"), symbol: "checkmark", lines: analysis.strengths ?? []),
            Part(title: String(localized: "À travailler"), symbol: "arrow.up.right", lines: analysis.improvements ?? []),
            Part(title: String(localized: "Ce que montrent les données"), symbol: "waveform.path.ecg", lines: analysis.remarks ?? []),
            Part(title: String(localized: "Zones à réévaluer"), symbol: "bandage", lines: (analysis.physicalReassessments ?? []).map { "\($0.noteTitle)\n\($0.question)" }),
            Part(title: String(localized: "Pour la suite"), symbol: "arrow.turn.down.right", lines: [analysis.recommendation].compactMap(\.self)),
        ].filter { !$0.lines.allSatisfy(\.isEmpty) }
    }

    var body: some View {
        let verdict = SteelComparison.verdict(analysis)
        SteelLeaf(small: small) {
            SteelSentence("\(verdict.lead) \(verdict.word)", size: 26).padding(.top, SharpitSpacing.xs)
            if let summary = analysis.summary, !summary.isEmpty {
                Text(summary).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xs)
            }
            ForEach(Self.parts(of: analysis), id: \.title) { part in
                SteelHead(title: part.title).padding(.top, SharpitSpacing.xl).padding(.bottom, 4)
                ForEach(Array(part.lines.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Image(systemName: part.symbol).font(.system(size: 14, weight: .semibold)).frame(width: 18).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
                        Text(line).font(SteelType.label).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 9)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
