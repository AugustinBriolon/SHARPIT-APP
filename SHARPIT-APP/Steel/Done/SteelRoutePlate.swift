import SwiftUI

/// How the lines of a session go from one measure to the next: both are drawn, blended by one number.
struct SteelMorph: Equatable {
    var from: SteelMeasure?
    var to: SteelMeasure?

    func hue(_ index: Int, _ blend: Double, _ hues: KeyPath<SteelMeasure.Hues, [Color]>) -> Color {
        let start = from?.hues[keyPath: hues] ?? []
        let end = to?.hues[keyPath: hues] ?? []
        guard end.indices.contains(index) else { return start.indices.contains(index) ? start[index] : Color(steel: 0x8E949A) }
        guard blend < 1, start.indices.contains(index) else { return end[index] }
        return blend <= 0 ? start[index] : start[index].mix(with: end[index], by: blend)
    }

    func rise(_ index: Int, _ blend: Double) -> Double {
        let end = to?.rise ?? []
        guard end.indices.contains(index) else { return 0 }
        guard let start = from?.rise, blend < 1, start.indices.contains(index) else { return end[index] }
        return start[index] + (end[index] - start[index]) * blend
    }
}

/// The engraved plate with the route milled in it, from the day's size to the page's.
struct SteelRoutePlate: View, Animatable {
    let ground: SteelGround?
    let morph: SteelMorph
    /// 0 on the day, 1 on the session's page.
    var grown: Double
    var blend: Double
    /// Where the finger, or the replay, stands along the route; nil rests at its end.
    var finger: Double?
    var size: CGSize?
    let label: String
    @Environment(\.colorScheme) private var colorScheme

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(grown, blend) }
        set {
            grown = newValue.first
            blend = newValue.second
        }
    }

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        let day = SteelGround.daySize
        let page = size ?? SteelGround.pageSize
        let height: CGFloat = size?.height ?? day.height + (page.height - day.height) * grown
        let scale: CGFloat = ground.map { pow($0.zoom, CGFloat(grown - 1)) } ?? 1
        Color.clear
        .frame(maxWidth: .infinity)
        .frame(height: height)
        // Over the frame, never in it: the streets are wider than the plate.
        .overlay { if let ground { streets(ground).scaleEffect(scale).transition(.opacity) } }
        .background(.black.opacity(isDark ? 0.20 : 0.035))
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(rim, lineWidth: 1.4)
        }
        .overlay {
            if let ground { route(ground, scale: scale).transition(.opacity) }
        }
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    private var rim: LinearGradient {
        let colors: [Color] = isDark ? [.black.opacity(0.9), .white.opacity(0.20)] : [.black.opacity(0.34), .white]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    private func route(_ ground: SteelGround, scale: CGFloat) -> some View {
        Canvas { context, size in
            let way = ground.way.map { point in
                CGPoint(x: size.width / 2 + point.x * scale, y: size.height / 2 + point.y * scale)
            }
            mill(way, in: context, size: size)
        }
        .allowsHitTesting(false)
    }

    /// A cut takes the light on its lower lip.
    private func streets(_ ground: SteelGround) -> some View {
        ZStack {
            if let picture = ground.cut {
                let cut = Image(decorative: picture, scale: 1).resizable()
                Color.white.opacity(isDark ? 0.22 : 0.9).mask(cut).offset(x: 0.5, y: 0.9)
                Color.black.opacity(isDark ? 0.72 : 0.27).mask(cut)
            }
        }
        .frame(width: ground.size.width, height: ground.size.height)
    }

    private func mill(_ way: [CGPoint], in context: GraphicsContext, size: CGSize) {
        guard let end = way.last else { return }
        var track = Path()
        track.addLines(way)
        func pen(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
        var shadow = context
        shadow.addFilter(.blur(radius: 5))
        shadow.stroke(track.offsetBy(dx: 0, dy: 5), with: .color(.black.opacity(isDark ? 0.8 : 0.32)), style: pen(6))
        context.stroke(track.offsetBy(dx: -0.5, dy: -0.8), with: .color(.white.opacity(0.95)), style: pen(6.1))
        context.stroke(track.offsetBy(dx: 0.5, dy: 0.8), with: .color(Color(steel: 0x5F656B)), style: pen(6.1))
        context.stroke(track, with: .linearGradient(
            Gradient(colors: [0xD9DDE1, 0x8E949A, 0xC9CED3, 0x7A8087, 0xB7BCC2].map { Color(steel: $0) }),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)
        ), style: pen(5.4))
        context.stroke(track, with: .color(.black.opacity(0.7)), style: pen(3.4))
        for index in way.indices.dropLast() {
            var piece = Path()
            piece.move(to: way[index])
            piece.addLine(to: way[index + 1])
            context.stroke(piece, with: .color(morph.hue(index, blend, \.metal)), style: pen(2.7))
        }
        let stand = finger.map { way[min(way.count - 1, max(0, Int($0 * Double(way.count - 1))))] } ?? end
        SteelBead.draw(at: stand, radius: finger == nil ? 6 : 8, in: context)
    }
}

