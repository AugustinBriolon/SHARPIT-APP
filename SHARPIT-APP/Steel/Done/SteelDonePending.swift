import SwiftUI

/// A session on its way: the page's own places, empty, so that nothing moves once it is read.
struct SteelDonePending: View {
    let barHeight: CGFloat
    @State private var isPale = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().frame(height: SteelDoneHero.height(hasRoute: true, barHeight: barHeight))
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                .padding(.horizontal, -24).padding(.top, -barHeight)
            HStack(spacing: 14) {
                Circle().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 10) {
                    line(190, 20)
                    line(110, 20)
                }
            }
            .padding(.top, 20)
            line(280, 12).padding(.top, 12)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 18) {
                ForEach(0..<9, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 8) {
                        line(62, 18)
                        line(46, 11)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            .padding(.top, 22)
        }
        .foregroundStyle(SharpitColor.tile)
        .opacity(isPale ? 0.55 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(), value: isPale)
        .onAppear { isPale = true }
        .accessibilityElement()
        .accessibilityLabel("Lecture de ta séance")
    }

    private func line(_ width: CGFloat, _ height: CGFloat) -> some View { Capsule().frame(width: width, height: height) }
}

/// How close to the plan it was, on a small ring.
struct SteelScore: View {
    let score: Int

    var body: some View {
        HStack(spacing: 9) {
            Text("Conformité").font(SteelType.note).foregroundStyle(SharpitColor.slate)
            ZStack {
                Circle().stroke(SharpitColor.divider, lineWidth: 4)
                Circle().trim(from: 0, to: Double(score) / 100).stroke(SteelColor.fill, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                Text(verbatim: "\(score)").font(SteelType.fixed(15, weight: .semibold))
            }
            .frame(width: 44, height: 44)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Conformité, \(score) sur 100")
    }
}
