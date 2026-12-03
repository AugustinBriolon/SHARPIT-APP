import SwiftUI

// The session page's sections (the athlete's calls, 2026-11-29): each reading full width on the
// sheet — no box, no border, no tint — its title, then its figures big. Colour only where it
// carries meaning: the sport's glyphs, the zones' blue to red, the load's green to red, a muscle a
// slice. Text stays ink.

/// A section's head: its title, and what it adds up to on the trailing side.
struct ActivitySectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote, digits: true))
                    .foregroundStyle(SharpitColor.slate)
                    .contentTransition(.numericText())
            }
        }
    }
}

/// A section of the page: its head over its content, across the sheet's width.
struct ActivityCard<Content: View>: View {
    let title: String
    var trailing: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ActivitySectionHeader(title: title, trailing: trailing)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Hero figures

/// The session's figures two to a row between hairlines: a glyph in the sport's hue and the name,
/// the figure read big under them. No box: the hairlines hold the grid, as Clinique's tables do.
struct ActivityHeroCard: View {
    let metrics: [ActivityHeroMetricData]
    let hue: Color

    private var rows: [[ActivityHeroMetricData]] {
        stride(from: 0, to: metrics.count, by: 2).map { Array(metrics[$0..<min($0 + 2, metrics.count)]) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                CliniqueDivider()
                HStack(spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { index, metric in
                        if index > 0 {
                            Rectangle().fill(SharpitColor.divider).frame(width: 1).padding(.vertical, 12).accessibilityHidden(true)
                        }
                        cell(metric)
                            .padding(.leading, index > 0 ? 16 : 0)
                    }
                    if row.count == 1 { Spacer().frame(maxWidth: .infinity) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            CliniqueDivider()
        }
    }

    @ViewBuilder
    private func cell(_ metric: ActivityHeroMetricData) -> some View {
        if let action = metric.action {
            Button(action: action) { figure(metric).contentShape(.rect) }
                .buttonStyle(.sharpitPressable)
                .accessibilityHint("Ouvre le détail")
        } else {
            figure(metric)
        }
    }

    private func figure(_ metric: ActivityHeroMetricData) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let symbol = metric.symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(hue)
                        .frame(width: 16)
                        .accessibilityHidden(true)
                }
                Text(metric.label)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                    .foregroundStyle(SharpitColor.slate)
                    .lineLimit(1)
                if metric.action != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(metric.value)
                    .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title2, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                if let unit = metric.unit {
                    Text(unit)
                        .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Load against the usual

/// « Charge de la séance »: the session's load on a green → red track, a marker where it sits
/// against the athlete's usual day, the band in words.
struct ActivityLoadImpactCard: View {
    let impact: V1LoadImpact
    let load: Double
    var isExpertReading = false
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ActivityCard(title: String(localized: "Charge de la séance"), trailing: "\(isExpertReading ? "TSS" : String(localized: "charge")) \(Int(load.rounded()))") {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(LoadImpactReadout.word(impact.band))
                        .font(SharpitTypography.system(size: 24, weight: .semibold, relativeTo: .title2))
                        .foregroundStyle(SharpitColor.foreground)
                    Text(LoadImpactReadout.sentence(impact))
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
                GeometryReader { proxy in
                    let x = proxy.size.width * (shown ? LoadImpactReadout.position(impact.ratio) : 0)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(LinearGradient(
                                colors: [SharpitColor.pillarRecovery, SharpitColor.pillarNutrition, SharpitZoneTone.color(4)],
                                startPoint: .leading, endPoint: .trailing
                            ))
                            .frame(height: 10)
                        // The usual day: a tick where the ratio is 1.
                        Rectangle()
                            .fill(SharpitColor.card)
                            .frame(width: 2, height: 10)
                            .offset(x: proxy.size.width * LoadImpactReadout.position(1) - 1)
                        Circle()
                            .fill(SharpitColor.card)
                            .overlay(Circle().strokeBorder(SharpitColor.foreground, lineWidth: 3))
                            .frame(width: 20, height: 20)
                            .offset(x: min(max(x - 10, 0), proxy.size.width - 20))
                    }
                    .frame(height: 20)
                }
                .frame(height: 20)
                HStack {
                    Text("Légère")
                    Spacer()
                    Text("Habituelle")
                    Spacer()
                    Text("Très forte")
                }
                .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption2))
                .foregroundStyle(SharpitColor.slate)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(SharpitMotion.gaugeFill) { shown = true } }
        }
    }
}

