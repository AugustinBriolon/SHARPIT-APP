import SwiftUI

/// « Âge biologique », pushed from Santé's age ring (SHARPIT ADR-166), drawn as the other
/// readings are: the figure and its gap in a pill, a track that sets it against the civil age,
/// then what moves it — one bar per input, left when it makes the athlete younger — and the
/// confidence closing the page as on Effort and Sommeil.
struct BiologicalAgeView: View {
    let age: V1BiologicalAge
    @State private var isDrawn = false

    private var status: CliniqueStatus { BiologicalAgeReadout.status(age) }
    private var contributions: [(line: BiologicalAgeReadout.ContributionLine, years: Double, key: String)] {
        (age.contributions ?? []).compactMap { contribution in
            BiologicalAgeReadout.line(contribution).map { ($0, contribution.years, contribution.key) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                hero
                if !contributions.isEmpty { movers }
                if let missing = age.missingBloodMarkers, !missing.isEmpty { refine(missing) }
                DayDetailConfidenceFooter(
                    pct: age.confidence.map { $0 * 100 },
                    note: String(localized: "Une estimation pour suivre ta tendance, pas un diagnostic.")
                )
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, SharpitSpacing.xl)
        }
        .cliniqueSheet(wash: BiologicalAgeReadout.wash(age), height: 240)
        .navigationTitle("Âge biologique")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { SharpitMotion.run(SharpitMotion.gaugeFill) { isDrawn = true } }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                CliniqueRing(pillar: .nutrition, fraction: 1, symbol: "figure.stand", size: 56)
                // The bar already names the page: the figure stands alone.
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(BiologicalAgeReadout.years(age.years))
                        .font(SharpitTypography.system(size: 52, weight: .semibold, relativeTo: .largeTitle, digits: true))
                        .tracking(-1.5)
                        .foregroundStyle(SharpitColor.foreground)
                    Text("ans")
                        .font(SharpitTypography.system(size: 19, weight: .regular, relativeTo: .title3))
                        .foregroundStyle(SharpitColor.slate)
                }
                Spacer(minLength: SharpitSpacing.xs)
                if let note = SanteHeroReadout.ageNote(age) {
                    CliniqueStatusPill(note, status: status)
                }
            }
            .accessibilityElement(children: .combine)
            if let civil = age.chronologicalYears {
                AgeGapTrack(biological: age.years, civil: civil, tone: status.mark, isDrawn: isDrawn)
            }
        }
    }

    /// « Ce qui le fait bouger »: each input, its effect in years, and a bar from the civil age.
    private var movers: some View {
        VStack(alignment: .leading, spacing: 0) {
            SanteSectionTitle(String(localized: "Ce qui le fait bouger"))
            ForEach(Array(contributions.enumerated()), id: \.offset) { index, item in
                if index > 0 { CliniqueDivider() }
                ContributionRow(
                    line: item.line,
                    years: item.years,
                    look: BiologicalAgeReadout.look(item.key),
                    isDrawn: isDrawn
                )
                .padding(.vertical, 14)
            }
        }
    }

    /// The markers a blood test still lacks, as one card that says what to ask the lab for.
    private func refine(_ missing: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SanteSectionTitle(String(localized: "Pour l'affiner"))
            HStack(alignment: .top, spacing: 14) {
                IconTile(symbol: "drop.fill", tint: SharpitColor.pillarNutrition)
                VStack(alignment: .leading, spacing: 4) {
                    Text(BiologicalAgeReadout.markerLabels(missing).formatted(.list(type: .and).locale(AppLanguage.locale)))
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Demande-les à ta prochaine prise de sang : ton analyse entrera dans le calcul.")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .cliniqueCard()
            .accessibilityElement(children: .combine)
        }
    }
}

/// The civil age as a tick on a track, the biological age as a knob in the pillar's colour, the
/// gap between them filled in the reading's tone — the gap the pill words.
private struct AgeGapTrack: View {
    let biological: Double
    let civil: Double
    let tone: Color
    let isDrawn: Bool

    private var range: ClosedRange<Double> {
        let low = min(biological, civil) - 6
        return low...(max(biological, civil) + 6)
    }

