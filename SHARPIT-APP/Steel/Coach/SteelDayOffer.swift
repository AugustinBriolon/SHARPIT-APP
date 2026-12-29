import SwiftUI

/// Today's proposal as the coach shows it: read live from the day, never from the message that announced it.
struct SteelDayOffer: Equatable {
    var proposal: V1TodayMorningProposal
    /// The session it changes, as the plan names it.
    var name: String
    var hour: Double?
}

/// What became of today's proposal, kept on the iPhone for the day: the server only says that none waits.
nonisolated struct SteelOfferAnswer: Codable, Equatable, Sendable {
    static let key = "sharpit.dayOffer.answer"

    var day: String
    var decisionId: String
    var sessionId: String
    var name: String
    var isAccepted: Bool
    var isEasier: Bool
    var minutes: Int?

    static func kept(on day: String, defaults: UserDefaults = .standard) -> SteelOfferAnswer? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }.flatMap { $0.day == day ? $0 : nil }
    }

    func keep(defaults: UserDefaults = .standard) { defaults.set(try? JSONEncoder().encode(self), forKey: Self.key) }
}

/// What the coach shows of today, and how it is answered.
struct SteelCoachDay {
    var offer: SteelDayOffer?
    var answer: SteelOfferAnswer?
    /// Not had on screen yet: the bar's mark promised it.
    var isNew = false
    /// The morning is not said: its answer may change the proposal, or bring one.
    var asksFeeling = false
    var seen: () -> Void = {}
    var settle: (Bool) -> Void = { _ in }
}

/// The proposal in the coach's own thread, answered where it is read.
struct SteelOfferCard: View {
    let offer: SteelDayOffer
    let answer: (Bool) -> Void
    /// Opens the talk about it; nil once the thread is about it.
    var discuss: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var proposal: V1TodayMorningProposal { offer.proposal }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Ma proposition du jour"), trailing: offer.hour.map(SteelWords.clock))
            HStack(alignment: .top, spacing: 10) {
                if let sport = proposal.sessionType.flatMap(V1ActivityType.init(rawValue:)) {
                    SteelEngraving(mark: .symbol(sport.steelSymbol), ink: sport.steelInk, isLit: true, size: 24).frame(width: 28, height: 34)
                }
                SteelSentence(offer.name, size: 22).frame(minHeight: 34)
            }
            .padding(.top, 6)
            if let shapes = proposal.shapes { SteelProposalDrawing(shapes: shapes, height: 88).padding(.top, 14) }
            SteelEnds(from: proposal.changeSummary, to: length ?? "").accessibilityHidden(false).padding(.top, 8)
            if let evidence = proposal.evidence, !evidence.isEmpty {
                SteelFoldedItem(name: String(localized: "Ce que dit ton corps")) { SteelProposalEvidence(evidence: evidence).foregroundStyle(SharpitColor.foreground).padding(.top, 14) }.padding(.top, 6)
            }
            buttons.padding(.top, 14)
            if let discuss {
                Button("On en parle", action: discuss).font(SteelType.label).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect)
            }
        }
    }

    private var length: String? {
        guard let now = proposal.to.durationMin else { return nil }
        guard let was = proposal.from.durationMin, was != now else { return SteelWords.duration(now) }
        return String(localized: "\(SteelWords.duration(now)) au lieu de \(SteelWords.duration(was))")
    }

    private var buttons: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button(proposal.direction == .down ? String(localized: "Alléger") : String(localized: "On pousse")) { answer(true) }.buttonStyle(.steelTempered)
            Button("Garder le plan") { answer(false) }.buttonStyle(.steelCold).frame(maxWidth: isLarge ? .infinity : 160)
        }
    }
}

/// The proposal once answered: what was decided, and the way to the session.
struct SteelOfferSettled: View {
    let answer: SteelOfferAnswer
    let open: SteelOpener

    var body: some View {
        Button { open(.session("planned-\(answer.sessionId)")) } label: {
            SteelItem(
                answer.name, answer.isAccepted ? answer.minutes.map(SteelWords.duration) ?? "" : "", note: Self.said(answer),
                mark: SteelEngraving(mark: .symbol("checkmark.circle.fill"), ink: .moss, isLit: true, size: 26)
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("Ouvre la séance")
    }

    static func said(_ answer: SteelOfferAnswer) -> String {
        guard answer.isAccepted else { return String(localized: "Gardée comme prévu") }
        return answer.isEasier ? String(localized: "Allégée dans ton plan") : String(localized: "Renforcée dans ton plan")
    }
}