nonisolated enum LoadImpactReadout {
    /// The track runs from 0 to 2.5 × the usual day; beyond, the marker sits at the end.
    static func position(_ ratio: Double) -> Double {
        min(max(ratio / 2.5, 0), 1)
    }

    static func word(_ band: V1LoadImpact.Band) -> String {
        switch band {
        case .light: String(localized: "Légère")
        case .moderate: String(localized: "Modérée")
        case .high: String(localized: "Forte")
        case .veryHigh: String(localized: "Très forte")
        }
    }

    /// « 1,4 × ta charge habituelle ».
    static func sentence(_ impact: V1LoadImpact) -> String {
        let ratio = impact.ratio.formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.locale))
        return String(localized: "\(ratio) × ta charge habituelle d’une journée")
    }
}

// MARK: - Zones

/// Time in each zone: one bar cut by the share of each, blue to red, then a line per zone. A
/// segment or a line tapped stands out; the rest fade.
struct ActivityZonesCard: View {
    let title: String
    let zones: [V1ActivityAnalysis.Zone]
    /// A quiet line under the zones, such as the method they were bounded with.
    var footnote: String? = nil
    /// What the zones are bounded in (« bpm », « W »): each line then names its range.
    var unit: String? = nil
    @State private var picked: String?
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ActivityCard(title: title, trailing: ActivityZoneReadout.dominant(zones).map { String(localized: "surtout \($0.shortLabel)") }) {
            VStack(alignment: .leading, spacing: 12) {
                GeometryReader { proxy in
                    HStack(spacing: 3) {
                        ForEach(Array(zones.enumerated()), id: \.element.id) { index, zone in
                            let fraction = ActivityZoneReadout.fraction(zone, of: zones)
                            if fraction > 0 {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(SharpitZoneTone.color(index))
                                    .opacity(picked == nil || picked == zone.id ? 1 : 0.3)
                                    .frame(width: max((proxy.size.width - 12) * fraction * (shown ? 1 : 0), 2))
                                    // Zone after zone, blue to red, as the effort climbed.
                                    .animation(reduceMotion ? nil : .easeOut(duration: 0.35).delay(Double(index) * 0.09), value: shown)
                                    .onTapGesture { toggle(zone.id) }
                            }
                        }
                    }
                }
                .frame(height: 16)
                .accessibilityHidden(true)
                VStack(spacing: 0) {
                    ForEach(Array(zones.enumerated()), id: \.element.id) { index, zone in
                        if index > 0 { CliniqueDivider() }
                        Button { toggle(zone.id) } label: { line(zone, index: index) }
                            .buttonStyle(.sharpitPressable)
                    }
                }
                if let footnote {
                    Text(footnote)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
            }
        }
        .onAppear {
            shown = true  // each segment carries its own delayed animation
        }
    }

    private func toggle(_ id: String) {
        withAnimation(SharpitMotion.selection) { picked = picked == id ? nil : id }
    }

    private func line(_ zone: V1ActivityAnalysis.Zone, index: Int) -> some View {
        let range = unit.flatMap { ActivityZoneReadout.range(zone, isFirst: index == 0, unit: $0) }
        return HStack(spacing: 10) {
            Circle().fill(SharpitZoneTone.color(index)).frame(width: 10, height: 10)
            Text(zone.shortLabel)
                .font(SharpitTypography.system(size: 14, weight: .semibold, relativeTo: .footnote))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(zone.label)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .lineLimit(1)
                if let range {
                    Text(verbatim: range)
                        .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            Text("\(Int(zone.percent.rounded())) %")
                .font(SharpitTypography.system(size: 14, weight: .semibold, relativeTo: .footnote, digits: true))
                .foregroundStyle(SharpitColor.foreground)
            Text(ActivityFormat.duration(zone.seconds))
                .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote, digits: true))
                .foregroundStyle(SharpitColor.slate)
                .frame(width: 58, alignment: .trailing)
        }
        .padding(.vertical, 10)
        .opacity(picked == nil || picked == zone.id ? 1 : 0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(zone.shortLabel), \(zone.label), \(Int(zone.percent.rounded())) %, \(ActivityFormat.duration(zone.seconds))")
        .accessibilityValue(range ?? "")
    }
}

