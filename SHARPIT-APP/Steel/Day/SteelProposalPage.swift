import SwiftUI

/// What the night changes in today's session: the two versions on one another, and what the body said.
struct SteelProposalPage: View {
    let proposal: V1TodayMorningProposal
    let name: String
    let answer: (_ accept: Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SteelLeaf(small: name) {
            SteelSentence(proposal.why, size: 26).padding(.top, 14)
            SteelSentence(question, size: 26).padding(.top, 2)
            if let shapes = proposal.shapes { SteelProposalDrawing(shapes: shapes).padding(.top, 26) }
            Text(proposal.changeSummary).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, 10)
            if let evidence = proposal.evidence, !evidence.isEmpty {
                SteelHead(title: String(localized: "Ce que dit ton corps")).padding(.top, 32)
                SteelProposalEvidence(evidence: evidence).padding(.top, 10)
            }
            SteelSoftButton(keepTitle) { say(false) }.padding(.top, 34)
        } action: {
            Button(proposal.direction == .down ? String(localized: "Alléger") : String(localized: "On pousse")) { say(true) }.buttonStyle(.steelTempered)
        }
    }

    private var question: String {
        proposal.to.durationMin.map { "\(SteelWords.longDuration($0)) ?" }
            ?? (proposal.direction == .down ? String(localized: "On allège ?") : String(localized: "On pousse un peu ?"))
    }

    private var keepTitle: String {
        proposal.from.durationMin.map { String(localized: "Garder \(SteelWords.longDuration($0))") } ?? String(localized: "Garder le plan")
    }

    private func say(_ accept: Bool) {
        answer(accept)
        dismiss()
    }
}

/// The session as planned in plain steel, the one offered over it, both on the longer one's time.
struct SteelProposalDrawing: View {
    let shapes: V1SessionShapes
    var height: CGFloat = 120

    var body: some View {
        let most = max((shapes.from + shapes.to).map(\.cost).max() ?? 1, 0.01)
        func stretches(_ steps: [V1SessionShapes.Step]) -> [SteelSession.Stretch] {
            // The server gives what a minute costs, which grows as the square of the effort.
            steps.map { .init(seconds: $0.seconds, effort: max(0.3, 0.9 * ($0.cost / most).squareRoot())) }
        }
        let (was, now) = (shapes.from.reduce(0) { $0 + $1.seconds }, shapes.to.reduce(0) { $0 + $1.seconds })
        let whole = max(was, now, 1)
        return GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                SteelBlocks(stretches: stretches(shapes.from).map { ($0.seconds, $0.effort, 0.12) }, isDark: false, ink: SharpitColor.foreground)
                    .frame(width: proxy.size.width * was / whole)
                SteelLine(shape: stretches(shapes.to), height: height).frame(width: proxy.size.width * now / whole)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// What the body said, each figure against the athlete's own range.
struct SteelProposalEvidence: View {
    let evidence: [V1BodySignal]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 26, alignment: .topLeading)], alignment: .leading, spacing: 26) {
            ForEach(BodySignalReadout.ordered(evidence).prefix(4), id: \.label, content: rule)
        }
    }

    private func rule(_ signal: V1BodySignal) -> some View {
        let band = BodySignalReadout.band(signal)
        let now = signal.days?.last?.value
        let place = band.flatMap { band in now.map { SteelGauge.place($0, in: band) } }
        return SteelWideRule(
            name: signal.label, value: signal.value, note: String(localized: "\(signal.reference) d’habitude"),
            place: place ?? (signal.status == .low ? 0.14 : signal.status == .high ? 0.86 : 0.5), usual: SteelGauge.band, ink: .azure
        )
    }
}
