import SwiftUI

/// A marker touched, with its result when the test holds one.
struct SteelBloodTouched: Identifiable {
    let key: String
    var result: V1BloodTest.Result?
    var id: String { key }
}

/// One blood marker explained: where it stands, what it is, what it can mean, what training does to it.
struct SteelBloodMarkerPage: View {
    let store: SteelBodyStore
    let touched: SteelBloodTouched
    /// What the server says of it against the training before the sample.
    var findings: [V1BloodTestReading.Finding] = []

    private var guide: BloodMarkerGuide? { BloodMarkerGuide.all[touched.key] }
    private var unit: String { touched.result?.unit ?? BloodMarkerCatalog.marker(touched.key)?.unit ?? "" }

    var body: some View {
        SteelLeaf(small: SteelBloodPage.name(touched.key)) {
            if let result = touched.result { standing(result) }
            if let guide {
                Text(guide.words.what).font(SteelType.font(19, weight: .medium)).tracking(-0.2).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, touched.result == nil ? 8 : 26)
            }
            ranges.padding(.top, SharpitSpacing.md)
            if let guide { meanings(guide.words).padding(.top, SharpitSpacing.xs) }
            ForEach(findings, id: \.key) { finding in
                part(String(localized: "Dans tes séances"), finding.text, isStrong: true)
                Text(finding.source).font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xxs)
            }
            history
            Text("Repères généraux chez l’adulte (ABIM, janvier 2026). Ceux de ton labo passent avant, et seul un médecin peut conclure.")
                .font(SteelType.caption).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.xl)
        }
    }

    // MARK: - Where it stands

    private func standing(_ result: V1BloodTest.Result) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(result.value.formatted()).font(SteelType.font(44, weight: .semibold, relativeTo: .largeTitle)).tracking(-1.4)
                Text(unit).font(SteelType.font(19, relativeTo: .title3)).foregroundStyle(SharpitColor.slate)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            Text(SteelBloodPage.note(result).capitalizedStart).font(SteelType.label).foregroundStyle(BloodMarkerReadout.isOutOfRange(result.status) ? SteelInk.gold.color : SharpitColor.slate)
            if let seat = SteelBloodPage.seat(result) {
                SteelStraight(at: seat.place, range: seat.usual, ink: BloodMarkerReadout.isOutOfRange(result.status) ? .gold : .moss).padding(.top, SharpitSpacing.xs)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(.top, SharpitSpacing.xs)
    }

    private var ranges: some View {
        VStack(spacing: 0) {
            if let result = touched.result, result.refLow != nil || result.refHigh != nil {
                SteelItem(String(localized: "Ton labo attend"), range(result.refLow, result.refHigh))
            }
            if let norm = guide?.norm(for: store.profile?.sex) {
                SteelItem(String(localized: "Chez l’adulte"), range(norm.low, norm.high))
            } else if let guide, let female = guide.female, let male = guide.male {
                SteelItem(String(localized: "Chez la femme"), range(female.low, female.high))
                SteelItem(String(localized: "Chez l’homme"), range(male.low, male.high))
            }
        }
    }

    private func range(_ low: Double?, _ high: Double?) -> String { "\(BloodMarkerReadout.reference(low: low, high: high)) \(unit)" }

    // MARK: - What it means

    /// The side the result stands on comes first.
    @ViewBuilder
    private func meanings(_ words: BloodMarkerGuide.Words) -> some View {
        let status = touched.result?.status
        if status == .high {
            part(String(localized: "S’il est haut"), words.high, isStrong: true)
            part(String(localized: "S’il est bas"), words.low)
        } else {
            part(String(localized: "S’il est bas"), words.low, isStrong: status == .low)
            part(String(localized: "S’il est haut"), words.high)
        }
        if let training = words.training { part(String(localized: "Quand tu t’entraînes"), training, isStrong: status == .low || status == .high) }
    }

    private func part(_ title: String, _ text: String, isStrong: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SteelHead(title: title)
            Text(text).font(SteelType.font(17)).lineSpacing(3).foregroundStyle(isStrong ? SharpitColor.foreground : SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, SharpitSpacing.lg)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var history: some View {
        let points = store.blood.history(of: touched.key).points
        if points.count > 1, let first = points.first, let last = points.last {
            VStack(alignment: .leading, spacing: 0) {
                SteelHead(title: String(localized: "Dans le temps"))
                SteelCurve(values: points.map(\.value), ink: .gold, aim: last.refLow ?? last.refHigh).frame(height: 110).padding(.top, SharpitSpacing.md)
                SteelEnds(from: "\(first.value.formatted()), \(SteelBodyWords.shortDay(first.date))", to: "\(last.value.formatted()), \(SteelBodyWords.shortDay(last.date))").padding(.top, SharpitSpacing.xxs)
            }
            .padding(.top, SharpitSpacing.xl)
        }
    }
}