nonisolated enum ActivityZoneReadout {
    /// « Zones : % FC max »; nil when the server named no method.
    static func methodLine(_ method: HrZoneMethod?) -> String? {
        method.map { String(localized: "Zones : \($0.label)") }
    }

    /// « < 137 bpm », « 137–150 bpm », « ≥ 169 bpm »; nil when the server sent no bounds.
    static func range(_ zone: V1ActivityAnalysis.Zone, isFirst: Bool, unit: String) -> String? {
        guard let low = zone.min else { return nil }
        guard let high = zone.max else { return "≥ \(Int(low.rounded())) \(unit)" }
        return isFirst ? "< \(Int(high.rounded())) \(unit)" : "\(Int(low.rounded()))–\(Int(high.rounded())) \(unit)"
    }

    /// A zone's share of the time spent in all of them, 0…1 (the server's percents may not add to 100).
    static func fraction(_ zone: V1ActivityAnalysis.Zone, of zones: [V1ActivityAnalysis.Zone]) -> Double {
        let total = zones.reduce(0) { $0 + max($1.seconds, 0) }
        return total > 0 ? max(zone.seconds, 0) / total : 0
    }

    static func dominant(_ zones: [V1ActivityAnalysis.Zone]) -> V1ActivityAnalysis.Zone? {
        zones.max { $0.seconds < $1.seconds }.flatMap { $0.seconds > 0 ? $0 : nil }
    }
}

// MARK: - Muscles worked

/// A strength session's work by target muscle: a ring cut in slices, its legend, the body map.
struct ActivityMuscleSplitCard: View {
    let split: [MuscleSplitReadout.Slice]
    let unit: MuscleSplitReadout.Unit
    @State private var shown = false
    /// The slice tapped in the legend: it stands out on the ring and alone on the body.
    @State private var picked: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ActivityCard(title: String(localized: "Muscles travaillés"), trailing: unit == .volume ? String(localized: "par volume") : String(localized: "par séries")) {
            VStack(spacing: 20) {
                HStack(spacing: 20) {
                    CliniqueSegmentedRing(
                        fractions: split.map(\.share),
                        colors: split.indices.map { index in
                            MuscleSplitReadout.color(index).opacity(picked == nil || picked == index ? 1 : 0.25)
                        },
                        progress: shown ? 1 : 0
                    )
                    .frame(width: 112, height: 112)
                    .overlay {
                        if let first = picked.map({ split[$0] }) ?? split.first {
                            VStack(spacing: 0) {
                                Text("\(Int((first.share * 100).rounded())) %")
                                    .contentTransition(.numericText())
                                    .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3, digits: true))
                                Text(first.name)
                                    .font(SharpitTypography.system(size: 11, weight: .regular, relativeTo: .caption2))
                                    .foregroundStyle(SharpitColor.slate)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(width: 76)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(split.enumerated()), id: \.offset) { index, slice in
                            Button {
                                withAnimation(SharpitMotion.selection) { picked = picked == index ? nil : index }
                            } label: {
                            HStack(spacing: 8) {
                                Circle().fill(MuscleSplitReadout.color(index)).frame(width: 9, height: 9)
                                Text(slice.name)
                                    .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                                    .foregroundStyle(SharpitColor.foreground)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(Int((slice.share * 100).rounded())) %")
                                    .font(SharpitTypography.system(size: 14, weight: .semibold, relativeTo: .footnote, digits: true))
                                    .foregroundStyle(SharpitColor.foreground)
                            }
                            .opacity(picked == nil || picked == index ? 1 : 0.4)
                            .contentShape(.rect)
                            }
                            .buttonStyle(.sharpitPressable)
                        }
                    }
                }
                let muscles = split.compactMap(\.muscle)
                if !muscles.isEmpty {
                    // At its own height, under the ring: squeezed, its figures ran into the legend.
                    // A slice picked lights its muscle alone.
                    let lit = picked.flatMap { split[$0].muscle }
                    MuscleMap(
                        primary: lit.map { [$0] } ?? Set(muscles.prefix(2)),
                        secondary: lit == nil ? Set(muscles.dropFirst(2)) : []
                    )
                        .padding(.top, 8)
                }
            }
        }
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(SharpitMotion.gaugeFill) { shown = true } }
        }
    }
}

/// A ring cut into slices, each its fraction of the turn with a small gap between them, drawn
/// up to `progress` of the turn (animatable, so the ring sweeps on arrival).
struct CliniqueSegmentedRing: View, Animatable {
    let fractions: [Double]
    let colors: [Color]
    var progress: Double
    var lineWidth: CGFloat = 14

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) / 2 - lineWidth / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let gap = fractions.count > 1 ? 0.012 : 0
            var start = 0.0
            let limit = progress
            for (index, fraction) in fractions.enumerated() where fraction > 0 {
                let end = min(start + fraction, limit)
                if end > start + gap {
                    var path = Path()
                    path.addArc(
                        center: center, radius: radius,
                        startAngle: .degrees(-90 + 360 * (start + gap / 2)),
                        endAngle: .degrees(-90 + 360 * (end - gap / 2)),
                        clockwise: false
                    )
                    context.stroke(path, with: .color(colors[index % colors.count]), style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                }
                start += fraction
            }
        }
        .accessibilityHidden(true)
    }
}

