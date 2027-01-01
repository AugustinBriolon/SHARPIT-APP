import SwiftUI

// What the recovery page draws (`docs/adr/0118`): the mark in its light, what the night gave back, and the words.

nonisolated enum SteelRecoveryWords {
    /// « Ton corps récupère encore. »
    static func said(_ score: Double) -> (lead: String, word: String) {
        switch score {
        case 80...: (String(localized: "Ton corps a bien"), String(localized: "récupéré."))
        case 60..<80: (String(localized: "Ton corps a"), String(localized: "presque récupéré."))
        default: (String(localized: "Ton corps"), String(localized: "récupère encore."))
        }
    }

    /// The way a measure holds the recovery back; the other way, it is a good sign.
    static func holdsBack(_ measure: V1SleepMeasure) -> Bool {
        switch measure.key {
        case .hrv, .sleep: measure.standing == .below
        case .restingHr, .stress: measure.standing == .above
        default: false
        }
    }

    /// What a night gave back: the level it started from, after midnight, and the highest it reached by the time one is up.
    static func recharge(_ battery: SteelBattery, bed: Double?, wake: Double?) -> (from: Int, to: Int, slots: [Int?], peak: Int)? {
        guard let wake else { return nil }
        let start = bed.map { $0 >= 720 ? 0 : Int($0 / 10) } ?? 0, end = min(battery.slots.count, Int(wake / 10) + 4)
        guard start < end else { return nil }
        let night = Array(battery.slots[start..<end])
        guard let from = night.compactMap(\.self).first, let to = night.compactMap(\.self).max(), to > from, let peak = night.firstIndex(of: to) else { return nil }
        return (from, to, Array(night[...peak]), start + peak)
    }
}

/// The mark of the day in a ring that lights the page.
struct SteelLitRing: View {
    let score: Int
    let ink: SteelInk
    let name: String
    var size: CGFloat = 172
    @State private var isPoured = false
    @Environment(\.steelIsTurned) private var isTurned

    var body: some View {
        let share = isPoured || isTurned ? min(1, max(0, Double(score) / 100)) : 0, line = size / 11.5
        ZStack {
            Circle().stroke(SharpitColor.slate.opacity(0.16), lineWidth: line)
            Circle().trim(from: 0, to: share)
                .stroke(LinearGradient(gradient: ink.lit, startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: ink.color.opacity(0.5), radius: 12, y: 3)
            VStack(spacing: -2) {
                Text(verbatim: "\(score)").font(SteelType.fixed(56, weight: .semibold)).tracking(-2).monospacedDigit().contentTransition(.numericText(value: Double(score)))
                Text("sur 100").font(SteelType.fixed(12, weight: .regular)).foregroundStyle(SharpitColor.slate)
            }
        }
        .frame(width: size, height: size)
        .padding(line / 2)
        .animation(SharpitMotion.gated(.spring(duration: 0.9, bounce: 0.1)), value: isPoured)
        .geometryGroup()
        .steelSeen { isPoured = true }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(String(localized: "\(score) sur 100"))
    }
}

/// A level through a stretch of the day, its light under it.
struct SteelLitLevel: View {
    let slots: [Int?]
    /// The places marked by a bead.
    var beads: [Int] = []
    var ink = SteelInk.moss

    var body: some View {
        SteelLitCanvas { context, size in
            guard slots.count > 1 else { return }
            func point(_ index: Int, _ level: Double) -> CGPoint { CGPoint(x: size.width * CGFloat(index) / CGFloat(slots.count - 1), y: 6 + (size.height - 6) * CGFloat(1 - level / 100)) }
            for run in SteelBend.runs(slots.map { $0.map(Double.init) }) {
                guard let first = run.first, let last = run.last else { continue }
                let line = SteelBend.path(run.map { point($0.0, $0.1) })
                var under = line
                under.addLine(to: CGPoint(x: point(last.0, 0).x, y: size.height))
                under.addLine(to: CGPoint(x: point(first.0, 0).x, y: size.height))
                under.closeSubpath()
                context.fill(under, with: .linearGradient(Gradient(colors: [ink.color.opacity(0.34), ink.color.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                var lit = context
                lit.addFilter(.shadow(color: ink.color.opacity(0.4), radius: 5, y: 2))
                lit.stroke(line, with: .color(ink.color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
            for place in beads {
                guard slots.indices.contains(place), let level = slots[place] else { continue }
                let middle = point(place, Double(level)), x = min(size.width - 6, max(6, middle.x))
                func disc(_ radius: CGFloat) -> CGRect { CGRect(x: x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius) }
                context.fill(Path(ellipseIn: disc(8)), with: .color(SharpitColor.card))
                context.fillLit(disc(5.5), radius: 5.5, ink: ink)
            }
        }
        .accessibilityHidden(true)
    }
}

/// « Ta nuit t’a rechargé de 47 ».
struct SteelRecharge: View {
    let battery: SteelBattery
    let bed: Double?
    let wake: Double?

    var body: some View {
        if let night = SteelRecoveryWords.recharge(battery, bed: bed, wake: wake) {
            SteelPart(title: String(localized: "Ta nuit t’a rechargé de \(night.to - night.from)"), trailing: battery.isMeasured ? "Body Battery" : String(localized: "estimé")) {
                SteelLitLevel(slots: night.slots, beads: [0, night.slots.count - 1]).frame(height: 96).steelTraced().padding(.top, SharpitSpacing.sm)
                SteelEnds(
                    from: String(localized: "\(night.from) au coucher"), to: String(localized: "\(night.to) à \(SteelBodyWords.clock(Double(night.peak) * 10))")
                )
                .padding(.top, SharpitSpacing.xs)
            }
        }
    }
}

/// A part whose title is followed by what it shows, to be changed.
struct SteelPast<Content: View>: View {
    let word: String
    let choices: [SteelChoice]
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelBeside {
                SteelHead(title: String(localized: "Dans le temps"))
                GlassMenu(word, size: 14, choices: choices)
            }
            content
        }
        .padding(.top, SharpitSpacing.xl)
    }
}
