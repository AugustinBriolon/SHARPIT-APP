import SwiftUI

/// What the coach made of a session: its verdict, what was held, what to work on, and the next time; or the
/// way to ask.
struct SteelCoachCard: View {
    let detail: V1ActivityDetail
    let isAsking: Bool
    let notice: String?
    let ask: () -> Void
    let discuss: () -> Void
    let openFindings: (V1PlannedSessionAnalysis) -> Void

    @State private var showsWords = false

    var body: some View {
        SteelDoneCard {
            SteelCoachHead(title: String(localized: "Avis du coach"))
            if let analysis = detail.plannedSession?.analysis {
                read(analysis)
            } else if let narrative = detail.narrativeAnalysis {
                told(narrative)
            } else if detail.plannedSession?.awaitsAnalysis(sessionDate: detail.date, duration: detail.duration) == true {
                Text("Ton coach lit ta séance.").font(SteelType.label).foregroundStyle(SharpitColor.slate)
            } else {
                unread
            }
        }
    }

    @ViewBuilder
    private func read(_ analysis: V1PlannedSessionAnalysis) -> some View {
        let verdict = SteelComparison.verdict(analysis)
        SteelSentence("\(verdict.lead) \(verdict.word)", size: 19)
        if analysis.strengths?.first == nil, analysis.improvements?.first == nil, let summary = analysis.summary, !summary.isEmpty { SteelFoundLine(symbol: "text.alignleft", text: summary, most: 3) }
        // One of each: the others are behind « Toute l’analyse ».
        if let held = analysis.strengths?.first { SteelFoundLine(symbol: "checkmark", text: held, most: 3) }
        if let short = analysis.improvements?.first { SteelFoundLine(symbol: "arrow.up.right", text: short, most: 3) }
        if let next = analysis.recommendation, !next.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text("Pour la suite").font(SteelType.font(14, relativeTo: .footnote)).foregroundStyle(SharpitColor.slate)
                Text(next).font(SteelType.font(16)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(SharpitSpacing.sm)
            .background(SharpitColor.slate.opacity(0.12), in: .rect(cornerRadius: SharpitRadius.inset, style: .continuous))
            .accessibilityElement(children: .combine)
        }
        if let narrative = detail.narrativeAnalysis { SteelFoldedItem(name: narrative.headline) { Text(narrative.narrative) }.environment(\.steelIsLastRow, true) }
        ways(String(localized: "Toute l’analyse")) { openFindings(analysis) }
        if let said = isAsking ? String(localized: "Ton coach lit ta séance.") : notice { Text(said).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
    }

    @ViewBuilder
    private func told(_ narrative: V1ActivityNarrative) -> some View {
        SteelSentence(narrative.headline, size: 19)
        Text(narrative.narrative).font(SteelType.font(16)).lineSpacing(3).lineLimit(showsWords ? nil : 3).fixedSize(horizontal: false, vertical: true)
        ways(showsWords ? nil : String(localized: "Lire la suite")) { withAnimation(SharpitMotion.gated(.smooth)) { showsWords = true } }
    }

    @ViewBuilder
    private var unread: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Ton coach n’a pas encore lu cette séance").font(SteelType.font(16, weight: .semibold, relativeTo: .headline))
            Text("Ce qui est tenu, ce qu’il faut travailler, et la suite.").font(SteelType.note).foregroundStyle(SharpitColor.slate)
        }
        .fixedSize(horizontal: false, vertical: true)
        Button(isAsking ? String(localized: "Ton coach lit ta séance") : String(localized: "Demander son avis"), action: ask).buttonStyle(.steelTempered).disabled(isAsking)
        if let notice { Text(notice).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
    }

    /// To read more, and to answer; one under the other once the words no longer fit.
    private func ways(_ more: String?, _ read: @escaping () -> Void) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: SharpitSpacing.xs) { doors(more, read) }
            VStack(spacing: SharpitSpacing.xs) { doors(more, read) }
        }
    }

    @ViewBuilder
    private func doors(_ more: String?, _ read: @escaping () -> Void) -> some View {
        if let more { SteelCardButton(name: more, act: read) }
        SteelCardButton(name: String(localized: "En parler"), act: discuss)
    }
}

/// The coach's mark and what it speaks of: the one card that wears a sign.
struct SteelCoachHead: View {
    let title: String

    var body: some View {
        HStack(spacing: SharpitSpacing.xs) {
            SteelKnot(size: 26, isStill: true)
            Text(title).font(SteelType.font(14, weight: .semibold, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate).accessibilityAddTraits(.isHeader)
        }
    }
}

/// A button as wide as its card allows.
struct SteelCardButton: View {
    let name: String
    let act: () -> Void

    var body: some View {
        Button(action: act) { Text(name).font(SteelType.font(16, weight: .medium)).lineLimit(1).padding(.horizontal, SharpitSpacing.sm).frame(maxWidth: .infinity, minHeight: 44).contentShape(.capsule).steelGlass() }.buttonStyle(.plain)
    }
}
