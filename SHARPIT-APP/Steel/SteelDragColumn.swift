import SwiftUI

/// Rows put in order by a handle: the one held follows the finger, the others make room, and a notch is
/// felt at each place passed. Every row has the same height while one is held.
struct SteelDragColumn<Item: Identifiable, Row: View, Below: View>: View where Item.ID == String {
    let items: [Item]
    let rowHeight: CGFloat
    /// Read aloud for the handle; nil on a row that does not move.
    let name: (Item) -> String?
    let move: (_ from: Int, _ to: Int) -> Void
    var lifted: () -> Void = {}
    var dropped: () -> Void = {}
    @ViewBuilder let row: (Item) -> Row
    @ViewBuilder let below: (Item) -> Below

    @State private var held: String?
    /// Where the row was taken from, and where it stands now: the list the finger began on is not read
    /// again before it lifts.
    @State private var grabbed = 0
    @State private var seat = 0
    @State private var pull: CGFloat = 0
    @GestureState private var isGripping = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                let isHeld = held == item.id
                HStack(spacing: 8) {
                    row(item)
                    if let name = name(item) { handle(item.id, name, isHeld: isHeld) }
                }
                .padding(.horizontal, 12)
                .background { if isHeld { RoundedRectangle(cornerRadius: SharpitRadius.large, style: .continuous).fill(SharpitColor.tile) } }
                .padding(.horizontal, -12)
                .scaleEffect(isHeld ? 1.03 : 1)
                .offset(y: isHeld ? pull : 0)
                .zIndex(isHeld ? 3 : 0)
                below(item)
            }
        }
        // Let go or taken away by a call, the row lands either way.
        .onChange(of: isGripping) { _, isGripping in if !isGripping { drop() } }
    }

    private func handle(_ id: String, _ name: String, isHeld: Bool) -> some View {
        Image(systemName: "line.3.horizontal").font(.system(size: 18, weight: .medium)).opacity(isHeld ? 1 : 0.45)
            .frame(width: 44, height: rowHeight).contentShape(.rect)
            // Ahead of the page's own scroll, which would take a finger going down.
            .highPriorityGesture(grip(id))
            .accessibilityLabel("Déplacer \(name)")
            .accessibilityAdjustableAction { shift(id, by: $0 == .increment ? 1 : -1) }
            .padding(.trailing, -10)
    }

    private func drop() {
        guard held != nil else { return }
        withAnimation(.spring(duration: 0.4, bounce: 0.2)) {
            held = nil
            pull = 0
            dropped()
        }
    }

    private func shift(_ id: String, by direction: Int) {
        guard let at = items.firstIndex(where: { $0.id == id }), items.indices.contains(at + direction) else { return }
        withAnimation(.snappy) { move(at, at + direction) }
        dropped()
    }

    private func grip(_ id: String) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isGripping) { _, isGripping, _ in isGripping = true }
            .onChanged { finger in
                if held == nil {
                    guard let at = items.firstIndex(where: { $0.id == id }) else { return }
                    SharpitHaptics.prepare()
                    (grabbed, seat) = (at, at)
                    withAnimation(.snappy(duration: 0.2)) {
                        held = id
                        lifted()
                    }
                }
                let wanted = min(items.count - 1, max(0, grabbed + Int((finger.translation.height / rowHeight).rounded())))
                if wanted != seat {
                    SharpitHaptics.play(.notch(major: false))
                    withAnimation(.snappy(duration: 0.24)) { move(seat, wanted) }
                    seat = wanted
                }
                pull = finger.translation.height - CGFloat(wanted - grabbed) * rowHeight
            }
    }
}
