import SwiftUI

/// The age of the body beside the athlete's own, what moves it, and what would make it surer.
struct SteelAgePage: View {
    let store: SteelBodyStore
    let back: String

    @State private var isImporting = false
    @Namespace private var doors

    var body: some View {
        SteelLeaf(small: String(localized: "Âge du corps"), back: back) {
            if let age = store.overview?.synthesis.biologicalAge {
                let years = Int(age.years.rounded())
                SteelWhy(lead: String(localized: "Ton corps a"), word: String(localized: "\(years) ans."), reasons: reasons(age)).padding(.top, 8)
                Text("\(years)").font(SteelType.font(150, relativeTo: .largeTitle)).tracking(-9).frame(maxWidth: .infinity).padding(.top, 6)
                    .dynamicTypeSize(...DynamicTypeSize.large).accessibilityHidden(true)
                if let civil = age.chronologicalYears { rule(age, civil: civil) }
                movers(age).padding(.top, 34)
                surer(age).padding(.top, 26)
                Text("Une estimation pour suivre ta tendance, pas un diagnostic.").font(SteelType.caption).opacity(0.78).padding(.top, 26)
            } else {
                SteelSentence(BiologicalAgeReadout.requirements, size: 22).padding(.top, 8)
            }
        }
        .fullScreenCover(isPresented: $isImporting) {
            SteelBloodImportPage(store: store, back: String(localized: "Âge du corps")).navigationTransition(.zoom(sourceID: "import", in: doors))
        }
    }

    /// « 2 de moins que toi ».
    static func gap(_ age: V1BiologicalAge) -> String? {
        age.chronologicalYears.map { civil in
            switch Int(civil.rounded()) - Int(age.years.rounded()) {
            case 0: String(localized: "comme toi")
            case let less where less > 0: String(localized: "\(less) de moins que toi")
            case let more: String(localized: "\(-more) de plus que toi")
            }
        }
    }

    /// Nil for an input this app does not know yet.
    private static func name(_ key: String) -> String? {
        switch key {
        case "restingHr": String(localized: "Ton pouls au repos")
        case "vo2max": String(localized: "Ton souffle")
        case "phenoAge": String(localized: "Ton sang")
        default: nil
        }
    }

    /// On a rule twelve years wide, the athlete's own age in the middle.
    static func share(_ years: Double, civil: Double) -> Double { min(0.98, max(0.02, 0.5 + (years - civil) / 12)) }

    private func reasons(_ age: V1BiologicalAge) -> [(name: String, detail: String)] {
        [
            Self.gap(age).map { gap in (gap.capitalizedFirst, age.chronologicalYears.map { String(localized: "Tu en as \(Int($0.rounded()))") } ?? "") },
            age.confidenceBand.flatMap { band in
                let said: String? = switch band {
                case "high": String(localized: "Lecture sûre")
                case "medium": String(localized: "Lecture assez sûre")
                case "low": String(localized: "Lecture peu sûre")
                default: nil
                }
                return said.map { ($0, age.missingBloodMarkers?.isEmpty == false ? String(localized: "Une prise de sang l’affinerait") : String(localized: "Elle suit tes dernières mesures")) }
            },
        ].compactMap(\.self)
    }

    private func rule(_ age: V1BiologicalAge, civil: Double) -> some View {
        VStack(spacing: 4) {
            SteelScale(value: age.years, range: min(age.years, civil)...max(age.years, civil), ends: (civil - 6)...(civil + 6), ink: .moss, marks: 48, other: civil)
            ZStack {
                SteelEnds(from: "\(Int((civil - 6).rounded()))", to: "\(Int((civil + 6).rounded()))")
                Text("toi, \(Int(civil.rounded()))").font(SteelType.caption).opacity(0.78)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func movers(_ age: V1BiologicalAge) -> some View {
        let lines = (age.contributions ?? []).compactMap { part in Self.name(part.key).map { (label: $0, effect: BiologicalAgeReadout.effect(part.years), detail: BiologicalAgeReadout.detail(part)) } }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Ce qui le fait bouger")).padding(.bottom, 4)
                ForEach(lines, id: \.label) { SteelItem($0.label, $0.effect, note: $0.detail?.replacingOccurrences(of: " · ", with: ", ")) }
            }
        }
    }

    @ViewBuilder
    private func surer(_ age: V1BiologicalAge) -> some View {
        if let missing = age.missingBloodMarkers, !missing.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Pour l’affiner")).padding(.bottom, 4)
                Button { isImporting = true } label: { SteelItem(String(localized: "Une prise de sang"), String(localized: "importer")) }
                    .buttonStyle(.plain).matchedTransitionSource(id: "import", in: doors)
                SteelFoldedItem(name: String(localized: "Ce qu’il faut demander au labo")) {
                    Text(BiologicalAgeReadout.markerLabels(missing).formatted(.list(type: .and).locale(AppLanguage.locale)))
                }
            }
        }
    }
}