@MainActor enum MuscleSplitReadout {
    enum Unit { case volume, sets }

    struct Slice: Equatable {
        let name: String
        let muscle: Muscle?
        let share: Double
    }

    /// The five muscles worked most, the rest gathered under « Autres ». By volume (kg) when
    /// every exercise carried a load, by sets otherwise: a bodyweight exercise has no kilos.
    static func split(_ sets: [V1ActivityStrengthSet], muscleOf: @MainActor (V1ActivityStrengthSet) -> Muscle? = muscle(of:)) -> (slices: [Slice], unit: Unit) {
        let loaded = !sets.isEmpty && sets.allSatisfy { ($0.weightKg ?? 0) > 0 }
        let unit: Unit = loaded ? .volume : .sets
        var work: [Muscle?: Double] = [:]
        for set in sets {
            let amount = loaded ? Double(set.sets * max(set.reps, 1)) * (set.weightKg ?? 0) : Double(set.sets)
            work[muscleOf(set), default: 0] += amount
        }
        let total = work.values.reduce(0, +)
        guard total > 0 else { return ([], unit) }
        let known = work.compactMap { key, value in key.map { ($0, value) } }.sorted { $0.1 > $1.1 }
        var slices = known.prefix(5).map { Slice(name: ExerciseAnatomy.muscle($0.0.rawValue), muscle: $0.0, share: $0.1 / total) }
        let rest = total - known.prefix(5).reduce(0) { $0 + $1.1 }
        if rest / total > 0.005 {
            slices.append(Slice(name: String(localized: "Autres"), muscle: nil, share: rest / total))
        }
        return (slices, unit)
    }

    @MainActor static func muscle(of set: V1ActivityStrengthSet) -> Muscle? {
        ExerciseMediaCatalog.details(catalogId: set.exerciseCatalogId, name: set.exercise)?.target
    }

    /// The slices' colours: the sports' hues, distinct from one another; « Autres » slate.
    static func color(_ index: Int) -> Color {
        let palette: [Color] = [
            SharpitSportTone.hue(for: .strength), SharpitSportTone.hue(for: .triathlon), SharpitSportTone.hue(for: .swim),
            SharpitSportTone.hue(for: .bike), SharpitSportTone.hue(for: .hike), SharpitColor.slate,
        ]
        return palette[min(index, palette.count - 1)]
    }
}

/// The coach's reading of a session: its mark in the coach's hue beside the headline, then the
/// text a few sentences a paragraph, in ink — it is the point of the section, not a footnote.
struct ActivityCoachReading: View {
    let narrative: V1ActivityNarrative

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                ActivityCoachMark()
                Text(narrative.headline)
                    .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .headline))
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(Array(ActivityNarrativeReadout.paragraphs(narrative.narrative).enumerated()), id: \.offset) { _, paragraph in
                Text(paragraph)
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .textSelection(.enabled)
    }
}

/// No reading yet: one line, as the page's other lines, that asks the coach for it.
struct ActivityCoachAskRow: View {
    let isBusy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ActivityCoachMark()
                VStack(alignment: .leading, spacing: 2) {
                    Text(isBusy ? String(localized: "Le coach lit ta séance…") : String(localized: "Demander l'analyse"))
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.foreground)
                    Text("Ce qui a marché, ce qui a coûté, ce que ça change pour la suite.")
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: SharpitSpacing.xs)
                if isBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .disabled(isBusy)
        .accessibilityHint("Demande au coach de lire la séance")
    }
}

/// The coach's glyph on a round tile of its hue.
private struct ActivityCoachMark: View {
    var body: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(SharpitColor.pillarCoach)
            .frame(width: 40, height: 40)
            .background(SharpitColor.pillarCoach.opacity(0.14), in: Circle())
            .accessibilityHidden(true)
    }
}

/// How the coach's text is laid out.
enum ActivityNarrativeReadout {
    /// Two sentences a paragraph, so a long reading breathes.
    static func paragraphs(_ text: String) -> [String] {
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            if let sentence = sentence?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty {
                sentences.append(sentence)
            }
        }
        guard !sentences.isEmpty else { return [text] }
        return stride(from: 0, to: sentences.count, by: 2).map { sentences[$0..<min($0 + 2, sentences.count)].joined(separator: " ") }
    }
}
