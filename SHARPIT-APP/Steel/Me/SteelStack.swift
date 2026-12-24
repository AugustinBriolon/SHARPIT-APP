import SwiftUI

/// Small round signs laid over one another, in place of a count: which ones, at a glance.
struct SteelStack<Sign: View>: View {
    let ids: [String]
    var most = 4
    var side: CGFloat = 30
    @ViewBuilder let sign: (String) -> Sign

    var body: some View {
        HStack(spacing: -side * 0.3) {
            ForEach(Array(ids.prefix(most).enumerated()), id: \.element) { place, id in
                sign(id).frame(width: side, height: side).background(SharpitColor.card, in: .circle).clipShape(.circle)
                    .padding(2).background(SharpitColor.card, in: .circle)
                    .zIndex(Double(-place))
            }
            if ids.count > most {
                Text(verbatim: "+\(ids.count - most)").font(SteelType.fixed(12, weight: .semibold)).foregroundStyle(SharpitColor.slate)
                    .frame(width: side, height: side).background(SharpitColor.tile, in: .circle).padding(2).background(SharpitColor.card, in: .circle).zIndex(-9)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A sport's sign on its own hue.
struct SteelSportSign: View {
    let sport: String

    var body: some View {
        Image(systemName: SteelSports.symbol(sport)).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(SteelSports.ink(sport).color)
    }
}

/// A piece of equipment, on its sport's hue.
struct SteelToolSign: View {
    /// « bike_home_trainer »: the sport comes first.
    let id: String

    var body: some View {
        ZStack {
            Image("Tools/\(id)-cut").renderingMode(.template).resizable().scaledToFit()
            Image("Tools/\(id)-accent").renderingMode(.template).resizable().scaledToFit()
        }
        .foregroundStyle(.white).padding(5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SteelSports.ink(id.split(separator: "_").first.map(String.init) ?? "").color)
    }
}

/// Seven days, the ones kept for training filled.
struct SteelWeekDots: View {
    /// Monday first.
    let isFree: [Bool]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(isFree.indices, id: \.self) { day in
                Circle().fill(isFree[day] ? SteelInk.azure.color : SharpitColor.divider).frame(width: 10, height: 10)
            }
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}
