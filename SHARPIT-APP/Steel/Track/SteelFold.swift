import SwiftUI

/// The way between the three times. SwiftUI hears of it twice, when it leaves and when it lands; in
/// between one number moves, on the screen's own clock: 0 is Jour, 1 is Semaine, 2 is Saison. Jour and
/// Semaine share the track, which bends from one to the other; Saison holds its own line, and crosses.
@Observable
final class SteelFold {
    nonisolated enum Side: Int, CaseIterable, Sendable {
        case day, week, season
        var place: Double { Double(rawValue) }
    }

    /// A ball carried by the track while it bends.
    struct Rider: Equatable {
        var look: SteelSeatLook
        /// Its weekday on the rail, 0 for Monday.
        var day: Int
        /// How far it stands from the middle of that day, beside another session's.
        var aside = 0.0
        /// Its share of the day on the ring; nil for another day's, which rises at its seat.
        var share: Double?
    }

    private(set) var side: Side = .day
    /// The track is in the air: the pages leave theirs to it.
    private(set) var isFlying = false
    @ObservationIgnored private(set) var way = SteelWay.bend

    @ObservationIgnored private(set) var spring = SteelFoldSpring()
    @ObservationIgnored weak var stage: SteelFoldStage?
    /// The bar's own mark, which follows the same number.
    @ObservationIgnored weak var pip: UIView?

    // Where the resting pages put their track, in the stage.
    @ObservationIgnored var crown = CGPoint(x: 201, y: 119)
    @ObservationIgnored var rail = CGPoint(x: 201, y: 214)
    @ObservationIgnored var contentWidth = 354.0
    @ObservationIgnored var dayFilled = 0.0
    @ObservationIgnored var weekFilled = 0.0
    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored private var heldFrom: Double?

    var riders: [Rider] = [] {
        didSet { if riders != oldValue { stage?.repaintBalls() } }
    }

    var railLength: Double { contentWidth - SteelTrackGeometry.thickness }

    /// A tap: critically damped. Asked again half-way, it turns back from where it is, at the speed
    /// it has.
    func go(to side: Side) {
        guard side != self.side || heldFrom != nil else { return }
        spring.response = 0.55
        spring.damping = 1
        land(on: side)
    }

    /// A finger on the bar holds the steel: it folds as far as the finger goes.
    func pull(by share: Double) {
        guard !reduceMotion else { return }
        let start = heldFrom ?? spring.position
        heldFrom = start
        spring.position = SteelFoldSpring.resisted(start + share, last: Side.season.place)
        spring.velocity = 0
        way = SteelWay(from: spring.position, to: spring.position)
        if isFlying != (way == .bend) { isFlying = way == .bend }
        stage?.hold()
    }

    /// Let go, it leaves at the finger's speed, for the side the throw was heading to.
    func release(velocity: Double) {
        guard heldFrom != nil else { return }
        heldFrom = nil
        spring.velocity = min(14, max(-14, velocity))
        spring.response = 0.42
        spring.damping = 0.86
        let heading = min(Side.season.place, max(0, spring.position + spring.velocity * 0.2))
        land(on: Side(rawValue: Int(heading.rounded())) ?? side)
    }

    /// Puts the track on a side at once, for a link or a first frame.
    func rest(on side: Side) {
        self.side = side
        spring = SteelFoldSpring(position: side.place, target: side.place)
        way = SteelWay(from: side.place, to: side.place)
        isFlying = false
        stage?.show(withViews: true)
    }

    /// One frame of the flight; true once it has landed.
    func advance(by time: Double) -> Bool {
        spring.advance(by: time)
        guard spring.isAtRest else { return false }
        spring.position = spring.target
        spring.velocity = 0
        return true
    }

    func landed() { isFlying = false }

    private func land(on side: Side) {
        self.side = side
        spring.target = side.place
        way = SteelWay(from: spring.position, to: side.place)
        guard let stage else { return rest(on: side) }
        if reduceMotion {
            spring.position = spring.target
            spring.velocity = 0
            isFlying = false
            stage.cross()
        } else {
            isFlying = way == .bend
            stage.fly()
        }
    }
}

/// Three hosted pages and one track above them, all of it one function of the fold.
final class SteelFoldStage: UIViewController {
    private let fold: SteelFold
    private let day = UIHostingController(rootView: AnyView(EmptyView()))
    private let week = UIHostingController(rootView: AnyView(EmptyView()))
    private let season = UIHostingController(rootView: AnyView(EmptyView()))
    private let track = SteelTrackLayerView()
    private var link: CADisplayLink?
    private var previous: CFTimeInterval?

