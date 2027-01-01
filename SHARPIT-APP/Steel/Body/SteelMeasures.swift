import SwiftUI

// What the pages of the weight, the heart and the age hold beside their own object (`docs/adr/0124`): one measure among
// others, as wide as the page and low, and the blood as the lab gave it.

/// A figure, what is said of it, its time in the groove of what is usual, and what it means.
struct SteelStrip: View {
    let value: String
    let word: String?
    let trace: SteelGrooved
    /// The two ends of what is usual, as they are said.
    var usual: String?
    var span: String?
    var meaning: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelFigured(value: value, word: word)
            if !trace.runs.isEmpty {
                trace.frame(height: 66).padding(.top, SharpitSpacing.sm)
                HStack {
                    if let usual { Text("D’habitude, \(usual)") }
                    Spacer(minLength: 8)
                    if let span { Text(span) }
                }
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.xs)
            }
            if let meaning { Text(meaning).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.sm) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// « 54 de VO₂ max, juste dans la moyenne ».
struct SteelFigured: View {
    let value: String
    let word: String?

    var body: some View {
        SteelWordFlow(gap: 8) {
            Text(value).font(SteelType.font(26, weight: .semibold, relativeTo: .title2)).tracking(-0.6)
            if let word { Text(word).font(SteelType.note).foregroundStyle(SharpitColor.slate) }
        }
        .padding(.top, 2)
    }
}

/// A blood test as it was logged: every result the lab gave a range for, and those that leave it. Nothing is asked for.
struct SteelBlood: View {
    let test: V1BloodTest
    /// The age its markers give, when they are the nine that can.
    let age: Int?
    let open: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let reading = SteelBloodReading(test.results)
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ton sang").font(SteelType.font(19, weight: .semibold, relativeTo: .title3)).tracking(-0.2)
                            Text("Analyse du \(SteelSeasonWords.day(test.sampledAt))").font(SteelType.note).foregroundStyle(SharpitColor.slate)
                        }
                        Spacer(minLength: 8)
                        SteelPoint()
                    }
                    if reading.held > 0 {
                        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(spacing: 22))
                        layout {
                            ring(reading)
                            outside(reading).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        Text("\(test.results.count) marqueurs, sans plage donnée par le labo.").font(SteelType.font(16))
                    }
                }
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityElement(children: .combine)
            if let caution = reading.caution { note(caution) }
            if let age { note(String(localized: "Cette analyse suffit aussi à estimer l’âge de ton sang : \(age) ans. Il compte dans tes anneaux.")) }
        }
    }

    private func note(_ text: String) -> some View { Text(text).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }

    private func ring(_ reading: SteelBloodReading) -> some View {
        SteelBloodRing(reading: reading).frame(width: 128, height: 128)
    }

    @ViewBuilder
    private func outside(_ reading: SteelBloodReading) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if reading.outside.isEmpty { note(String(localized: "Tout est dans la plage de ton labo.")) }
            ForEach(reading.outside.prefix(3), id: \.markerKey) { result in
                VStack(alignment: .leading, spacing: 1) {
                    SteelBeside(spacing: 8) {
                        Text(SteelBloodPage.name(result.markerKey)).font(SteelType.font(16, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading)
                        Text(BloodMarkerReadout.value(result.value, unit: result.unit)).font(SteelType.font(16, weight: .semibold)).fixedSize()
                    }
                    Text(SteelBloodPage.note(result)).font(SteelType.font(12, weight: .semibold, relativeTo: .footnote)).foregroundStyle(SteelChapterWords.ink(isDark: colorScheme == .dark))
                }
            }
            if reading.outside.count > 3 { note(String(localized: "Et \(reading.outside.count - 3) de plus.")) }
        }
    }
}

/// What a test says, whatever it holds.
nonisolated struct SteelBloodReading {
    /// A result for which the lab gave no range cannot be in it or out of it.
    let held: Int
    let outside: [V1BloodTest.Result]
    /// In the order of the test, true where the result leaves its range.
    let marks: [Bool]

    init(_ results: [V1BloodTest.Result]) {
        let ranged = results.filter { $0.status != .noReference }
        held = ranged.count
        marks = ranged.map { $0.status == .low || $0.status == .high }
        outside = ranged.filter { $0.status == .low || $0.status == .high }
    }

    /// A lab's range holds 95 % of healthy people: one result in twenty leaves it with nothing wrong.
    var caution: String? {
        guard !outside.isEmpty else { return nil }
        guard held >= 15 else { return String(localized: "Hors plage ne veut pas dire malade. Parles-en à ton médecin.") }
        return held < 50
            ? String(localized: "Hors plage ne veut pas dire malade : chez quelqu’un en bonne santé, un ou deux résultats sur \(held) en sortent souvent. Parles-en à ton médecin.")
            : String(localized: "Hors plage ne veut pas dire malade : chez quelqu’un en bonne santé, deux ou trois résultats sur \(held) en sortent souvent. Parles-en à ton médecin.")
    }
}

/// An arc a result, as many as were logged, and how many stand in their range. Large, it opens the test's own page.
struct SteelBloodRing: View {
    let reading: SteelBloodReading
    var isLarge = false
    @State private var isDrawn = false

    var body: some View {
        SteelBloodArcs(isOutside: reading.marks, shown: isDrawn ? 1 : 0)
            .overlay {
                VStack(spacing: 0) {
                    (Text(verbatim: "\(reading.held - reading.outside.count)").font(SteelType.fixed(isLarge ? 56 : 26, weight: .semibold)) + Text(verbatim: " / \(reading.held)").font(SteelType.fixed(isLarge ? 26 : 16)).foregroundStyle(SharpitColor.slate)).monospacedDigit()
                    Text("dans la plage").font(SteelType.fixed(isLarge ? 16 : 12)).foregroundStyle(SharpitColor.slate)
                }
            }
            .steelSeen { withAnimation(SharpitMotion.gated(.easeOut(duration: 1.1))) { isDrawn = true } }
            .accessibilityElement(children: .combine)
    }
}

private struct SteelBloodArcs: View, Animatable {
    let isOutside: [Bool]
    var shown: Double
    var animatableData: Double { get { shown } set { shown = newValue } }

    var body: some View {
        SteelLitCanvas { context, size in
            let count = isOutside.count, scale = size.width / 128, centre = CGPoint(x: size.width / 2, y: size.height / 2), radius = size.width / 2 - 9 * scale
            let wide = (count < 24 ? 7.5 : 4.6) * scale, turn = 2 * Double.pi / Double(max(1, count))
            // Round ends reach half a line past the arc on both sides.
            let gap = min(turn * 0.8, Double((wide + 3 * scale) / radius))
            for (index, isOut) in isOutside.enumerated() {
                let here = min(1, max(0, shown * Double(count) - Double(index)))
                guard here > 0 else { break }
                let from = -Double.pi / 2 + turn * Double(index) + gap / 2, to = from + max(0.01, turn - gap), ink = isOut ? SteelInk.flame : .rose
                var arc = Path()
                arc.addArc(center: centre, radius: radius + (isOut ? 4 * scale : 0), startAngle: .radians(from), endAngle: .radians(to), clockwise: false)
                var lit = context
                if isOut { lit.addFilter(.shadow(color: ink.color.opacity(0.65), radius: 5 * scale)) }
                lit.stroke(arc, with: .color(ink.color.opacity(here * (isOut ? 1 : 0.45 + 0.5 * Double(index) / Double(count)))), style: StrokeStyle(lineWidth: isOut ? max(wide, 7 * scale) : wide, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
