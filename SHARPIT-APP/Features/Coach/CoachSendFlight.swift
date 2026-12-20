import SwiftUI

/// A question sent travels from the box to its place in the thread, as Messages' does: the words
/// leave the field and become the ink bubble, the photo leaves its thumbnail and grows into the
/// bubble's picture (the athlete's call, 2026-12-20). The real bubble is hidden until the copy
/// lands on it; the copy follows the bubble while the thread scrolls the question up, so it lands
/// where the bubble is, not where it was.
@MainActor @Observable
final class CoachSendFlight {
    /// One thing that flies: where it left, and where its bubble is now (nil until laid out).
    struct Leg: Equatable {
        var from: CGRect
        var to: CGRect?
    }

    private(set) var text = ""
    /// The words came from the field; a photo sent alone has its question appear, not fly.
    private(set) var wordsFly = false
    private(set) var photo: UIImage?
    private(set) var textLeg: Leg?
    private(set) var photoLeg: Leg?
    /// The question in the thread this flight lands on.
    private(set) var messageId: String?
    /// 0 at the box, 1 on the bubble; animated once every leg knows where it lands.
    var progress: CGFloat = 0
    private(set) var isFlying = false

    var isActive: Bool { textLeg != nil }

    /// Ready to go: launched, the question in the thread, and every leg's bubble laid out.
    var isReady: Bool {
        guard messageId != nil, let textLeg, textLeg.to != nil else { return false }
        return photoLeg.map { $0.to != nil } ?? true
    }

    /// The words and the photo as they are in the box, at the tap that sends them.
    func launch(text: String, wordsFrom field: CGRect, photo: UIImage?, photoFrom thumbnail: CGRect?) {
        self.text = text
        wordsFly = !text.isEmpty
        self.photo = photo
        textLeg = Leg(from: Self.bubbleOrigin(forTextAt: field))
        photoLeg = photo.flatMap { _ in thumbnail.map { Leg(from: $0) } }
        messageId = nil
        progress = 0
        isFlying = false
    }

    /// The question has entered the thread: this is the bubble the flight lands on.
    func attach(to id: String) {
        guard isActive, messageId == nil else { return }
        messageId = id
    }

    /// Hides the bubble and its photo while their copies fly.
    func hides(_ id: String) -> Bool { isActive && messageId == id }

    func bubbleLaidOut(_ frame: CGRect, for id: String) {
        guard hides(id), var leg = textLeg else { return }
        leg.to = frame
        textLeg = leg
        if !wordsFly {
            // Nothing left the field: the question appears where it stands.
            textLeg?.from = frame
        }
    }

    func photoLaidOut(_ frame: CGRect, for id: String) {
        guard hides(id), var leg = photoLeg else { return }
        leg.to = frame
        photoLeg = leg
    }

    func markFlying() { isFlying = true }

    /// Landed, or given up: the real bubble shows again.
    func finish() {
        text = ""
        wordsFly = false
        photo = nil
        textLeg = nil
        photoLeg = nil
        messageId = nil
        progress = 0
        isFlying = false
    }

    /// The bubble's own padding around its words (`CoachMessageRow`): the copy starts so that its
    /// words sit exactly on the field's.
    static let bubblePadding = CGSize(width: 15, height: 11)

    static func bubbleOrigin(forTextAt field: CGRect) -> CGRect {
        CGRect(
            x: field.minX - bubblePadding.width,
            y: field.minY - bubblePadding.height,
            width: field.width,
            height: field.height
        )
    }

    /// Where a leg is at `progress`: the origin travels; the size is the bubble's from the start,
    /// the words being laid out as the bubble lays them.
    static func frame(of leg: Leg, at progress: CGFloat, keepsSize: Bool) -> CGRect {
        guard let to = leg.to else { return leg.from }
        let from = keepsSize ? CGRect(origin: leg.from.origin, size: to.size) : leg.from
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * progress }
        return CGRect(
            x: mix(from.minX, to.minX),
            y: mix(from.minY, to.minY),
            width: mix(from.width, to.width),
            height: mix(from.height, to.height)
        )
    }
}

/// The copies in flight, over the whole screen, untouchable.
struct CoachSendFlightLayer: View {
    let flight: CoachSendFlight
    static let space = "coachFlight"

    var body: some View {
        ZStack(alignment: .topLeading) {
            if flight.isActive {
                if let leg = flight.photoLeg, let photo = flight.photo {
                    Color.clear.modifier(CoachFlyingPhoto(progress: flight.progress, leg: leg, image: photo))
                }
                if let leg = flight.textLeg {
                    Color.clear.modifier(CoachFlyingBubble(
                        progress: flight.progress,
                        leg: leg,
                        text: flight.text,
                        fromField: flight.wordsFly
                    ))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .onChange(of: flight.isReady) { _, ready in
            guard ready, !flight.isFlying else { return }
            flight.markFlying()
            withAnimation(SharpitMotion.gated(.spring(response: 0.42, dampingFraction: 0.86))) {
                flight.progress = 1
            } completion: {
                flight.finish()
            }
        }
        // A question that never reaches the thread (refused, put back in the box) lets go.
        .task(id: flight.isActive) {
            guard flight.isActive else { return }
            try? await Task.sleep(for: .seconds(2))
            if !flight.isFlying { flight.finish() }
        }
    }
}

/// The question's bubble on its way: the words in the field's ink become the bubble's light
/// words as the ink fills behind them.
private struct CoachFlyingBubble: ViewModifier, Animatable {
    var progress: CGFloat
    let leg: CoachSendFlight.Leg
    let text: String
    let fromField: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let frame = CoachSendFlight.frame(of: leg, at: progress, keepsSize: true)
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: 6, topTrailingRadius: 20,
            style: .continuous
        )
        // A field's words read ink on the box; a bubble's read light on ink. They cross over the
        // first half of the way, the ink arriving with them.
        let ink = fromField ? min(progress * 2, 1) : 1
        return content.overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                shape.fill(SharpitColor.inkSurface).opacity(ink)
                words.foregroundStyle(SharpitColor.foreground).opacity(1 - ink)
                words.foregroundStyle(SharpitColor.inkSurfaceForeground).opacity(ink)
            }
            .frame(width: frame.width, height: frame.height, alignment: .topLeading)
            .opacity(fromField ? 1 : progress)
            .offset(x: frame.minX, y: frame.minY)
        }
    }

    private var words: some View {
        Text(text)
            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
            .lineSpacing(3)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, CoachSendFlight.bubblePadding.width)
            .padding(.vertical, CoachSendFlight.bubblePadding.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The photo on its way: the box's thumbnail grows into the bubble's picture.
private struct CoachFlyingPhoto: ViewModifier, Animatable {
    var progress: CGFloat
    let leg: CoachSendFlight.Leg
    let image: UIImage

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let frame = CoachSendFlight.frame(of: leg, at: progress, keepsSize: false)
        let corner = min(frame.width, frame.height) * 0.22
        return content.overlay(alignment: .topLeading) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: frame.width, height: frame.height)
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .offset(x: frame.minX, y: frame.minY)
        }
    }
}