    /// Tall enough for the ring and its shadow.
    private static let trackHeight: CGFloat = 520

    init(fold: SteelFold) {
        self.fold = fold
        super.init(nibName: nil, bundle: nil)
        fold.stage = self
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { nil }

    func take(day: AnyView, week: AnyView, season: AnyView) {
        self.day.rootView = day
        self.week.rootView = week
        self.season.rootView = season
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        for page in [season, week, day] {
            addChild(page)
            page.view.backgroundColor = .clear
            page.view.frame = view.bounds
            page.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(page.view)
            page.didMove(toParent: self)
        }
        view.addSubview(track)
        track.isHidden = true
        repaintBalls()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (stage: SteelFoldStage, _) in stage.repaintBalls() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        track.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: Self.trackHeight)
        show(withViews: true)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stopClock()
    }

    func repaintBalls() {
        track.balls = SteelForge.shared?.atlas(
            of: fold.riders.map(\.look), isDark: traitCollection.userInterfaceStyle == .dark
        )
    }

    /// Everything on screen, for where the fold stands.
    func show(withViews: Bool) {
        let position = fold.spring.position
        dress(day.view, fold.way.presence(of: .day, at: position))
        dress(week.view, fold.way.presence(of: .week, at: position))
        dress(season.view, fold.way.presence(of: .season, at: position))
        fold.pip?.transform = CGAffineTransform(translationX: SteelTimeBar.step * position, y: 0)
        track.isHidden = !fold.isFlying
        guard fold.isFlying else { return }
        track.riders = fold.riders.prefix(SteelForge.riderLimit).enumerated().map { index, rider in
            let seat = (SteelTrackGeometry.seat(ofDay: rider.day, contentWidth: fold.contentWidth)
                + rider.aside - SteelTrackGeometry.thickness / 2) / fold.railLength
            let share = rider.share.map { $0 + (seat - $0) * position } ?? seat
            let presence = rider.share == nil ? SteelWay.ramp(position, from: 0.5, to: 0.92) : 1
            return [Float(share), Float(index), Float(presence), 0]
        }
        let within = min(1, max(0, position))
        track.take(.init(
            fold: position, crown: fold.crown, rail: fold.rail, railLength: fold.railLength,
            filled: fold.dayFilled + (fold.weekFilled - fold.dayFilled) * within,
            bead: max(0, 1 - position * 3), isDark: traitCollection.userInterfaceStyle == .dark
        ))
        track.draw(withViews: withViews)
    }

    /// A finger holds the track: no clock, each move draws its own frame.
    func hold() {
        stopClock()
        show(withViews: true)
    }

    func fly() {
        show(withViews: true)
        guard link == nil else { return }
        previous = nil
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Reduce Motion: the two pages cross, nothing bends.
    func cross() {
        stopClock()
        UIView.transition(with: view, duration: 0.25, options: .transitionCrossDissolve) { self.show(withViews: true) }
    }

    @objc private func tick(_ link: CADisplayLink) {
        let step = previous.map { link.targetTimestamp - $0 } ?? link.targetTimestamp - link.timestamp
        previous = link.targetTimestamp
        guard fold.advance(by: min(step, 0.05)) else { return show(withViews: false) }
        stopClock()
        fold.landed()
        show(withViews: true)
    }

    private func stopClock() {
        link?.invalidate()
        link = nil
    }

    private func dress(_ page: UIView, _ presence: Double) {
        page.layer.opacity = Float(presence)
        let isLive = presence > 0.98
        page.isUserInteractionEnabled = isLive
        page.accessibilityElementsHidden = !isLive
    }

}

/// The three pages in SwiftUI, one way between them.
struct SteelFoldHost<Day: View, Week: View, Season: View>: UIViewControllerRepresentable {
    let fold: SteelFold
    @ViewBuilder let day: Day
    @ViewBuilder let week: Week
    @ViewBuilder let season: Season

    func makeUIViewController(context _: Context) -> SteelFoldStage { SteelFoldStage(fold: fold) }

    /// A hosted page starts from an empty environment: this one's is handed on whole.
    func updateUIViewController(_ stage: SteelFoldStage, context: Context) {
        stage.take(
            day: AnyView(day.environment(\.self, context.environment)),
            week: AnyView(week.environment(\.self, context.environment)),
            season: AnyView(season.environment(\.self, context.environment))
        )
    }
}
