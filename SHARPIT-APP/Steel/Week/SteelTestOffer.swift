import SwiftUI

/// A threshold test, asked where the week is read: one line, and the session it would take the place of.
struct SteelTestOffer: View {
    let tests: ThresholdTestStore
    let open: SteelOpener
    /// Tests put off, and until when.
    @AppStorage("sharpit.tests.later") private var later = ""

    var body: some View {
        if let status = tests.status {
            if !status.results.isEmpty {
                SteelWordFlow {
                    SteelSentence(String(localized: "Ton test est fait,"), size: 22)
                    GlassWord(String(localized: "lire le résultat."), size: 22) { open(.settings(.thresholds)) }
                }
            } else if let proposal = status.proposal, !SteelTestLater.isPutOff(proposal.testId, in: later) {
                VStack(alignment: .leading, spacing: 6) {
                    SteelAsk(lead: SteelTestWords.offer(proposal), word: tests.busy.contains(proposal.testId) ? "…" : String(localized: "on le fait ?"), choices: [
                        SteelChoice(title: String(localized: "Oui"), effect: SteelTestWords.reason(proposal), symbol: "checkmark") {
                            Task { if await tests.accept(proposal) { open(.planChanged) } }
                        },
                        SteelChoice(title: String(localized: "Choisir un autre jour"), symbol: "calendar") { open(.settings(.thresholds)) },
                        SteelChoice(title: String(localized: "Pas maintenant"), symbol: "clock") {
                            withAnimation(.smooth) { later = SteelTestLater.puttingOff(proposal.testId, in: later) }
                        },
                    ], size: 22)
                    if let error = tests.error { Text(error).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
                }
            }
        }
    }
}

/// The tests put off: asked again four weeks later.
nonisolated enum SteelTestLater {
    private static let rest: TimeInterval = 28 * 86_400

    static func isPutOff(_ testId: String, in kept: String, now: Date = .now) -> Bool {
        (read(kept)[testId] ?? 0) > now.timeIntervalSince1970
    }

    static func puttingOff(_ testId: String, in kept: String, now: Date = .now) -> String {
        var all = read(kept).filter { $0.value > now.timeIntervalSince1970 }
        all[testId] = (now.timeIntervalSince1970 + rest).rounded()
        return all.map { "\($0.key)=\(Int($0.value))" }.sorted().joined(separator: ",")
    }

    private static func read(_ kept: String) -> [String: TimeInterval] {
        Dictionary(kept.split(separator: ",").compactMap { entry in
            let parts = entry.split(separator: "=")
            return parts.count == 2 ? TimeInterval(parts[1]).map { (String(parts[0]), $0) } : nil
        }, uniquingKeysWith: { $1 })
    }
}

nonisolated extension SteelTestWords {
    /// « Jeudi, test vélo au lieu de « Seuil », »
    static func offer(_ proposal: V1ThresholdTestStatus.Proposal) -> String {
        let day = (TrainingDayId.date(proposal.date)?.formatted(.dateTime.weekday(.wide).locale(AppLanguage.locale)) ?? proposal.date).capitalizedStart
        let test = switch proposal.sport {
        case "BIKE": String(localized: "test vélo")
        case "RUN": String(localized: "test course")
        default: String(localized: "test natation")
        }
        guard let title = proposal.replaces.title, !title.isEmpty else { return String(localized: "\(day), \(test) au lieu de ta séance,") }
        return String(localized: "\(day), \(test) au lieu de « \(title) »,")
    }

    static func reason(_ proposal: V1ThresholdTestStatus.Proposal) -> String {
        switch proposal.reason {
        case "missing": String(localized: "Je ne connais pas encore ton niveau")
        case "stale": String(localized: "Ton dernier test a plus de trois mois")
        default: String(localized: "Tes zones partent d’une estimation")
        }
    }
}
