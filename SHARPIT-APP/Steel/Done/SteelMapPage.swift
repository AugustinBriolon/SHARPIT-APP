import MapKit
import SwiftUI

/// The map opened whole, under the finger: its route coloured by what is asked and run again on demand.
struct SteelMapPage: View {
    let recording: SteelRecording
    let small: String
    /// The route in the map's own points, turned once: a replay draws it thirty times a second.
    private let whole: [CLLocationCoordinate2D]
    @State private var kind: SteelMeasure.Kind?
    @State private var stretches: [RouteIntensity.Segment] = []
    @State private var replay = RouteReplay()
    @State private var style = MapStyleOption.standard
    @State private var position: MapCameraPosition
    @State private var camera: MapCamera?
    @State private var isOffRoute = false
    @Namespace private var scope
    @Environment(\.colorScheme) private var colorScheme

    init(recording: SteelRecording, small: String, kind: SteelMeasure.Kind?) {
        self.recording = recording
        self.small = small
        _kind = State(initialValue: kind)
        whole = recording.route.map(SteelMapRoute.place)
        _position = State(initialValue: .rect(SteelMapRoute.frame(of: recording.route)))
    }

    var body: some View {
        Map(position: $position, interactionModes: .all, scope: scope) { route }
            .mapStyle(style.mapStyle)
            .mapControls {}
            .onMapCameraChange(frequency: .onEnd) { seen in
                camera = seen.camera
                let isOff = RouteFraming.isOffRoute(visible: seen.region, route: recording.route)
                if isOff != isOffRoute { withAnimation(SharpitMotion.gated(.snappy)) { isOffRoute = isOff } }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Ton parcours, \(recording.detail.distanceM.map(SteelMeasureWords.kilometres) ?? "")")
            .overlay(alignment: .topTrailing) { controls.padding(12) }
            .safeAreaInset(edge: .bottom, spacing: 0) { dock }
            .mapScope(scope)
            .steelBar(small)
            .steelPage()
            // A finger going down pans the map: the cross alone closes it.
            .interactiveDismissDisabled()
            .onChange(of: kind, initial: true) { _, kind in
                stretches = SteelMapRoute.stretches(recording.route, heat: measure(kind)?.heat ?? [])
            }
            .onDisappear { replay.stop() }
    }

    // MARK: - The route

    /// A photograph is dark whatever the app's own scheme.
    private var isDark: Bool { colorScheme == .dark || style != .standard }

    @MapContentBuilder
    private var route: some MapContent {
        let run = replay.progress.map { RouteReplayPath.prefix(stretches, progress: $0) } ?? stretches
        MapPolyline(coordinates: whole)
            .stroke(edge, lineWidth: 8)
        ForEach(Array(run.enumerated()), id: \.offset) { _, stretch in
            MapPolyline(coordinates: stretch.coordinates.map(SteelMapRoute.place)).stroke(color(stretch), style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
        }
        if let start = recording.route.first {
            Annotation("Départ", coordinate: SteelMapRoute.place(start)) { bead(12) }.annotationTitles(.hidden)
        }
        if replay.progress == nil, let finish = recording.route.last {
            Annotation("Arrivée", coordinate: SteelMapRoute.place(finish)) { bead(14, isEnd: true) }.annotationTitles(.hidden)
        }
        if replay.progress != nil, let head = run.last?.coordinates.last {
            Annotation("", coordinate: SteelMapRoute.place(head)) { bead(18) }
        }
    }

    /// What carries the colours over the streets; alone while the route is run again, it shows what is left.
    private var edge: Color {
        guard replay.progress == nil else { return SharpitColor.slate.opacity(0.35) }
        return isDark ? Color.black.opacity(0.55) : Color.white
    }

    private func color(_ stretch: RouteIntensity.Segment) -> Color {
        measure(kind)?.isDrawn == true ? SteelColor.line(Double(stretch.level) / SteelMapRoute.steps, isDark: isDark) : SharpitColor.slate
    }

    private func bead(_ size: CGFloat, isEnd: Bool = false) -> some View {
        Circle().fill(isEnd ? Color.black : Color.white).stroke(isEnd ? Color.white : Color.black.opacity(0.6), lineWidth: 2).frame(width: size, height: size)
    }

    // MARK: - What the finger touches

    private var controls: some View {
        let isTilted = (camera?.pitch ?? 0) > 1
        return VStack(alignment: .trailing, spacing: 8) {
            SteelMenu(choices: MapStyleOption.allCases.map { option in
                SteelChoice(title: String(localized: String.LocalizationValue(option.rawValue)), isChosen: option == style) { style = option }
            }) { control(Image(systemName: "square.2.layers.3d")) }
                .accessibilityLabel("Style de carte")
            Button { tilt(isTilted ? 0 : 60) } label: { control(Text(verbatim: isTilted ? "2D" : "3D")) }
                .disabled(camera == nil)
                .accessibilityLabel(isTilted ? String(localized: "Vue à plat") : String(localized: "Vue en relief"))
            if isOffRoute {
                Button {
                    withAnimation(SharpitMotion.gated(.easeInOut(duration: 0.35))) { position = .rect(SteelMapRoute.frame(of: recording.route)) }
                } label: { control(Image(systemName: "location.viewfinder")) }
                    .accessibilityLabel("Recentrer la carte")
                    .transition(.opacity)
            }
            MapCompass(scope: scope)
        }
        .buttonStyle(.plain)
    }

    private func control(_ glyph: some View) -> some View {
        glyph.font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle).steelGlass(in: .circle)
    }

    private func tilt(_ pitch: Double) {
        guard let camera else { return }
        withAnimation(SharpitMotion.gated(.easeInOut(duration: 0.45))) {
            position = .camera(MapCamera(centerCoordinate: camera.centerCoordinate, distance: camera.distance, heading: camera.heading, pitch: pitch))
        }
    }

    private var dock: some View {
        let isPlaying = replay.state == .playing
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if choices.isEmpty { Spacer(minLength: 0) } else {
                    SteelAsk(lead: String(localized: "Colorée par"), word: Self.word(kind) + ".", choices: choices, size: 22)
                }
                Button { replay.toggle() } label: { control(Image(systemName: isPlaying ? "pause.fill" : "play.fill").contentTransition(.symbolEffect(.replace))) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isPlaying ? String(localized: "Pause") : String(localized: "Rejouer"))
            }
            SteelFacts(facts: facts)
        }
        .steelColumn()
        .padding(.vertical, 16)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: SharpitRadius.panel, topTrailingRadius: SharpitRadius.panel, style: .continuous)
                .fill(SharpitColor.card).ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: - What it says

    private func measure(_ kind: SteelMeasure.Kind?) -> SteelMeasure? { kind.flatMap { kind in recording.measures.first { $0.kind == kind } } }

    private var facts: [(value: String, name: String)] {
        let place = replay.progress
        let minute = Int(((place ?? 1) * (recording.detail.duration ?? 0) / 60).rounded())
        return recording.measures.filter(\.isDrawn).prefix(3).map { measure in
            guard let place else { return (measure.total, measure.unit) }
            return (measure.reading(at: place), measure.kind == .distance ? String(localized: "à \(minute) min") : measure.kind == .climb ? String(localized: "d’altitude") : measure.unit)
        }
    }

    private var choices: [SteelChoice] {
        recording.measures.filter(\.isDrawn).map(\.kind).map { option in
            SteelChoice(title: Self.word(option).capitalizedStart, isChosen: option == kind) { kind = option }
        }
    }

    private static func word(_ kind: SteelMeasure.Kind?) -> String {
        switch kind {
        case .heart: String(localized: "ton cœur")
        case .pace, .swimPace: String(localized: "ton allure")
        case .speed: String(localized: "ta vitesse")
        case .power: String(localized: "ta puissance")
        case .climb: String(localized: "le relief")
        case .cadence: String(localized: "ta cadence")
        case .distance, nil: String(localized: "kilomètre")
        }
    }
}

