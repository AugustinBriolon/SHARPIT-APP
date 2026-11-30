import SwiftUI

/// « Âge biologique », pushed from Santé's age ring (SHARPIT ADR-166): the age against the civil
/// one, how sure the estimate is, what it rests on, and which blood markers would refine it.
struct BiologicalAgeView: View {
    let age: V1BiologicalAge

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                if !contributions.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SanteSectionTitle(String(localized: "Sur quoi il repose"))
                        ForEach(Array(contributions.enumerated()), id: \.offset) { _, row in
                            CliniqueDivider()
                            SanteFigureRow(title: row.label, subtitle: row.detail, value: row.effect)
                                .accessibilityElement(children: .combine)
                        }
                    }
                }
                if let missing = age.missingBloodMarkers, !missing.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        SanteSectionTitle(String(localized: "Pour l'affiner"))
                        Text("Une analyse de sang avec ces marqueurs entre dans le calcul.")
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, SharpitSpacing.sm)
                        ForEach(BiologicalAgeReadout.markerLabels(missing), id: \.self) { label in
                            CliniqueDivider()
                            Text(label)
                                .font(SharpitTypography.body)
                                .foregroundStyle(SharpitColor.foreground)
                                .padding(.vertical, SharpitSpacing.sm)
                        }
                    }
                }
                Text("Une estimation pour suivre ta tendance, pas un diagnostic.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, SharpitSpacing.xl)
        }
        .cliniqueSheet(wash: .neutral, height: 240)
        .navigationTitle("Âge biologique")
        .navigationBarTitleDisplayMode(.large)
    }

    private var contributions: [BiologicalAgeReadout.ContributionLine] {
        (age.contributions ?? []).compactMap(BiologicalAgeReadout.line)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(BiologicalAgeReadout.years(age.years)) ans")
                .font(SharpitTypography.system(size: 44, weight: .semibold, relativeTo: .largeTitle, digits: true))
                .foregroundStyle(SharpitColor.foreground)
            if let comparison = BiologicalAgeReadout.comparison(age) {
                Text(comparison)
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.slate)
            }
            if let confidence = BiologicalAgeReadout.confidence(age.confidenceBand) {
                Text(confidence)
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension BiologicalAgeReadout {
    struct ContributionLine: Equatable {
        let label: String
        let effect: String
        let detail: String?
    }

    /// « Confiance faible / moyenne / élevée »; nil for an older payload or an unknown band.
    static func confidence(_ band: String?) -> String? {
        switch band {
        case "low": String(localized: "Confiance faible")
        case "medium": String(localized: "Confiance moyenne")
        case "high": String(localized: "Confiance élevée")
        default: nil
        }
    }

    /// The input's plain name; nil for a key this app does not know yet.
    static func label(_ key: String) -> String? {
        switch key {
        case "vo2max": String(localized: "Forme cardio (VO₂max)")
        case "phenoAge": String(localized: "Analyse de sang (PhenoAge)")
        case "restingHr": String(localized: "FC au repos")
        default: nil
        }
    }

    /// « −7,3 ans », « +1,2 an »: one decimal, a true minus, « an » below two as French counts.
    static func effect(_ years: Double) -> String {
        let tenths = (years * 10).rounded() / 10
        let magnitude = abs(tenths).formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))
        let signed = (tenths > 0 ? "+" : tenths < 0 ? "−" : "") + magnitude
        return abs(tenths) < 2 ? String(localized: "\(signed) an") : String(localized: "\(signed) ans")
    }

    /// « Mesurée le 1 sept. · compte pour 50 % »: the share only when it is one.
    static func detail(_ contribution: V1BiologicalAge.Contribution) -> String? {
        var parts: [String] = []
        if let asOf = contribution.asOf, let date = APIDate.instant(asOf) ?? APIDate.day(asOf) {
            parts.append(String(localized: "mesurée le \(date.sharpitFormatted(.dateTime.day().month(.abbreviated)))"))
        }
        if let weight = contribution.weight, weight < 1 {
            let share = weight.formatted(.percent.precision(.fractionLength(0)).locale(AppLanguage.locale))
            parts.append(String(localized: "compte pour \(share)"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ").capitalizedFirst
    }

    static func line(_ contribution: V1BiologicalAge.Contribution) -> ContributionLine? {
        guard let label = label(contribution.key) else { return nil }
        return ContributionLine(label: label, effect: effect(contribution.years), detail: detail(contribution))
    }

    /// The catalog's French names, the key itself for one the app does not carry.
    static func markerLabels(_ keys: [String]) -> [String] {
        keys.map { BloodMarkerCatalog.marker($0)?.label ?? $0 }
    }
}
