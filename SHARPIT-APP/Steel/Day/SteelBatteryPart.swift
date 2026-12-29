import SwiftUI

/// The battery through a day, ten minutes by ten minutes from midnight; empty when there is none.
nonisolated struct SteelBattery: Equatable, Sendable {
    var slots: [Int?] = []
    /// The watch's own measure, « Body Battery » by its name; else computed by SHARPIT from the heart.
    var isMeasured = true

    var levels: [Int] { slots.compactMap(\.self) }

    /// The level held at a moment, or the last one read, and its hour: « 62 », « 14 h 20 ».
    func reading(at place: Int? = nil) -> (level: Int, hour: String)? {
        guard let place = place ?? slots.lastIndex(where: { $0 != nil }), slots.indices.contains(place), let level = slots[place] else { return nil }
        return (level, SteelWords.clock(Double(place) / 6))
    }

    init(slots: [Int?] = [], isMeasured: Bool = true) { (self.slots, self.isMeasured) = (slots, isMeasured) }
    init(_ day: V1DayHeart) { self.init(slots: day.battery ?? [], isMeasured: day.batterySource != "sharpit") }
}

/// The battery and its course, then what goes with it: how high and low it went, or the day's steps and stress.
struct SteelBatteryPart: View {
    enum Figures {
        case ends
        case day(steps: Double?, stress: Double?)
    }

    let battery: SteelBattery
    let figures: Figures

    /// The ten minutes under the finger.
    @State private var finger: Int?
    @State private var glances = 0

    private struct Figure: Identifiable {
        let symbol: String
        let ink: SteelInk
        let value: String
        let name: String
        var id: String { name }
    }

    var body: some View {
        let factor = SteelFactor(day: battery.slots), shown = shownFigures
        if factor != nil || !shown.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if let factor, let now = battery.reading(at: finger) ?? battery.reading() {
                    head(level: now.level, hour: now.hour)
                    SteelLane(factor: factor, ink: .moss, height: 110, read: finger, reading: read, glance: { place in
                        read(place)
                        glances += 1
                    })
                    .padding(.top, 12)
                }
                HStack(alignment: .top, spacing: 12) {
                    ForEach(shown) { figure in
                        HStack(alignment: .center, spacing: 10) {
                            Image(systemName: figure.symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(figure.ink.color).frame(width: 26).accessibilityHidden(true)
                            SteelFact(value: figure.value, name: figure.name)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, factor == nil ? 0 : 18)
                .accessibilityElement(children: .combine)
            }
            // A point touched is read for a moment.
            .task(id: glances) {
                guard glances > 0 else { return }
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { finger = nil }
            }
        }
    }

    /// Its name and whose it is, then the level, large, beside the battery it fills.
    private func head(level: Int, hour: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: battery.isMeasured ? String(localized: "Body Battery") : String(localized: "Énergie"), trailing: hour).monospacedDigit()
            Text(battery.isMeasured ? "Garmin" : String(localized: "Calculée d’après ton cœur et ta nuit")).font(SteelType.caption).foregroundStyle(SharpitColor.slate)
            HStack(spacing: 14) {
                Text(verbatim: "\(level)").font(SteelType.font(52, weight: .semibold, relativeTo: .largeTitle)).tracking(-2).monospacedDigit().contentTransition(.numericText(value: Double(level)))
                SteelCell(level: Double(level) / 100)
            }
            .padding(.top, 2)
        }
        .animation(finger == nil ? SharpitMotion.gated(.snappy(duration: 0.3)) : nil, value: level)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(battery.isMeasured ? "Body Battery, Garmin" : String(localized: "Énergie"))
        .accessibilityValue(String(localized: "\(level) sur 100") + ", " + hour)
    }

    private func read(_ place: Int?) {
        guard place != finger else { return }
        finger = place
        if place != nil { SharpitHaptics.play(.notch(major: false)) }
    }

    private var shownFigures: [Figure] {
        switch figures {
        case .ends:
            guard let high = battery.levels.max(), let low = battery.levels.min() else { return [] }
            return [
                Figure(symbol: "arrow.up", ink: .moss, value: "\(high)", name: String(localized: "au plus haut")),
                Figure(symbol: "arrow.down", ink: .slate, value: "\(low)", name: String(localized: "au plus bas")),
            ]
        case .day(let steps, let stress):
            return [
                steps.map { Figure(symbol: "shoeprints.fill", ink: .azure, value: EffortReadout.steps($0), name: String(localized: "pas")) },
                stress.map { Figure(symbol: "waveform.path.ecg", ink: .plum, value: "\(Int($0.rounded()))", name: String(localized: "stress")) },
            ].compactMap(\.self)
        }
    }
}

/// A battery lying down, filled to its level.
private struct SteelCell: View {
    let level: Double

    var body: some View {
        HStack(spacing: 2.5) {
            GeometryReader { proxy in
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(SteelInk.moss.color)
                    // Nearly empty it still shows, rounded.
                    .frame(width: max(10, proxy.size.width * min(1, max(0, level))))
            }
            .padding(4)
            .background(SharpitColor.divider, in: .rect(cornerRadius: 11, style: .continuous))
            .frame(width: 74, height: 36)
            Capsule().fill(SharpitColor.divider).frame(width: 4, height: 13)
        }
        .accessibilityHidden(true)
    }
}