/// The white bead that stands where the finger is.
enum SteelBead {
    static func draw(at point: CGPoint, radius: CGFloat, in context: GraphicsContext) {
        func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius)) }
        context.fill(disc(radius), with: .color(.black.opacity(0.6)))
        context.fill(disc(radius - 1.4), with: .color(.white))
    }
}

/// The line of a session, over what it is compared to.
struct SteelTrace: View, Animatable {
    struct Ghost: Equatable {
        /// What was asked, or done the last time, from 0 to 1.
        var rise: [Double]
        /// Its own warmth; empty when it is another session, drawn in plain steel.
        var heat: [Double] = []
        /// How far it runs along the axis.
        var share: Double
    }

    let morph: SteelMorph
    var grown: Double
    var blend: Double
    /// How far the session runs along the axis: less than what was asked, it stops short.
    var share: Double
    var ghost: Ghost?
    var presence: Double
    var finger: Double?
    var tall: CGFloat = Self.large
    @Environment(\.colorScheme) private var colorScheme

    /// Room over the line for what is said on it.
    static let head: CGFloat = 22
    static let small: CGFloat = 62
    static let large: CGFloat = 112

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { .init(grown, .init(blend, .init(presence, share))) }
        set {
            grown = newValue.first
            blend = newValue.second.first
            presence = newValue.second.second.first
            share = newValue.second.second.second
        }
    }

    var body: some View {
        let tall = Self.small + (tall - Self.small) * grown
        Canvas { context, size in
            let isDark = colorScheme == .dark
            let field = CGRect(x: 0, y: Self.head, width: size.width, height: tall)
            if let ghost, presence > 0.01 { draw(ghost, in: field, context: context, isDark: isDark) }
            guard let to = morph.to, to.isDrawn else { return }
            let last = to.rise.count - 1
            let points = (0...last).map { index in
                CGPoint(x: 2 + (size.width * (1 + (share - 1) * grown) - 4) * Double(index) / Double(last), y: field.maxY - tall * morph.rise(index, blend))
            }
            // Alone, the line keeps a veil of its own warmth under it.
            if grown > 0.01, presence < 0.99, !to.hues.light.isEmpty {
                veil(under: points, hues: isDark ? to.hues.dark : to.hues.light, floor: field.maxY, strength: grown * (1 - presence), in: context)
            }
            for index in 0..<last {
                var piece = Path()
                piece.move(to: points[index])
                piece.addLine(to: points[index + 1])
                context.stroke(
                    piece, with: .color(morph.hue(index, blend, isDark ? \.dark : \.light)),
                    style: StrokeStyle(lineWidth: 2.7, lineCap: .round, lineJoin: .round)
                )
            }
            if finger == nil {
                say(morph.from, with: 1 - blend, over: points, in: context)
                say(to, with: blend, over: points, in: context)
            }
            if let finger {
                let at = points[min(last, max(0, Int(finger * Double(last))))]
                var needle = Path()
                needle.move(to: CGPoint(x: at.x, y: field.minY - 8))
                needle.addLine(to: CGPoint(x: at.x, y: field.maxY))
                context.stroke(needle, with: .color(.primary.opacity(0.5)), lineWidth: 1)
                SteelBead.draw(at: at, radius: 8, in: context)
            }
        }
        .frame(height: tall + Self.head)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func veil(under points: [CGPoint], hues: [Color], floor: CGFloat, strength: Double, in context: GraphicsContext) {
        guard let first = points.first, let last = points.last else { return }
        var shape = Path()
        shape.addLines([CGPoint(x: first.x, y: floor)] + points + [CGPoint(x: last.x, y: floor)])
        let warm = stride(from: 0, to: hues.count, by: 8).map { hues[$0].opacity(0.24) }
        let top = points.map(\.y).min() ?? 0
        context.drawLayer { layer in
            layer.opacity = strength
            layer.clipToLayer { mask in
                mask.fill(Path(CGRect(x: 0, y: top, width: last.x, height: floor - top)), with: .linearGradient(
                    Gradient(colors: [.black, .clear]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: floor)
                ))
            }
            layer.fill(shape, with: .linearGradient(Gradient(colors: warm), startPoint: first, endPoint: CGPoint(x: last.x, y: first.y)))
        }
    }

    /// What each kilometre was done at, over its step.
    private func say(_ measure: SteelMeasure?, with presence: Double, over points: [CGPoint], in context: GraphicsContext) {
        guard let measure, grown > 0.9, presence > 0.3 else { return }
        for split in measure.splits {
            let point = points[min(points.count - 1, Int(split.share * Double(points.count - 1)))]
            context.draw(
                Text(split.pace).font(.custom(SteelType.family, fixedSize: 13).weight(.medium)).foregroundStyle(.primary.opacity((presence - 0.3) / 0.7)),
                at: CGPoint(x: point.x, y: point.y - 13)
            )
        }
    }

    /// Filled downwards, fading: the session itself keeps the only line.
    private func draw(_ ghost: Ghost, in field: CGRect, context: GraphicsContext, isDark: Bool) {
        let last = ghost.rise.count - 1
        guard last > 0 else { return }
        let width = field.width * ghost.share
        var shape = Path()
        shape.move(to: CGPoint(x: 0, y: field.maxY))
        for (index, rise) in ghost.rise.enumerated() {
            shape.addLine(to: CGPoint(x: width * Double(index) / Double(last), y: field.maxY - field.height * rise))
        }
        shape.addLine(to: CGPoint(x: width, y: field.maxY))
        shape.closeSubpath()
        let warm = ghost.heat.isEmpty
            ? [Color(steelLight: 0x59626B, dark: 0xAEB6BE).opacity(0.42), Color(steelLight: 0x59626B, dark: 0xAEB6BE).opacity(0.42)]
            : ghost.heat.map { SteelColor.line($0, isDark: isDark).opacity(0.34) }
        context.drawLayer { layer in
            layer.opacity = presence
            layer.clipToLayer { mask in
                mask.fill(Path(field.insetBy(dx: 0, dy: -4)), with: .linearGradient(
                    Gradient(colors: [.black, .black.opacity(0.1)]), startPoint: CGPoint(x: 0, y: field.minY), endPoint: CGPoint(x: 0, y: field.maxY)
                ))
            }
            layer.fill(shape, with: .linearGradient(Gradient(colors: warm), startPoint: field.origin, endPoint: CGPoint(x: width, y: field.minY)))
        }
    }
}

/// The line alone, small: a session remembered.
struct SteelRanLine: View {
    let measure: SteelMeasure
    /// One tint for the whole line, when it stands for what it measures rather than for an effort.
    var ink: SteelInk?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let last = measure.rise.count - 1
            let hues = ink.map { Array(repeating: $0.color, count: last + 1) } ?? (colorScheme == .dark ? measure.hues.dark : measure.hues.light)
            guard last > 0, hues.count > last else { return }
            func point(_ index: Int) -> CGPoint {
                CGPoint(x: 2 + (size.width - 4) * Double(index) / Double(last), y: size.height - 2 - (size.height - 4) * measure.rise[index])
            }
            for index in 0..<last {
                var piece = Path()
                piece.move(to: point(index))
                piece.addLine(to: point(index + 1))
                context.stroke(piece, with: .color(hues[index]), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