    private func x(_ value: Double, in width: CGFloat) -> CGFloat {
        width * (value - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let width = geo.size.width
                let civilX = x(civil, in: width)
                let ageX = isDrawn ? x(biological, in: width) : civilX
                ZStack(alignment: .leading) {
                    Capsule().fill(SharpitColor.divider).frame(height: 6)
                    Capsule()
                        .fill(tone)
                        .frame(width: abs(ageX - civilX), height: 6)
                        .offset(x: min(ageX, civilX))
                    Capsule()
                        .fill(SharpitColor.foreground)
                        .frame(width: 2, height: 16)
                        .offset(x: civilX - 1)
                    Circle()
                        .fill(SharpitColor.pillarNutrition)
                        .overlay(Circle().strokeBorder(SharpitColor.card, lineWidth: 3))
                        .frame(width: 18, height: 18)
                        .offset(x: ageX - 9)
                }
                .frame(height: 18)
            }
            .frame(height: 18)
            // Each label sits on its own side of the track, as its mark does.
            HStack {
                if biological <= civil { biologicalLabel } else { civilLabel }
                Spacer()
                if biological <= civil { civilLabel } else { biologicalLabel }
            }
            .font(SharpitTypography.system(size: 12, weight: .semibold, relativeTo: .caption, digits: true))
        }
        .accessibilityHidden(true)
    }

    private var biologicalLabel: some View {
        Text("Biologique \(BiologicalAgeReadout.years(biological))").foregroundStyle(SharpitColor.pillarNutrition)
    }

    private var civilLabel: some View {
        Text("Civil \(BiologicalAgeReadout.years(civil))").foregroundStyle(SharpitColor.foreground)
    }
}

/// One input: its tile, name and reading date, its effect in its tone, and a bar that leaves the
/// civil age leftward when the input makes the athlete younger, rightward when older.
private struct ContributionRow: View {
    let line: BiologicalAgeReadout.ContributionLine
    let years: Double
    let look: (symbol: String, tint: Color)
    let isDrawn: Bool

    private var status: CliniqueStatus { years < -0.05 ? .good : years > 0.05 ? .watch : .unknown }
    /// Five years either way fills half the track: ADR-045 caps the adjustments at ±5 in all.
    private var reach: Double { min(abs(years) / 5, 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                IconTile(symbol: look.symbol, tint: look.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.label)
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.foreground)
                    if let detail = line.detail {
                        Text(detail)
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
                Spacer(minLength: SharpitSpacing.xs)
                Text(line.effect)
                    .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body, digits: true))
                    .foregroundStyle(status == .unknown ? SharpitColor.foreground : status.foreground)
            }
            GeometryReader { geo in
                let half = geo.size.width / 2
                let length = half * (isDrawn ? reach : 0)
                ZStack(alignment: .leading) {
                    Capsule().fill(SharpitColor.divider).frame(height: 5)
                    Capsule()
                        .fill(status.mark)
                        .frame(width: length, height: 5)
                        .offset(x: years < 0 ? half - length : half)
                    Rectangle()
                        .fill(SharpitColor.slate.opacity(0.5))
                        .frame(width: 1, height: 11)
                        .offset(x: half)
                }
                .frame(height: 11)
            }
            .frame(height: 11)
            .padding(.leading, 48)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A rounded tile in its tint's wash, as Santé's tables draw an input.
private struct IconTile: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 36, height: 36)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension BiologicalAgeReadout {
    struct ContributionLine: Equatable {
        let label: String
        let effect: String
        let detail: String?
    }

    /// Younger than the civil age reads good, older reads watch, the same carries no tone.
    static func status(_ age: V1BiologicalAge) -> CliniqueStatus {
        guard let civil = age.chronologicalYears else { return .unknown }
        let gap = Int(civil.rounded()) - Int(age.years.rounded())
        return gap > 0 ? .good : gap < 0 ? .watch : .unknown
    }

    static func wash(_ age: V1BiologicalAge) -> CliniqueWash {
        switch status(age) {
        case .good: .good
        case .watch: .watch
        default: .neutral
        }
    }

    /// Each input's glyph and colour, the pillar it belongs to: the heart's rhythm in sleep blue,
    /// fitness in recovery green, blood in the age's own orange.
    static func look(_ key: String) -> (symbol: String, tint: Color) {
        switch key {
        case "vo2max": ("bolt.fill", SharpitColor.pillarRecovery)
        case "phenoAge": ("drop.fill", SharpitColor.pillarNutrition)
        case "restingHr": ("heart.fill", SharpitColor.pillarSleep)
        default: ("circle.fill", SharpitColor.slate)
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
