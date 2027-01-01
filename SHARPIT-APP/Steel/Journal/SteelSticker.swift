import SwiftUI

// What the journal follows, as stickers (`docs/adr/0127`): cut out of white paper, peeled by a corner, and leaving their hollow
// in the sheet they came from.

/// A thing followed: its picture, or the first letter of what the athlete named themselves.
struct SteelSticker: Identifiable, Equatable {
    enum Face: Hashable { case picture(String), letter(String), morning(SteelMorningAnswers) }

    let id: String
    let name: String
    let face: Face

    init(_ trackable: JournalTrackable) {
        (id, face) = (trackable.id, .picture(trackable.emoji))
        // What a label says in brackets does not fit under a sticker.
        name = trackable.label.components(separatedBy: " (").first ?? trackable.label
    }

    /// How the morning felt: the mood of the day's journal, and the face it was told with.
    init(_ answers: SteelMorningAnswers) { (id, name, face) = (Self.morning, String(localized: "Humeur"), .morning(answers)) }

    static let morning = "metric_mood"

    init(_ own: JournalCustomItem) { (id, name, face) = (own.id, own.label, .letter(own.label.prefix(1).uppercased())) }
}

/// A sticker cut out once: its picture with the paper left around it, and its outline alone.
@MainActor
struct SteelStickerCut {
    let picture: Image
    let outline: Image

    private static var made: [SteelSticker.Face: SteelStickerCut] = [:]
    private static let side: CGFloat = 96
    private static let paper: CGFloat = 4

    static func of(_ face: SteelSticker.Face) -> SteelStickerCut {
        if let known = made[face] { return known }
        let bounds = CGRect(x: 0, y: 0, width: side, height: side), format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque) = (3, false)
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
        let bare = renderer.image { context in
            switch face {
            case .picture(let emoji): write(emoji, font: .systemFont(ofSize: 66), in: bounds)
            case .morning(let answers):
                let drawn = ImageRenderer(content: SteelMorningFace(answers, isCut: false).frame(width: 90, height: 90))
                drawn.scale = 3
                drawn.uiImage?.draw(in: bounds.insetBy(dx: 3, dy: 3))
            case .letter(let letter):
                UIColor(SteelInk.copper.color).setFill()
                context.cgContext.fillEllipse(in: bounds.insetBy(dx: 15, dy: 15))
                write(letter, font: .systemFont(ofSize: 40, weight: .semibold), in: bounds)
            }
        }
        let filled = renderer.image { context in
            bare.draw(in: bounds)
            UIColor.white.setFill()
            context.fill(bounds, blendMode: .sourceIn)
        }
        let outline = renderer.image { _ in
            for step in 0..<24 {
                let turn = Double(step) / 24 * 2 * .pi
                filled.draw(in: bounds.offsetBy(dx: cos(turn) * paper, dy: sin(turn) * paper))
            }
            filled.draw(in: bounds)
        }
        let picture = renderer.image { _ in
            outline.draw(in: bounds)
            bare.draw(in: bounds)
        }
        let cut = SteelStickerCut(picture: Image(uiImage: picture), outline: Image(uiImage: outline))
        made[face] = cut
        return cut
    }

    private static func write(_ text: String, font: UIFont, in bounds: CGRect) {
        let text = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.white]), size = text.size()
        text.draw(at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }
}

