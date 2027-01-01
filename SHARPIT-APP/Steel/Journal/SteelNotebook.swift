import SwiftUI

// The day as a page of a notebook (`docs/adr/0127`): what was said yes to is stuck on it, and comes off under the finger.

/// Where the stickers of a page lie: as large as their number allows, a little askew.
nonisolated enum SteelStickerLayout {
    struct Laid: Equatable {
        let side: CGFloat
        let centres: [CGPoint]
    }

    /// Alone, a sticker does not fill the page.
    static let most: CGFloat = 92

    /// `put` holds the ones the athlete placed: each keeps its spot and takes the nearest one of the page, so that the others
    /// do not come over it.
    static func laid(_ ids: [String], in size: CGSize, put: [String: CGPoint] = [:]) -> Laid {
        guard !ids.isEmpty else { return Laid(side: most, centres: []) }
        // The rows that leave each sticker the most room.
        func cell(_ columns: Int) -> CGFloat { min(size.width / CGFloat(columns), size.height / CGFloat((ids.count + columns - 1) / columns)) }
        let columns = (1...min(8, ids.count)).max { cell($0) < cell($1) } ?? 1
        let rows = (ids.count + columns - 1) / columns, side = min(most, cell(columns) * 0.94)
        let wide = min(size.width / CGFloat(columns), side * 1.3), high = min(size.height / CGFloat(rows), side * 1.3)
        var free = ids.indices.map { index in
            let row = index / columns, across = min(columns, ids.count - row * columns)
            return CGPoint(x: size.width / 2 + (CGFloat(index % columns) - CGFloat(across - 1) / 2) * wide, y: size.height / 2 + (CGFloat(row) - CGFloat(rows - 1) / 2) * high)
        }
        for id in ids {
            guard let place = put[id], let nearest = free.indices.min(by: { free[$0].distance(to: place) < free[$1].distance(to: place) }) else { continue }
            free.remove(at: nearest)
        }
        return Laid(side: side, centres: ids.map { id in
            if let place = put[id] { return place }
            let spot = free.removeFirst(), stray = side * 0.05
            return CGPoint(x: spot.x + chance(id, 1) * stray, y: spot.y + chance(id, 2) * stray)
        })
    }

    /// Its own slant, always the same.
    static func tilt(_ id: String) -> Double { Double(chance(id, 0)) * 13 }

    /// From -1 to 1, drawn from its name: `hashValue` changes at each launch.
    private static func chance(_ id: String, _ salt: UInt64) -> CGFloat {
        let hash = id.utf8.reduce(14_695_981_039_346_656_037 &+ salt &* 7_919) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        return CGFloat((hash >> 20) % 2_001) / 1_000 - 1
    }
}

nonisolated private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }
}

/// Where the athlete stuck a sticker back by hand, in parts of the page. Kept on this iPhone: it means nothing elsewhere. Its
/// names are answers of the journal: a protected file out of the backups, never the preferences.
@Observable
final class SteelStickerPlaces {
    static let shared: SteelStickerPlaces = {
        let places = SteelStickerPlaces()
        // shortcut: one evening's builds kept them in the preferences; drop this once the athlete's iPhone has run it.
        if let old = UserDefaults.standard.data(forKey: "steel.stickers.places") {
            if places.days.isEmpty { places.days = (try? JSONDecoder().decode([String: [String: [Double]]].self, from: old)) ?? [:] }
            places.save()
            UserDefaults.standard.removeObject(forKey: "steel.stickers.places")
        }
        return places
    }()

    private static let kept = 60

    private var days: [String: [String: [Double]]]
    @ObservationIgnored private let file: URL

    init(file: URL = URL.applicationSupportDirectory.appending(path: "SteelStickerPlaces.json")) {
        self.file = file
        days = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String: [String: [Double]]].self, from: $0) } ?? [:]
    }

    func place(of id: String, on day: String) -> UnitPoint? {
        guard let place = days[day]?[id], place.count == 2 else { return nil }
        return UnitPoint(x: place[0], y: place[1])
    }

    func put(_ id: String, at place: UnitPoint?, on day: String) {
        guard place != nil || days[day]?[id] != nil else { return }
        days[day, default: [:]][id] = place.map { [Double($0.x), Double($0.y)] }
        // The oldest pages go back to being laid on their own.
        for old in days.keys.sorted().dropLast(Self.kept) { days[old] = nil }
        save()
    }

    private func save() {
        // A place lost is laid again on its own: a write that fails is not worth a word.
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(days).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        BackupExclusion.exclude(file)
    }

    func erase() {
        days = [:]
        try? FileManager.default.removeItem(at: file)
    }
}

/// The page, its rings, and the day's stickers. Held a moment, one peels off and follows the finger: let go on the page it
/// sticks there, let go beside it the answer goes with it.
struct SteelNotebook: View {
    let day: String
    let stickers: [SteelSticker]
    /// There is something to stick on it.
    var invites = true
    /// What moves on the page but is not taken off it: let go outside, it comes back.
    var fixed: Set<String> = []
    /// Nil on a page only seen beside the one shown.
    let takeAway: ((String) -> Void)?

