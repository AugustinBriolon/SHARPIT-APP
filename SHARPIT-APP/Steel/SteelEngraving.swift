import SwiftUI

/// What a laser can cut in the steel.
enum SteelMark: Hashable {
    case symbol(String)
    /// Two letters, where the thing is known by them.
    case letters(String)
    case drawing(ImageResource)
}

/// A mark cut in the steel by a laser. Bare metal while it is off or simply opens a page; once on,
/// done, or naming a sport, its own colour lies at the bottom and barely warms the steel around it.
/// The beam crosses it once when it lights up.
struct SteelEngraving: View {
    let mark: SteelMark
    var ink: SteelInk = .copper
    var isLit = false
    var size: CGFloat = 28

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LaserCut(
            mark: mark, ink: ink.color, isDark: colorScheme == .dark, size: size,
            isStill: reduceMotion, burn: isLit ? 1 : 0
        )
        .animation(.easeInOut(duration: isLit ? 0.62 : 0.3), value: isLit)
        .accessibilityHidden(true)
    }
}

private struct LaserCut: View, Animatable {
    let mark: SteelMark
    let ink: Color
    let isDark: Bool
    let size: CGFloat
    let isStill: Bool
    /// How much of the mark the beam has coloured, from 0 to 1.
    var burn: Double

    var animatableData: Double {
        get { burn }
        set { burn = newValue }
    }

    private var isBurning: Bool { burn > 0.01 && burn < 0.99 && !isStill }

    var body: some View {
        ZStack {
            warmth
            lips
            floor
            colour.mask { reach }
            LaserPasses().fill(.white.opacity(isDark ? 0.1 : 0.15)).mask { cut(.black) }
            if isBurning { beam }
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private func cut(_ style: some ShapeStyle) -> some View {
        switch mark {
        case .symbol(let name):
            Image(systemName: name).font(.system(size: size * 0.72, weight: .semibold)).foregroundStyle(style)
        case .letters(let text):
            Text(verbatim: text).font(.custom(SteelType.family, fixedSize: size * 0.66).weight(.semibold)).tracking(-0.6).fixedSize().foregroundStyle(style)
        case .drawing(let image):
            Image(image).renderingMode(.template).resizable().scaledToFit().foregroundStyle(style)
        }
    }

    /// The warmth a lit cut leaves on the steel.
    @ViewBuilder
    private var warmth: some View {
        if burn > 0 {
            cut(ink)
                .blur(radius: size * 0.24)
                .opacity(burn * (isDark ? 0.36 : 0.24))
                .blendMode(isDark ? .plusLighter : .multiply)
        }
    }

    /// Light on a shallow cut: a bright lower lip, a dark upper one.
    @ViewBuilder
    private var lips: some View {
        cut(.white).opacity(isDark ? 0.4 : 0.95).offset(y: 0.9)
        cut(.black).opacity(isDark ? 0.7 : 0.3).offset(y: -0.7)
    }

    private var floor: some View {
        cut(LinearGradient(
            colors: isDark ? [Color(steel: 0x474E56), Color(steel: 0x757D86)] : [Color(steel: 0x5C636B), Color(steel: 0x8D959C)],
            startPoint: .top, endPoint: .bottom
        ))
    }

    private var colour: some View {
        ZStack {
            cut(ink).opacity(isDark ? 0.94 : 0.88)
            cut(LinearGradient(
                colors: [.black.opacity(isDark ? 0.42 : 0.3), .clear, .white.opacity(0.16)],
                startPoint: .top, endPoint: .bottom
            ))
        }
    }

    @ViewBuilder
    private var reach: some View {
        if isStill {
            Rectangle().opacity(burn)
        } else {
            Rectangle().scaleEffect(x: burn, anchor: .leading).padding(-size * 0.2)
        }
    }

    private var beam: some View {
        Capsule()
            .fill(LinearGradient(
                colors: [.clear, .white, Color(steel: 0xFFD9A0), .white, .clear], startPoint: .top, endPoint: .bottom
            ))
            .frame(width: 1.8, height: size * 1.05)
            .shadow(color: Color(steel: 0xFFB45A), radius: 4)
            .offset(x: size * (burn - 0.5) * 1.2)
            .opacity(sin(.pi * burn))
    }
}

/// The lines the beam leaves at the bottom of a cut.
private struct LaserPasses: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        Path { path in
            for y in stride(from: rect.minY, to: rect.maxY, by: 1.35) {
                path.addRect(CGRect(x: rect.minX, y: y, width: rect.width, height: 0.45))
            }
        }
    }
}