/// A route as the real map draws it.
nonisolated enum SteelMapRoute {
    /// How many shades an effort is told in: close ones are one line, a map slows down on hundreds.
    static let steps = 20.0

    static func place(_ point: V1ActivityCoordinate) -> CLLocationCoordinate2D { .init(latitude: point.latitude, longitude: point.longitude) }

    /// The route cut where its shade changes, each stretch starting on the last point of the one before.
    /// Points and heat are both spread evenly over the session.
    static func stretches(_ route: [V1ActivityCoordinate], heat: [Double]) -> [RouteIntensity.Segment] {
        guard route.count > 1 else { return [] }
        guard !heat.isEmpty else { return [.init(level: 0, coordinates: route)] }
        let levels = route.indices.map { index in
            let share = Double(index) / Double(route.count - 1)
            return Int((heat[Int((share * Double(heat.count - 1)).rounded())] * steps).rounded())
        }
        var found: [RouteIntensity.Segment] = []
        var start = 0
        for index in 1..<route.count where index == route.count - 1 || levels[index + 1] != levels[index] {
            found.append(.init(level: levels[index], coordinates: Array(route[start...index])))
            start = index
        }
        return found
    }

    /// The route with some air around it.
    @MainActor
    static func frame(of route: [V1ActivityCoordinate]) -> MKMapRect {
        let bounds = MKPolyline(coordinates: route.map(place), count: route.count).boundingMapRect
        let air = max(bounds.width * 0.17, bounds.height * 0.17, 500)
        return bounds.insetBy(dx: -air, dy: -air)
    }
}