    static let page = CGSize(width: 308, height: 320)
    /// The room stickers lie in: under the rings, off the edges.
    private static let room = CGRect(x: 14, y: 30, width: 280, height: 278)

    private struct Held: Equatable {
        let sticker: SteelSticker
        /// From the finger to the middle of the sticker.
        let grip: CGSize
        let side: CGFloat
        let origin: CGPoint
        var centre: CGPoint
        var peel = 0.0
        var lift = 0.0
        var swing = 0.0
        var isOver = true
        var isFalling = false
    }

    @State private var held: Held?
    /// Touched without being held, it only shows that its corner comes up.
    @State private var hinted: String?
    @State private var places = SteelStickerPlaces.shared
    @State private var isOpen = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let laid = laid
        // One that falls is already gone from the day: it is drawn until it has left the screen.
        let shown = stickers + [held?.sticker].compactMap(\.self).filter { !stickers.contains($0) }
        ZStack(alignment: .topLeading) {
            paper
            // Said on the paper itself: under it, the page went up as soon as anything was answered.
            if invites, stickers.isEmpty, held == nil {
                VStack(spacing: SharpitSpacing.xxs) {
                    Text("Ta page est vide.").font(SteelType.fixed(19, weight: .semibold))
                    Text("Touche un autocollant, il vient s’y coller.").font(SteelType.fixed(14)).foregroundStyle(SharpitColor.slate)
                }
                .multilineTextAlignment(.center).frame(width: 200).frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, sticker in
                let mine = held?.sticker.id == sticker.id ? held : nil
                let centre = mine?.centre ?? self.centre(at: index, in: laid)
                SteelStickerView(face: sticker.face, side: mine?.side ?? laid.side, peel: mine?.peel ?? (hinted == sticker.id ? 0.34 : 0), lift: mine?.lift ?? 0)
                    .scaleEffect(mine.map { $0.isFalling ? 0.7 : 1 + 0.16 * $0.lift } ?? 1)
                    .rotationEffect(.degrees(SteelStickerLayout.tilt(sticker.id) + (mine?.swing ?? 0)))
                    .scaleEffect(isOpen ? 1 : 0.01)
                    .animation(SharpitMotion.gated(.spring(duration: 0.45, bounce: 0.35).delay(min(0.8, Double(index) * 0.05))), value: isOpen)
                    .opacity(mine?.isFalling == true ? 0 : 1)
                    .position(centre)
                    .zIndex(mine == nil ? 0 : 1)
                    .transition(.asymmetric(insertion: .scale(scale: 1.7).combined(with: .opacity), removal: .scale(scale: 0.5).combined(with: .opacity)))
            }
        }
        .frame(width: Self.page.width, height: Self.page.height)
        .animation(SharpitMotion.gated(.spring(duration: 0.45, bounce: 0.25)), value: stickers)
        .contentShape(.rect)
        .gesture(SteelHoldAndSlide(isEnabled: takeAway != nil) { follow($0, laid) })
        .onTapGesture { point in hint(at: point, laid) }
        .steelSeen { isOpen = true }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "La page du jour"))
        .accessibilityValue(stickers.isEmpty ? String(localized: "vide") : stickers.map(\.name).joined(separator: ", "))
    }

    // MARK: - Under the finger

    private var laid: SteelStickerLayout.Laid {
        let put = stickers.reduce(into: [String: CGPoint]()) { put, sticker in
            put[sticker.id] = places.place(of: sticker.id, on: day).map { CGPoint(x: $0.x * Self.page.width - Self.room.minX, y: $0.y * Self.page.height - Self.room.minY) }
        }
        return SteelStickerLayout.laid(stickers.map(\.id), in: Self.room.size, put: put)
    }

    private func centre(at index: Int, in laid: SteelStickerLayout.Laid) -> CGPoint {
        guard laid.centres.indices.contains(index) else { return CGPoint(x: Self.room.midX, y: Self.room.midY) }
        return CGPoint(x: Self.room.minX + laid.centres[index].x, y: Self.room.minY + laid.centres[index].y)
    }

    /// The one on top under this point.
    private func touched(at point: CGPoint, _ laid: SteelStickerLayout.Laid) -> (sticker: SteelSticker, centre: CGPoint)? {
        stickers.enumerated().map { (sticker: $1, centre: centre(at: $0, in: laid)) }
            .filter { hypot($0.centre.x - point.x, $0.centre.y - point.y) <= max(22, laid.side * 0.55) }
            .min { hypot($0.centre.x - point.x, $0.centre.y - point.y) < hypot($1.centre.x - point.x, $1.centre.y - point.y) }
    }

    private func hint(at point: CGPoint, _ laid: SteelStickerLayout.Laid) {
        guard takeAway != nil, held == nil, let id = touched(at: point, laid)?.sticker.id else { return }
        withAnimation(SharpitMotion.gated(.easeOut(duration: 0.2))) { hinted = id } completion: {
            withAnimation(SharpitMotion.gated(.spring(duration: 0.4, bounce: 0.2))) { hinted = nil }
        }
    }

    private func follow(_ phase: SteelHoldAndSlide.Phase, _ laid: SteelStickerLayout.Laid) {
        switch phase {
        case .began(let finger):
            guard held == nil, let (sticker, centre) = touched(at: finger, laid) else { return }
            SharpitHaptics.prepare()
            held = Held(sticker: sticker, grip: CGSize(width: centre.x - finger.x, height: centre.y - finger.y), side: laid.side, origin: centre, centre: centre)
            // The corner comes up, the whole follows, and only its edge stays curled once it is off.
            withAnimation(SharpitMotion.gated(.easeInOut(duration: 0.2))) { held?.peel = 0.42 } completion: {
                guard held?.isFalling == false else { return }
                SharpitHaptics.play(.notch(major: false))
                withAnimation(SharpitMotion.gated(.spring(duration: 0.34, bounce: 0.3))) {
                    held?.peel = 0.2
                    held?.lift = 1
                }
            }
        case .moved(let finger):
            guard let now = held, !now.isFalling else { return }
            let isOver = CGRect(origin: .zero, size: Self.page).contains(finger), next = CGPoint(x: finger.x + now.grip.width, y: finger.y + now.grip.height)
            if isOver != now.isOver { SharpitHaptics.play(.notch(major: !isOver)) }
            held?.centre = next
            held?.isOver = isOver
            // It trails behind the finger; beside the page it hangs by its corner.
            withAnimation(SharpitMotion.gated(.spring(duration: 0.3, bounce: 0.3))) {
                held?.swing = min(16, max(-16, (next.x - now.centre.x) * 1.4))
                if isOver != now.isOver { held?.peel = isOver ? 0.2 : 0.36 }
            }
        case .ended: letGo()
        case .cancelled: stick(back: true)
        }
    }

    private func letGo() {
        guard let now = held, !now.isFalling else { return }
        guard !now.isOver else { return stick(back: false) }
        guard !fixed.contains(now.sticker.id) else { return stick(back: true) }
        held?.isFalling = true
        places.put(now.sticker.id, at: nil, on: day)
        takeAway?(now.sticker.id)
        withAnimation(SharpitMotion.gated(.easeIn(duration: 0.36))) {
            held?.centre.y += 130
            held?.swing = now.swing < 0 ? -40 : 40
        } completion: { held = nil }
    }

    private func stick(back: Bool) {
        guard let now = held, !now.isFalling else { return }
        // Whole on the page, wherever the finger left it.
        let edge = now.side * 0.42
        let place = back ? now.origin : CGPoint(x: min(Self.page.width - edge, max(edge, now.centre.x)), y: min(Self.page.height - edge, max(edge + 12, now.centre.y)))
        if !back { places.put(now.sticker.id, at: UnitPoint(x: place.x / Self.page.width, y: place.y / Self.page.height), on: day) }
        withAnimation(SharpitMotion.gated(.spring(duration: 0.36, bounce: 0.2))) {
            held?.centre = place
            held?.peel = 0
            held?.lift = 0
            held?.swing = 0
        } completion: { if held?.isFalling == false { held = nil } }
    }

    // MARK: - The paper

    private var paper: some View {
        let isDark = colorScheme == .dark
        // Its own colours, as the plate's clay: paper is never the sheet of the app.
        let sheet = isDark ? [Color(white: 0.235), Color(white: 0.175)] : [.white, Color(red: 0.98, green: 0.97, blue: 0.945)]
        let under = isDark ? Color(white: 0.155) : Color(red: 0.95, green: 0.935, blue: 0.905)
        let shape = RoundedRectangle(cornerRadius: SharpitRadius.panel, style: .continuous)
        return ZStack {
            ForEach([-3.2, 2], id: \.self) { turn in shape.fill(under).rotationEffect(.degrees(turn)).shadow(color: .black.opacity(isDark ? 0.3 : 0.07), radius: 8, y: 5) }
            shape.fill(LinearGradient(colors: sheet, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { Canvas { context, size in
                    for x in stride(from: 13, to: size.width, by: 17) {
                        for y in stride(from: 32, to: size.height - 6, by: 17) { context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(SharpitColor.slate.opacity(isDark ? 0.26 : 0.24))) }
                    }
                } }
                .overlay { shape.strokeBorder(.white.opacity(isDark ? 0.1 : 0.9), lineWidth: 1) }
                .shadow(color: .black.opacity(isDark ? 0.45 : 0.13), radius: 18, y: 14)
            HStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { _ in
                    ZStack(alignment: .bottom) {
                        Ellipse().fill(.black.opacity(isDark ? 0.5 : 0.2)).frame(width: 11, height: 9).offset(y: 3)
                        Capsule().fill(LinearGradient(colors: [Color(white: 0.55), Color(white: 0.93), Color(white: 0.55)], startPoint: .leading, endPoint: .trailing)).frame(width: 7, height: 25).shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8).frame(maxHeight: .infinity, alignment: .top).offset(y: -11)
        }
    }
}
