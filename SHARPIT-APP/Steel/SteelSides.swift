import SwiftUI

// A page on a wide screen (docs/adr/0104): the iPhone's own column, then, where there is room, its two halves side by side.

nonisolated enum SteelWidth: Sendable {
    /// Forms, docks and first pages: an iPhone's own width.
    case narrow
    /// One column to read.
    case reading
    /// A page made of `SteelSides`.
    case wide

    func widest(in width: CGFloat) -> CGFloat {
        switch self {
        case .narrow: 440
        case .reading: 640
        case .wide: SteelWidth.hasTwoSides(width) ? 1_180 : 640
        }
    }

    static func margin(in width: CGFloat) -> CGFloat { hasTwoSides(width) ? 40 : 24 }
    /// Below this each half would be narrower than a small iPhone: an iPad in two windows keeps one column.
    static func hasTwoSides(_ width: CGFloat) -> Bool { width >= 800 }
    static let gap: CGFloat = 56
}

/// The page's column, centred. A layout and not a measured state: it is right on the first frame and follows a window being resized.
private struct SteelColumnLayout: Layout {
    let width: SteelWidth

    private func inner(_ whole: CGFloat) -> CGFloat {
        max(0, min(whole, width.widest(in: whole)) - (width == .wide ? SteelWidth.margin(in: whole) : 24) * 2)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let whole = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 440, height: 0)).width
        guard whole.isFinite, let page = subviews.first else { return .zero }
        return CGSize(width: whole, height: page.sizeThatFits(.init(width: inner(whole), height: proposal.height)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let inner = inner(bounds.width)
        subviews.first?.place(at: CGPoint(x: bounds.midX - inner / 2, y: bounds.minY), proposal: .init(width: inner, height: proposal.height))
    }
}

/// The two halves of a page: one under the other on an iPhone, side by side on an iPad. The order read never changes.
struct SteelSides<Leading: View, Trailing: View>: View {
    /// What the second half leaves above itself under the first, taken back once it stands beside it.
    var lift: CGFloat = 0
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        SteelSidesLayout(lift: lift) {
            // Its panels open over what follows.
            VStack(alignment: .leading, spacing: 0) { leading }.frame(maxWidth: .infinity, alignment: .leading).zIndex(1)
            VStack(alignment: .leading, spacing: 0) { trailing }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct SteelSidesLayout: Layout {
    let lift: CGFloat

    /// The column has already taken the page's margins.
    private func isBeside(_ width: CGFloat) -> Bool { SteelWidth.hasTwoSides(width + 80) }

    private func sizes(_ width: CGFloat, _ subviews: Subviews) -> [CGSize] {
        let each = isBeside(width) ? (width - SteelWidth.gap) / 2 : width
        return subviews.map { CGSize(width: each, height: $0.sizeThatFits(.init(width: each, height: nil)).height) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 392, height: 0)).width
        guard width.isFinite, subviews.count == 2 else { return .zero }
        let sizes = sizes(width, subviews)
        return CGSize(width: width, height: isBeside(width) ? max(sizes[0].height, sizes[1].height - lift) : sizes[0].height + sizes[1].height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        guard subviews.count == 2 else { return }
        let sizes = sizes(bounds.width, subviews), isBeside = isBeside(bounds.width)
        // A half with nothing to say leaves the other in the middle.
        let isAlone = isBeside && sizes[1].height <= lift
        subviews[0].place(at: CGPoint(x: isAlone ? bounds.midX - sizes[0].width / 2 : bounds.minX, y: bounds.minY), proposal: .init(sizes[0]))
        subviews[1].place(
            at: isBeside ? CGPoint(x: bounds.maxX - sizes[1].width, y: bounds.minY - lift) : CGPoint(x: bounds.minX, y: bounds.minY + sizes[0].height), proposal: .init(sizes[1])
        )
    }
}

extension View {
    /// The page's column, centred on an iPad.
    func steelColumn(_ width: SteelWidth = .narrow) -> some View {
        SteelColumnLayout(width: width) { frame(maxWidth: .infinity, alignment: .leading) }
    }
}
