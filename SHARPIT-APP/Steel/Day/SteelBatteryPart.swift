import SwiftUI

/// The battery through a day, ten minutes by ten minutes from midnight; empty when there is none.
nonisolated struct SteelBattery: Equatable, Sendable {
    var slots: [Int?] = []
    /// The watch's own measure, « Body Battery » by its name; else computed by SHARPIT from the heart.
    var isMeasured = true

    var levels: [Int] { slots.compactMap(\.self) }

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
                if let factor, let now = battery.levels.last {
                    SteelHead(title: battery.isMeasured ? String(localized: "Body Battery") : String(localized: "Énergie"), trailing: String(localized: "\(now) sur 100"))
                    SteelLane(factor: factor, ink: .moss, height: 110).padding(.top, 12)
                    if !battery.isMeasured { Text("Calculée d’après ton cœur et ta nuit").font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, 6) }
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
            }
            .accessibilityElement(children: .combine)
        }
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
                stress.map { Figure(symbol: "waveform.path.ecg", ink: .plum, value: "\(Int($0.rounded()))", name: String(localized: "stress sur 100")) },
            ].compactMap(\.self)
        }
    }
}