/// A sticker whose corner comes up: folded over, it shows the white of its back.
struct SteelStickerView: View, Animatable {
    let face: SteelSticker.Face
    let side: CGFloat
    /// 0 flat, 1 folded nearly whole.
    var peel: Double = 0
    /// 0 stuck to the page, 1 held over it.
    var lift: Double = 0

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(peel, lift) }
        set { (peel, lift) = (newValue.first, newValue.second) }
    }

    /// The fold runs across, from the lower right corner to the upper left one.
    private static let slant = 0.5.squareRoot()
    /// What the corner of the picture leaves empty.
    private static let bare = 0.15

    var body: some View {
        let cut = SteelStickerCut.of(face), peel = min(1, max(0, peel)), lift = max(0, lift)
        Canvas { context, size in
            let box = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
            let isFolded = peel > 0.002, slant = Self.slant, travel = side * 2.squareRoot() * (Self.bare + peel * 0.7)
            let fold = CGPoint(x: box.maxX - slant * travel, y: box.maxY - slant * travel), far = side * 3
            // All that lies up and left of the fold.
            let kept = Path { path in
                path.move(to: CGPoint(x: fold.x + far, y: fold.y - far))
                path.addLine(to: CGPoint(x: fold.x - far, y: fold.y + far))
                path.addLine(to: CGPoint(x: fold.x - 3 * far, y: fold.y - far))
                path.addLine(to: CGPoint(x: fold.x - far, y: fold.y - 3 * far))
                path.closeSubpath()
            }
            var laid = context
            laid.addFilter(.shadow(color: .black.opacity(0.3 - 0.06 * lift), radius: 1.6 + 8 * lift, y: 1.2 + 10 * lift))
            laid.drawLayer { layer in
                if isFolded { layer.clip(to: kept) }
                layer.draw(cut.picture, in: box)
            }
            guard isFolded else { return }
            var flap = context
            flap.addFilter(.shadow(color: .black.opacity(0.34), radius: 2 + 3 * peel, x: -1.5, y: -0.5))
            flap.drawLayer { layer in
                layer.clip(to: kept)
                layer.clipToLayer { mask in
                    // Mirrored across the fold: x and y trade places.
                    mask.concatenate(CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: fold.x + fold.y, ty: fold.x + fold.y))
                    mask.draw(cut.outline, in: box)
                }
                // Bent at the fold, it catches the light just after it.
                layer.fill(Path(CGRect(x: box.minX - far, y: box.minY - far, width: 2 * far + side, height: 2 * far + side)), with: .linearGradient(
                    Gradient(stops: [.init(color: Color(white: 0.7), location: 0), .init(color: .white, location: 0.24), .init(color: Color(white: 0.96), location: 0.55), .init(color: Color(white: 0.84), location: 1)]),
                    startPoint: fold, endPoint: CGPoint(x: fold.x - slant * travel, y: fold.y - slant * travel)
                ))
            }
        }
        // Room for the shadow of a sticker held.
        .frame(width: side * 1.7, height: side * 1.7)
        .padding(-side * 0.35)
        .accessibilityHidden(true)
    }
}

/// What a sticker leaves in its sheet: its own outline, pressed a hair into the page.
struct SteelStickerHollow: View {
    let face: SteelSticker.Face
    let side: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let outline = SteelStickerCut.of(face).outline, isDark = colorScheme == .dark
        Canvas { context, size in
            let box = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side), all = Path(CGRect(origin: .zero, size: size))
            // The lower edge catches the light.
            context.drawLayer { lip in
                lip.opacity = isDark ? 0.16 : 1
                lip.draw(outline, in: box.offsetBy(dx: 0, dy: 1))
                lip.blendMode = .destinationOut
                lip.opacity = 1
                lip.draw(outline, in: box)
            }
            context.drawLayer { floor in
                floor.clipToLayer { $0.draw(outline, in: box) }
                floor.fill(all, with: .color(.black.opacity(isDark ? 0.22 : 0.035)))
                // The upper edge throws its shadow in.
                floor.drawLayer { shade in
                    shade.fill(all, with: .color(.black.opacity(isDark ? 0.6 : 0.2)))
                    shade.blendMode = .destinationOut
                    shade.addFilter(.blur(radius: 1.6))
                    shade.draw(outline, in: box.offsetBy(dx: 0, dy: 2))
                }
            }
        }
        .frame(width: side + 8, height: side + 8)
        .padding(-4)
        .accessibilityHidden(true)
    }
}
