import SwiftUI

/// What was touched grows into its page: each piece the two share leaves its place on the row and lands
/// at its place on the page, and folds back into it on closing. Only what is drawn the same on both
/// flies: a word that became a button, or bold, or shorter, jumped as it landed.
@Observable
final class SteelFlight {
    enum Place: Hashable { case day, week }
    enum Part: Hashable { case when, sign, name, line, map }

    /// Where a piece stood, and the size of its type.
    struct Home: Equatable {
        var frame: CGRect
        var size: CGFloat
    }

    private struct Seat: Hashable {
        var place: Place
        var id: String
        var part: Part
    }

    /// 0 on the row, 1 on the page.
    private(set) var progress = 0.0
    /// What stays under the page: gone before the pieces have left it, back as they land.
    private(set) var ground = 1.0
    /// What only the page holds, faded in once the pieces are on their way.
    private(set) var words = 0.0
    private(set) var homes: [Part: Home] = [:]

    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored private var seats: [Seat: Home] = [:]
    private var source: (place: Place, id: String)?
    /// The pieces the page has taken: their row no longer shows them, or they would be seen twice.
    private var taken: Set<Part> = []

    func note(_ frame: CGRect, size: CGFloat, of part: Part, id: String, in place: Place) {
        seats[Seat(place: place, id: id, part: part)] = Home(frame: frame, size: size)
    }

    func hasTaken(_ part: Part, of id: String, in place: Place) -> Bool {
        taken.contains(part) && source?.id == id && source?.place == place
    }

    /// Called as the page comes on screen, over the row it leaves, with the pieces it takes from it.
    func open(from place: Place, id: String, taking parts: Set<Part>) {
        source = (place, id)
        find()
        // A piece with nowhere to leave from is not taken: its row would show a hole.
        taken = parts.intersection(homes.keys)
        guard !reduceMotion else {
            progress = 1
            withAnimation(.easeOut(duration: 0.25)) { (words, ground) = (1, 0) }
            return
        }
        Task {
            // One frame to lay the page on its row before it leaves.
            try? await Task.sleep(for: .milliseconds(20))
            withAnimation(.spring(duration: 0.4, bounce: 0)) { progress = 1 }
            withAnimation(.easeOut(duration: 0.14)) { ground = 0 }
            withAnimation(.easeOut(duration: 0.22).delay(0.14)) { words = 1 }
        }
    }

    /// The row may have moved while its page was open: it is looked for again.
    func close(then gone: @escaping () -> Void) {
        find()
        withAnimation(.easeOut(duration: reduceMotion ? 0.25 : 0.12)) { words = 0 }
        withAnimation(.easeOut(duration: 0.2).delay(reduceMotion ? 0 : 0.12)) { ground = 1 }
        withAnimation(reduceMotion ? .easeOut(duration: 0.25) : .spring(duration: 0.36, bounce: 0)) {
            progress = reduceMotion ? 0.999 : 0
        } completion: {
            (self.progress, self.taken) = (0, [])
            gone()
        }
    }

    /// A page opened from another page, not from a row: its pieces are already in place.
    func stay() {
        (homes, taken) = ([:], [])
        (progress, words, ground) = (1, 1, 0)
    }

    private func find() {
        guard let source else { return homes = [:] }
        homes = seats.reduce(into: [:]) { found, seat in
            // A row scrolled away has nowhere to be flown to.
            guard seat.key.place == source.place, seat.key.id == source.id, seat.value.frame.maxY > 0 else { return }
            // A name over two lines does not break where the page breaks it: it fades instead.
            guard seat.key.part != .name || seat.value.frame.height < seat.value.size * 1.9 else { return }
            found[seat.key.part] = seat.value
        }
    }
}

extension View {
    /// Says where this piece of a row stands, for the page that will grow out of it.
    func steelHome(_ part: SteelFlight.Part, of id: String, in place: SteelFlight.Place, size: CGFloat = 1) -> some View {
        modifier(SteelHome(part: part, id: id, place: place, size: size))
    }

    /// Lands here from its home. `edge` is the point kept in line on the way: 0 leading, 1 trailing.
    func steelLands(_ part: SteelFlight.Part, size: CGFloat = 1, edge: CGFloat = 0) -> some View {
        modifier(SteelLanding(part: part, size: size, edge: edge))
    }
}

extension View {
    /// Pulled down past its top, a page folds back into its row. Only a pull that began at the top does:
    /// a page flicked back up from its foot is being read, not left.
    func steelPullsClosed(_ isAllowed: Bool = true, close: @escaping () -> Void) -> some View {
        modifier(SteelPull(isAllowed: isAllowed, close: close))
    }
}

private struct SteelPull: ViewModifier {
    let isAllowed: Bool
    let close: () -> Void
    @State private var past: CGFloat = 0
    @State private var beganAtTop = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { -($0.contentOffset.y + $0.contentInsets.top) } action: { _, now in past = now }
            .onScrollPhaseChange { was, now in
                if now == .interacting { beganAtTop = past > -4 }
                if was == .interacting, now != .interacting, beganAtTop, past > 70, isAllowed { close() }
            }
    }
}

private struct SteelHome: ViewModifier {
    let part: SteelFlight.Part
    let id: String
    let place: SteelFlight.Place
    let size: CGFloat
    @Environment(SteelFlight.self) private var flight: SteelFlight?

    func body(content: Content) -> some View {
        let isTaken = flight?.hasTaken(part, of: id, in: place) == true
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            flight?.note(frame, size: size, of: part, id: id, in: place)
        }
        .opacity(isTaken ? 0 : 1)
        // Gone at once: caught in the page's own animation, it would fade beside its double.
        .animation(nil, value: isTaken)
    }
}

private struct SteelLanding: ViewModifier {
    let part: SteelFlight.Part
    let size: CGFloat
    let edge: CGFloat
    @Environment(SteelFlight.self) private var flight: SteelFlight?

    func body(content: Content) -> some View {
        let home = flight?.homes[part]
        content
            .modifier(SteelPath(home: home, size: size, edge: edge, progress: flight?.progress ?? 1))
            .opacity(home == nil ? flight?.words ?? 1 : 1)
    }
}

private struct SteelPath: ViewModifier, Animatable {
    let home: SteelFlight.Home?
    let size: CGFloat
    let edge: CGFloat
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let away = home == nil ? 0 : 1 - progress
        let from = home?.frame ?? .zero
        let shrunk = (home?.size ?? size) / size
        return content.visualEffect { [edge] content, proxy in
            let here = proxy.frame(in: .global)
            let across = from.minX + from.width * edge - here.midX - (edge - 0.5) * here.width * shrunk
            return content
                .scaleEffect(1 + (shrunk - 1) * away)
                .offset(x: across * away, y: (from.midY - here.midY) * away)
        }
    }
}

/// One shape all the way, from the row's own frame to the page's full width.
struct SteelGrowth: ViewModifier, Animatable {
    let home: CGRect?
    /// Its place on the page.
    let full: CGRect
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let from = home ?? full
        let away = home == nil ? 0 : 1 - progress
        let size = CGSize(
            width: max(8, full.width + (from.width - full.width) * away),
            height: max(4, full.height + (from.height - full.height) * away)
        )
        return content
            .frame(width: size.width, height: size.height)
            // From the page's own place, not from a `visualEffect`: resized at each frame, it was moved a
            // second time by the same animation and ran ahead of the title.
            .offset(x: (from.minX - full.minX) * away, y: (from.minY - full.minY) * away)
    }
}
