import MapKit
import SwiftUI
import Charts

struct ActivityDetailView: View {
    let activity: String
    let initialActivity: V1ActivityListItem?
    let client: any ActivityServing
    let linker: any PlannedSessionLinking
    let goalClient: any GoalServing
    let tokenProvider: () async throws -> String

    @State private var phase: DetailPhase
    @State private var appeared = false
    @State private var isGeneratingNarrative = false
    /// The analysis is SharpIt Pro (SHARPIT ADR-097): set by the server's refusal.
    @State private var narrativeNeedsPro = false
    @State private var streamPayload: V1ActivityStreamPayload?
    @State private var isEnriching = false
    @State private var showingCompliance = false
    @State private var subjectiveStore: ActivitySubjectiveStore?
    @State private var isMapExpanded = false
    @State private var mapCameraPosition: MapCameraPosition = .automatic
    @State private var mapStyleSelection: MapStyleOption = .standard
    /// What colours the route: nothing until the athlete asks, on the expanded map's card.
    @State private var routeColouring: RouteColouring = .plain
    /// The expanded map moved away from the route: only then is recentring worth a button.
    @State private var isMapOffRoute = false
    /// Built once per stream read, not on every render: the path and samples are hundreds long.
    @State private var routeIntensity: RouteIntensity?
    @State private var editing: ActivityEditing?
    @State private var isConfirmingDeletion = false
    @State private var isPickingGoal = false
    /// A triathlon leg opened on its own recording.
    @State private var openedLeg: String?
    @State private var notice: ActivityNotice?
    /// The pains and injuries the athlete follows, read for the questions owed after a session.
    @State private var zones: SensitiveZonesStore?
    @State private var reassessing: PainReassessment?
    /// What « Ajuster le planning » would open with after this session's answers (web ADR-153).
    @State private var adaptFocus: String?
    private let postSession: any PostSessionCheckInServing = PostSessionCheckInClient()
    /// Ties the expanded map's compass and scale to the map, so they sit in the safe area
    /// under the map's own buttons rather than where MapKit puts them on a full-bleed map.
    @Namespace private var mapScope
    /// The expanded map's camera once it settles: the 2D/3D button reads its pitch and keeps
    /// its centre, distance and heading when it tilts or flattens the view.
    @State private var mapCamera: MapCamera?
    /// The route drawn again from start to finish, played and paused from the map's buttons.
    @State private var routeReplay = RouteReplay()
    /// A triathlon's legs, from the parent's recording first, then each leg's own.
    @State private var course: [TriathlonLegTrack] = []
    @State private var courseSelection: TriathlonSelection = .overview
    @Environment(\.dismiss) private var dismiss
    @Environment(ShellRouter.self) private var router: ShellRouter?

    private var replaySymbol: String {
        switch routeReplay.state {
        case .playing: "pause.fill"
        case .finished: "arrow.counterclockwise"
        case .idle, .paused: "play.fill"
        }
    }

    private var replayLabel: String {
        switch routeReplay.state {
        case .playing: String(localized: "Mettre en pause le tracé")
        case .paused: String(localized: "Reprendre le tracé")
        case .finished: String(localized: "Rejouer le tracé")
        case .idle: String(localized: "Animer le tracé")
        }
    }

    init(
        activity: String,
        initialActivity: V1ActivityListItem? = nil,
        client: any ActivityServing,
        linker: any PlannedSessionLinking = PlannedSessionClient(),
        goalClient: any GoalServing = GoalClient(),
        tokenProvider: @escaping () async throws -> String
    ) {
        self.activity = activity
        self.initialActivity = initialActivity
        self.client = client
        self.linker = linker
        self.goalClient = goalClient
        self.tokenProvider = tokenProvider
        // The whole page as last kept, else the list row's figures: never an empty screen when the
        // iPhone already knows the session (the athlete's remark, 2026-11-29). The server is read behind.
        let stored = client.storedActivity(id: activity)
        _phase = State(initialValue: stored.map { .loaded($0) } ?? initialActivity.map { .loaded(.preview(from: $0)) } ?? .loading)
        _streamPayload = State(initialValue: client.storedStream(id: activity))
        _appeared = State(initialValue: stored != nil || initialActivity != nil)
    }

    /// The sheet's wash says how the session went against its plan; neutral off plan.
    /// The verdict's wash when the coach read the session against its plan, else the sport's
    /// (`docs/adr/0043`): a session is first what it was.
    private var sheetWash: Color {
        guard case .loaded(let detail) = phase else { return CliniqueWash.neutral.color }
        guard let verdict = detail.plannedSession?.analysis?.verdict.flatMap(SessionVerdict.init(rawValue:)) else {
            return SharpitSportTone.hue(for: detail.type).opacity(0.16)
        }
        switch ActivitySheetReadout.status(verdict) {
        case .good: return CliniqueWash.good.color
        case .watch: return CliniqueWash.watch.color
        case .alert: return CliniqueWash.alert.color
        default: return SharpitSportTone.hue(for: detail.type).opacity(0.16)
        }
    }

    var body: some View {
        // Handed down outside the page's expression, already at the type-checker's limit.
        page.environment(\.postSessionAdaptFocus, adaptFocus)
            .sharpitOnscreenEntity(WidgetSnapshot.link("/activity/\(activity)"))
    }

    private var page: some View {
        GeometryReader { proxy in
            switch phase {
            case .loading:
                ActivityDetailLoading(viewportHeight: proxy.size.height)
                    .ignoresSafeArea()
            case .loaded(let detail):
                let route = mapRoute(for: detail)
                let reservesMapSpace = !route.isEmpty ||
                    (isEnriching && detail.type.supportsPotentialRoute)
                if reservesMapSpace {
                    ZStack(alignment: .top) {
                        Group {
                            if let intensity = routeIntensity {
                                ActivityRouteHero(
                                    route: streamPayload?.route ?? route,
                                    tone: SharpitSportTone.accent(for: detail.type),
                                    isExpanded: isMapExpanded,
                                    mapScope: mapScope,
                                    position: $mapCameraPosition,
                                    isOffRoute: $isMapOffRoute,
                                    camera: $mapCamera,
                                    mapStyle: mapStyleSelection.mapStyle,
                                    intensity: intensity,
                                    replay: routeReplay
                                )
                            } else if let stream = detail.stream, stream.available, !stream.route.isEmpty {
                                ActivityRouteHero(
                                    route: stream.route,
                                    tone: SharpitSportTone.accent(for: detail.type),
                                    isExpanded: isMapExpanded,
                                    mapScope: mapScope,
                                    position: $mapCameraPosition,
                                    isOffRoute: $isMapOffRoute,
                                    camera: $mapCamera,
                                    mapStyle: mapStyleSelection.mapStyle,
                                    replay: routeReplay,
                                    course: course,
                                    courseSelection: courseSelection,
                                    initialRegion: courseRegion(.overview, viewport: proxy.size)
                                )
                            } else if !route.isEmpty {
                                ActivityRouteHero(
                                    route: route,
                                    tone: SharpitSportTone.accent(for: detail.type),
                                    isExpanded: isMapExpanded,
                                    mapScope: mapScope,
                                    position: $mapCameraPosition,
                                    isOffRoute: $isMapOffRoute,
                                    camera: $mapCamera,
                                    mapStyle: mapStyleSelection.mapStyle,
                                    replay: routeReplay,
                                    course: course,
                                    courseSelection: courseSelection,
                                    initialRegion: courseRegion(.overview, viewport: proxy.size)
                                )
                            } else {
                                ActivityRouteLoadingSurface()
                            }
                        }
                        // The stack ignores the safe area: expanded, the map runs to the screen's foot,
                        // under its card. Collapsed it keeps the height its route is framed for.
                        .frame(height: proxy.size.height
                            + (isMapExpanded ? proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom : 0))

                        ScrollView {
                            VStack(spacing: 0) {
                                Color.clear
                                    .frame(height: proxy.size.height * Self.mapVisibleShare)
                                    .contentShape(Rectangle())
                                    .allowsHitTesting(!isMapExpanded)
                                    .onTapGesture {
                                        guard !route.isEmpty else { return }
                                        withAnimation(SharpitMotion.gated(.spring(response: 0.45, dampingFraction: 0.82))) {
                                            isMapExpanded = true
                                        }
                                    }

                                ActivityDetailContent(
                                    detail: detail,
                                    streamPayload: streamPayload,
                                    appeared: appeared,
                                    isGeneratingNarrative: isGeneratingNarrative,
                                    narrativeNeedsPro: narrativeNeedsPro,
                                    onGenerateNarrative: { Task { await generateNarrative() } },
                                    splits: activitySplits(for: detail),
                                    onShowCompliance: { showingCompliance = true },
                                    onAnalyze: { sessionId in reanalyze(sessionId, previous: nil) },
                                    onShowSubjective: { openSubjective(for: detail) },
                                    clearsBackButton: false,
                                    tokenProvider: tokenProvider,
                                    isMapExpanded: isMapExpanded,
                                    onExpandToggle: {
                                        withAnimation(SharpitMotion.gated(.spring(response: 0.45, dampingFraction: 0.82))) {
                                            isMapExpanded.toggle()
                                        }
                                    },
                                    reassessments: reassessments(for: detail),
                                    onReassess: { reassessing = $0 },
                                    onOpenLeg: { openLeg($0, viewport: proxy.size) },
                                    onValidateGoal: { validateGoal(detail) },
                                    course: course,
                                    courseSelection: courseSelection,
                                    onSelectCourse: { select($0, viewport: proxy.size) },
                                    bottomInset: proxy.safeAreaInsets.bottom
                                )
                                .frame(width: proxy.size.width, alignment: .leading)
                            }
                            .frame(width: proxy.size.width, alignment: .leading)
                        }
                        .scrollIndicators(isMapExpanded ? .hidden : .visible)
                        .scrollBounceBehavior(.basedOnSize)
                        .offset(y: isMapExpanded ? proxy.size.height : 0)
                        .opacity(isMapExpanded ? 0 : 1)
                        .allowsHitTesting(!isMapExpanded)
                        .animation(SharpitMotion.gated(.spring(response: 0.45, dampingFraction: 0.82)), value: isMapExpanded)
                    }
                    .ignoresSafeArea()
                } else {
                    ScrollView {
                        ActivityDetailContent(
                            detail: detail,
                            streamPayload: streamPayload,
                            appeared: appeared,
                            isGeneratingNarrative: isGeneratingNarrative,
                            narrativeNeedsPro: narrativeNeedsPro,
                            onGenerateNarrative: { Task { await generateNarrative() } },
                            splits: activitySplits(for: detail),
                            onShowCompliance: { showingCompliance = true },
                            onAnalyze: { sessionId in reanalyze(sessionId, previous: nil) },
                            onShowSubjective: { openSubjective(for: detail) },
                            clearsBackButton: true,
                            tokenProvider: tokenProvider,
                            isMapExpanded: false,
                            onExpandToggle: {},
                            reassessments: reassessments(for: detail),
                            onReassess: { reassessing = $0 },
                            onOpenLeg: { openLeg($0, viewport: proxy.size) },
                            onValidateGoal: { validateGoal(detail) },
                            course: course,
                            courseSelection: courseSelection,
                            onSelectCourse: { select($0, viewport: proxy.size) }
                        )
                        .frame(width: proxy.size.width, alignment: .leading)
                    }

                }
            case .failed(let message):
                ScrollView {
                    ContentUnavailableView {
                        Label("Détail indisponible", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(message)
                    } actions: {
                        Button("Réessayer") { Task { await load() } }
                    }
                }
            case .unauthorized:
                ScrollView {
                    ContentUnavailableView("Session expirée", systemImage: "person.crop.circle.badge.exclamationmark")
                }
            }
        }
        .cliniqueSheet(washColor: sheetWash, height: 240)
        .modifier(ScrollUnderGlass())
        .toolbar(.hidden, for: .navigationBar)
        .enableInteractivePopGesture()
        .onChange(of: isMapExpanded) { _, expanded in
            if !expanded { routeReplay.stop() }
        }
        .onDisappear { routeReplay.stop() }
        .onChange(of: streamPayload, initial: true) { _, _ in readRouteIntensity() }
        // The card grows for its legend and gives the room back, instead of jumping.
        .onChange(of: routeColouring) { _, _ in SharpitMotion.run { readRouteIntensity() } }
        .overlay(alignment: .topLeading) {
            Button {
                if isMapExpanded {
                    withAnimation(SharpitMotion.gated(.spring(response: 0.45, dampingFraction: 0.82))) {
                        isMapExpanded = false
                    }
                } else {
                    dismiss()
                }
            } label: {
                Image(systemName: isMapExpanded ? "xmark" : "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(width: 48, height: 48)
                    .sharpitGlassControl(in: Circle(), fallback: SharpitColor.tile)
            }
            .buttonStyle(.plain)
            .padding(.leading, 16)
            .padding(.top, 12)
            .accessibilityLabel(isMapExpanded ? String(localized: "Réduire la carte") : String(localized: "Retour"))
        }
        .overlay(alignment: .topTrailing) {
            if case .loaded(let detail) = phase {
                let route = mapRoute(for: detail)
                HStack(spacing: 8) {
                    // The session being read is what the athlete would ask about.
                    if !isMapExpanded {
                        Button {
                            router?.discussWithCoach(
                                about: CoachDiscuss.describe(.activity(activityId: detail.id), name: detail.title ?? detail.type.label)
                            )
                        } label: {
                            Image(systemName: "bubble.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(SharpitColor.foreground)
                                .frame(width: 44, height: 44)
                                .sharpitGlassControl(in: Circle(), fallback: SharpitColor.tile)
                        }
                        .accessibilityLabel("Discuter de cette séance")
                    }
                    if !route.isEmpty, !isMapExpanded {
                        Button {
                            withAnimation(SharpitMotion.gated(.spring(response: 0.45, dampingFraction: 0.82))) {
                                isMapExpanded = true
                            }
                        } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(SharpitColor.foreground)
                                .frame(width: 48, height: 48)
                                .sharpitGlassControl(in: Circle(), fallback: SharpitColor.tile)
                        }
                        .accessibilityLabel("Agrandir la carte")
                    }
                    if !isMapExpanded, let mutator = client as? any ActivityMutating {
                        ActivityActionsMenu(
                            isLinkedToGoal: detail.goal != nil,
                            onEdit: { editing = ActivityEditing(id: detail.id, draft: ActivityDraft(detail: detail), mutator: mutator) },
                            onPickGoal: { isPickingGoal = true },
                            onUnlinkGoal: { link(goal: nil, detail: detail, mutator: mutator) },
                            onDelete: { isConfirmingDeletion = true }
                        )
                    }
                }
                .buttonStyle(.plain)
                .padding(.trailing, 16)
                .padding(.top, 12)
                .animation(SharpitMotion.gated(.spring(response: 0.4, dampingFraction: 0.8)), value: isMapExpanded)
            }
        }
        .overlay(alignment: .topTrailing) {
            // The map ignores the safe area, so MapKit would draw these under the status bar
            // once the map is rotated or pitched; they live in the column under the buttons.
            // The 2D/3D button is always there, so it comes first: the compass, which comes and
            // goes with the heading, appears under it instead of pushing it down. MapKit's own
            // pitch toggle shows only once the map is tilted, so the button is the screen's.
            if isMapExpanded, case .loaded(let detail) = phase {
                let isPitched = (mapCamera?.pitch ?? 0) > 1
                VStack(alignment: .trailing, spacing: 8) {
                    VStack(spacing: 0) {
                        Menu {
                            Picker("Style de carte", selection: $mapStyleSelection) {
                                ForEach(MapStyleOption.allCases) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                        } label: {
                            Image(systemName: "square.2.layers.3d")
                                .font(.system(size: 17, weight: .regular))
                                .frame(width: 46, height: 46)
                                .contentShape(.rect)
                        }
                        .accessibilityLabel("Style de carte")
                        CliniqueDivider().frame(width: 46)
                        Button {
                            guard let camera = mapCamera else { return }
                            withAnimation(SharpitMotion.gated(.easeInOut(duration: 0.45))) {
                                mapCameraPosition = .camera(MapCamera(
                                    centerCoordinate: camera.centerCoordinate,
                                    distance: camera.distance,
                                    heading: camera.heading,
                                    pitch: isPitched ? 0 : 60
                                ))
                            }
                        } label: {
                            Text(isPitched ? "2D" : "3D")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 46, height: 46)
                                .contentShape(.rect)
                                .contentTransition(.opacity)
                        }
                        .disabled(mapCamera == nil)
                        .accessibilityLabel(isPitched ? String(localized: "Vue à plat") : String(localized: "Vue en relief"))
                        if isMapOffRoute {
                            CliniqueDivider().frame(width: 46)
                            Button {
                                withAnimation(SharpitMotion.gated(.easeInOut(duration: 0.35))) {
                                    mapCameraPosition = .region(computeRouteRegion(for: mapRoute(for: detail)))
                                }
                            } label: {
                                Image(systemName: "location.viewfinder")
                                    .font(.system(size: 17, weight: .regular))
                                    .frame(width: 46, height: 46)
                                    .contentShape(.rect)
                            }
                            .accessibilityLabel("Recentrer la carte")
                            .transition(.opacity)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(SharpitColor.foreground)
                    .sharpitGlassCapsule()
                    .sharpitShadow(.control)
                    MapCompass(scope: mapScope)
                    MapScaleView(scope: mapScope)
                }
                .padding(.trailing, 16)
                .padding(.top, 12)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if isMapExpanded, case .loaded(let detail) = phase {
                ActivityMapCard(
                    detail: detail,
                    intensity: routeIntensity,
                    colourings: RouteColouring.options(for: RouteIntensity.metrics(in: streamPayload?.samples ?? [])),
                    colouring: $routeColouring,
                    replaySymbol: replaySymbol,
                    replayLabel: replayLabel,
                    onReplay: { routeReplay.toggle() },
                    onDetails: {
                        withAnimation(SharpitMotion.gated(.spring(response: 0.45, dampingFraction: 0.82))) {
                            isMapExpanded = false
                        }
                    }
                )
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .bottom).combined(with: .opacity)
                ))
                .zIndex(10)
            }
        }
        .mapScope(mapScope)
        .sheet(isPresented: $showingCompliance) {
            if case .loaded(let detail) = phase, let analysis = detail.plannedSession?.analysis {
                ComplianceDetailSheet(
                    title: detail.plannedSession?.title ?? String(localized: "Séance planifiée"),
                    analysis: analysis,
                    onUnlink: detail.plannedSession?.id.map { sessionId -> () -> Void in
                        { unlink(from: sessionId, detail: detail) }
                    },
                    onReanalyze: detail.plannedSession?.id.map { sessionId -> () -> Void in
                        { reanalyze(sessionId, previous: analysis) }
                    },
                    onDiscuss: router.map { router -> () -> Void in
                        {
                            showingCompliance = false
                            router.discussWithCoach(
                                about: CoachDiscuss.describe(.activity(activityId: detail.id), name: detail.title ?? detail.type.label)
                            )
                        }
                    }
                )
                .presentationDetents([.large])
                .sharpitSheet()
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(item: $reassessing) { item in
            if let zones {
                ZoneCheckinSheet(
                    zone: item.zone,
                    prompt: item.question,
                    sessions: thisSession.map { [$0] } ?? [],
                    // A reading from a session's page is felt after it, tied to it (ADR-214).
                    start: ZoneCheckinDraft(moment: .after, session: thisSession)
                ) { draft in
                    await checkin(item, draft, in: zones)
                }
            }
        }
        .sheet(item: $editing) { editing in editSheet(editing) }
        .navigationDestination(item: $openedLeg) { id in
            ActivityDetailView(activity: id, client: client, linker: linker, goalClient: goalClient, tokenProvider: tokenProvider)
        }
        .sheet(isPresented: $isPickingGoal) {
            if case .loaded(let detail) = phase, let mutator = client as? any ActivityMutating {
                ActivityGoalPickerSheet(
                    currentGoalId: detail.goalId,
                    activityDate: detail.date,
                    loadGoals: { try await goalClient.goals(token: try await tokenProvider()) },
                    onPick: { goal in link(goal: V1ActivityGoal(goal: goal), detail: detail, mutator: mutator) }
                )
                .presentationDetents([.medium, .large])
                .sharpitSheet()
                .presentationDragIndicator(.visible)
            }
        }
        .alert("Supprimer cette séance ?", isPresented: $isConfirmingDeletion) {
            Button("Supprimer", role: .destructive) { delete() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Elle disparaît de ton historique, de ta charge et du plan qu’elle validait. Une séance synchronisée depuis une montre peut revenir à la prochaine synchronisation.")
        }
        .alert(
            notice?.title ?? "",
            isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } }),
            presenting: notice
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { notice in
            Text(notice.message)
        }
        .sheet(item: $subjectiveStore) { store in
            SubjectiveEditorSheet(store: store)
                .sharpitSheet()
                .presentationDragIndicator(.visible)
        }
        .task {
            await load()
            await waitForCompliance()
        }
        .task(id: phase.loadedDate) {
            await loadSessionFollowUps()
        }
    }

    /// Share of the screen the map shows above the page's panel.
    private static let mapVisibleShare = 0.62

    /// The recorded route; for a triathlon without one of its own, its legs' joined end to end.
    /// Built once per stream read or choice, not on every render: the path and samples are hundreds long.
    private func readRouteIntensity() {
        routeIntensity = routeColouring.metric.flatMap { metric in
            streamPayload.flatMap { RouteIntensity.make(route: $0.route, samples: $0.samples, metric: metric) }
        }
    }

    private func mapRoute(for detail: V1ActivityDetail) -> [V1ActivityCoordinate] {
        if let route = detail.stream?.route, !route.isEmpty { return route }
        if let route = streamPayload?.route, !route.isEmpty { return route }
        return course.flatMap(\.route)
    }

    private func openLeg(_ id: String, viewport: CGSize) {
        if let selection = TriathlonCourse.selection(forLegSource: id, in: course) {
            select(selection, viewport: viewport)
        } else {
            openedLeg = id
        }
    }

    /// The leg's reading changes at once; the camera flies to the leg, or jumps under Reduce
    /// Motion, and stays put for a leg without GPS.
    private func select(_ selection: TriathlonSelection, viewport: CGSize) {
        withAnimation(SharpitMotion.gated(.easeOut(duration: 0.25))) { courseSelection = selection }
        guard let region = courseRegion(selection, viewport: viewport) else { return }
        SharpitMotion.run(.easeInOut(duration: 0.8)) { mapCameraPosition = .region(region) }
    }

    private func courseRegion(_ selection: TriathlonSelection, viewport: CGSize) -> MKCoordinateRegion? {
        guard !course.isEmpty else { return nil }
        return RouteFraming.region(
            for: TriathlonCourse.route(for: selection, in: course),
            viewport: viewport,
            visibleHeightShare: Self.mapVisibleShare,
            minimumSpan: 0.002
        )
    }

    /// A triathlon's legs come from the parent's recording at once; each leg's own recording,
    /// which the server kept when it read the race, then replaces its slice.
    private func loadLegStreams(for detail: V1ActivityDetail, token: String) async {
        guard !course.isEmpty,
              let legStreams = try? await client.multisportStreams(id: activity, token: token),
              !legStreams.isEmpty
        else { return }
        course = TriathlonCourse.tracks(legs: detail.multisportLegs, parent: streamPayload, legStreams: legStreams)
    }

    private func reassessments(for detail: V1ActivityDetail) -> [PainReassessment] {
        PainReassessment.due(after: detail.date, zones: zones?.zones?.zones ?? [])
    }

    /// The zones owed a reading, then whether the answers already given call for adapting.
    private func loadSessionFollowUps() async {
        await loadZones()
        await loadPostSessionStatus()
    }

    /// This session, as a zone reading ties to it.
    private var thisSession: V1ZoneSession? {
        guard case .loaded(let detail) = phase else { return nil }
        return V1ZoneSession(id: detail.id, kind: .activity, title: detail.title ?? detail.type.label, type: detail.type.rawValue, date: detail.date)
    }

    /// A zone read from the page; the reading may call for adapting the plan.
    private func checkin(_ item: PainReassessment, _ draft: ZoneCheckinDraft, in zones: SensitiveZonesStore) async -> Bool {
        let saved = await zones.checkin(item.zone, draft)
        if saved { await loadPostSessionStatus() }
        return saved
    }

    /// Whether this session's answers call for adapting the plan now — read for a session recent
    /// enough to ask about, and again after each answer given on the page.
    private func loadPostSessionStatus() async {
        guard case .loaded(let detail) = phase,
              Date.now.timeIntervalSince(detail.date) <= PainReassessment.freshness,
              let token = try? await tokenProvider(),
              let status = try? await postSession.postSessionStatus(activityId: detail.id, token: token)
        else { return }
        withAnimation(SharpitMotion.reveal) { adaptFocus = status.adaptFocus }
    }

    /// Read only for a session recent enough to ask about.
    private func loadZones() async {
        guard zones == nil, let date = phase.loadedDate,
              Date.now.timeIntervalSince(date) <= PainReassessment.freshness else { return }
        let store = SensitiveZonesStore(tokenProvider: tokenProvider)
        zones = store
        await store.load()
    }

    private func openSubjective(for detail: V1ActivityDetail) {
        subjectiveStore = ActivitySubjectiveStore(
            activityId: detail.id,
            rpe: detail.rpe,
            feeling: detail.feeling,
            client: client,
            tokenProvider: tokenProvider,
            onSaved: { rpe, feeling in
                guard case .loaded(let current) = phase else { return }
                withAnimation(SharpitMotion.selection) {
                    phase = .loaded(current.withSubjective(rpe: rpe, feeling: feeling))
                }
                Task { await loadPostSessionStatus() }
            }
        )
    }

    /// Takes the activity off its planned session: shown on the tap, sent behind. The plan
    /// reads the session as still to do once the calendar revision moves.
    private func unlink(from sessionId: String, detail: V1ActivityDetail) {
        showingCompliance = false
        withAnimation(SharpitMotion.reveal) {
            phase = .loaded(detail.withoutPlannedSession())
        }
        Task {
            do {
                try await SharpitRetry.run {
                    try await linker.link(sessionId: sessionId, activityId: nil, token: try await tokenProvider())
                }
            } catch {
                SharpitWriteFailures.shared.report(Self.unlinkFailure)
            }
            await client.forgetActivity(id: activity)
            await client.invalidateActivities()
            router?.noteCalendarChanged()
            await load()
        }
    }

    private func editSheet(_ editing: ActivityEditing) -> some View {
        ActivityFormSheet(
            mode: .edit(id: editing.id),
            draft: editing.draft,
            client: editing.mutator,
            tokenProvider: tokenProvider,
            onEdited: showEdited
        ) { _ in
            router?.noteActivitiesChanged()
            Task {
                await client.forgetActivity(id: activity)
                await load()
            }
        }
    }

    /// The edit shows on the tap, before the server answers; the reload that follows confirms it.
    private func showEdited(_ draft: ActivityDraft) {
        guard case .loaded(let current) = phase else { return }
        withAnimation(SharpitMotion.reveal) { phase = .loaded(current.applying(draft)) }
    }

    /// Links the session to a goal, or unlinks it with nil: shown on the tap, sent behind, put
    /// back if the server refuses for good.
    private func link(goal: V1ActivityGoal?, detail: V1ActivityDetail, mutator: any ActivityMutating) {
        isPickingGoal = false
        guard goal?.id != detail.goalId else { return }
        let previous = detail.goal
        withAnimation(SharpitMotion.reveal) {
            phase = .loaded(detail.withGoal(goal))
        }
        Task {
            do {
                try await SharpitRetry.run {
                    try await mutator.updateActivity(
                        id: detail.id,
                        fields: ["goalId": goal.map { .string($0.id) } ?? .null],
                        token: try await tokenProvider()
                    )
                }
                await client.invalidateActivities()
                router?.noteActivitiesChanged()
            } catch {
                if case .loaded(let current) = phase {
                    withAnimation(SharpitMotion.reveal) {
                        phase = .loaded(current.withGoal(previous))
                    }
                }
                SharpitWriteFailures.shared.report(goal == nil
                    ? String(localized: "L’objectif n’a pas pu être délié. Réessaie dans un instant.")
                    : String(localized: "La séance n’a pas pu être liée à l’objectif. Réessaie dans un instant."))
            }
        }
    }

    /// « Valider l'objectif » from the race header: shown on the tap, sent behind, put back if
    /// the server refuses for good.
    private func validateGoal(_ detail: V1ActivityDetail) {
        guard let goal = detail.goal, goal.achieved == false else { return }
        var reached = goal
        reached.achieved = true
        withAnimation(SharpitMotion.reveal) { phase = .loaded(detail.withGoal(reached)) }
        Task {
            do {
                _ = try await SharpitRetry.run {
                    try await goalClient.toggleAchieved(id: goal.id, achieved: true, token: try await tokenProvider())
                }
            } catch {
                if case .loaded(let current) = phase {
                    withAnimation(SharpitMotion.reveal) { phase = .loaded(current.withGoal(goal)) }
                }
                SharpitWriteFailures.shared.report(String(localized: "L’objectif n’a pas pu être validé. Réessaie dans un instant."))
            }
        }
    }

    /// Deletes on the server first; only then leaves the page and refreshes the list — a failed
    /// DELETE must not dismiss as if the session were gone.
    private func delete() {
        guard let mutator = client as? any ActivityMutating else { return }
        let id = activity
        Task {
            do {
                try await SharpitRetry.run {
                    try await mutator.deleteActivity(id: id, token: try await tokenProvider())
                }
                await client.forgetActivity(id: id)
                await client.invalidateActivities()
                router?.noteActivitiesChanged()
                dismiss()
            } catch {
                SharpitWriteFailures.shared.report(String(localized: "La séance n’a pas pu être supprimée. Réessaie dans un instant."))
            }
        }
    }

    /// The coach reads the session again behind; the page looks for the new reading a few
    /// times, then leaves it to the next open.
    private func reanalyze(_ sessionId: String, previous: V1PlannedSessionAnalysis?) {
        showingCompliance = false
        Task {
            do {
                try await SharpitRetry.run {
                    try await linker.reanalyze(sessionId: sessionId, token: try await tokenProvider())
                }
                notice = ActivityNotice(title: String(localized: "Analyse relancée"), message: String(localized: "Le coach relit ta séance, la nouvelle analyse s’affiche ici dans un instant."))
            } catch SharpitAPIError.rateLimited {
                notice = ActivityNotice(title: String(localized: "Analyse"), message: String(localized: "Une analyse vient d’être lancée. Réessaie dans quelques minutes."))
                return
            } catch let SharpitAPIError.message(reason) {
                notice = ActivityNotice(title: String(localized: "Analyse"), message: reason)
                return
            } catch SharpitAPIError.proRequired {
                notice = ActivityNotice(title: String(localized: "Analyse"), message: String(localized: "Relire une séance est réservé à SharpIt Pro, avec le reste du coaching."))
                return
            } catch {
                notice = ActivityNotice(title: String(localized: "Analyse"), message: String(localized: "L’analyse n’a pas pu être relancée. Réessaie dans un instant."))
                return
            }
            for _ in 0..<4 {
                try? await Task.sleep(for: .seconds(8))
                await client.forgetActivity(id: activity)
                await SharpitReadShare.shared.forget()
                await load()
                if case .loaded(let detail) = phase, detail.plannedSession?.analysis != previous { return }
            }
        }
    }

    /// The compliance reading lands a few seconds after the session: while the page says
    /// « Calcul en cours », it looks again a few times, then leaves it to the next open.
    private func waitForCompliance() async {
        for _ in 0..<6 {
            guard case .loaded(let detail) = phase, detail.plannedSession?.awaitsAnalysis(sessionDate: detail.date, duration: detail.duration) == true else { return }
            try? await Task.sleep(for: .seconds(10))
            if Task.isCancelled { return }
            // Asked the same question a moment ago: without this, memory answers it.
            await SharpitReadShare.shared.forget()
            await load()
        }
    }

    static let unlinkFailure = String(localized: "L’activité n’a pas pu être déliée. Réessaie dans un instant.")

    private func activitySplits(for detail: V1ActivityDetail) -> [ActivitySplit] {
        guard detail.type.supportsSplits else { return [] }
        return ActivitySplit.make(
            samples: streamPayload?.samples ?? [],
            totalDuration: detail.duration,
            segmentDistance: detail.type.splitDistance
        )
    }

    @MainActor
    private func generateNarrative() async {
        guard !isGeneratingNarrative else { return }
        isGeneratingNarrative = true
        defer { isGeneratingNarrative = false }
        do {
            let token = try await tokenProvider()
            let detail = try await client.generateNarrative(id: activity, token: token)
            withAnimation(SharpitMotion.reveal) {
                phase = .loaded(detail)
            }
        } catch is CancellationError {
        } catch SharpitAPIError.proRequired {
            withAnimation(SharpitMotion.reveal) { narrativeNeedsPro = true }
        } catch {
            SharpitWriteFailures.shared.report(String(localized: "Le récit n’a pas pu être généré. Réessaie dans un instant."))
        }
    }

    @MainActor
    private func load() async {
        do {
            isEnriching = initialActivity != nil && streamPayload == nil
            let token = try await tokenProvider()
            // The figures show as soon as the detail answers; the recording, the heaviest read,
            // fills the map and the curves when it lands — it no longer holds the page back.
            async let streamRequest = client.activityStream(id: activity, token: token)
            // The kept copy is already painted: the server is always asked behind it.
            let detail = try await client.freshActivity(id: activity, token: token)
            if phase != .loaded(detail) {
                withAnimation(SharpitMotion.reveal) { phase = .loaded(detail) }
            }
            if !appeared {
                if SharpitMotion.reduceMotion { appeared = true } else { SharpitMotion.run { appeared = true } }
            }
            if let stream = try? await streamRequest { streamPayload = stream }
            isEnriching = false
            course = detail.type == .triathlon
                ? TriathlonCourse.tracks(legs: detail.multisportLegs, parent: streamPayload, legStreams: [])
                : []
            await loadLegStreams(for: detail, token: token)
        } catch is CancellationError {
        } catch let error as SharpitAPIError where error == .unauthorized {
            phase = .unauthorized
        } catch {
            isEnriching = false
            // The session opened from the list keeps its row's figures; the toast says the rest
            // did not come.
            if case .loaded = phase {
                SharpitWriteFailures.shared.reportStaleRead(SharpitErrorGuidance.message(for: error, subject: String(localized: "Le détail de la séance")))
                return
            }
            phase = .failed(String(localized: "Impossible de récupérer cette activité pour le moment."))
        }
    }
}

private struct ActivityNotice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

private enum DetailPhase: Equatable {
    case loading
    case loaded(V1ActivityDetail)
    case failed(String)
    case unauthorized

    var loadedDate: Date? {
        if case .loaded(let detail) = self { detail.date } else { nil }
    }
}

private struct ActivityDetailContent: View {
    @Environment(ShellRouter.self) private var router
    @Environment(\.isExpertReading) private var isExpertReading

    let detail: V1ActivityDetail
    let streamPayload: V1ActivityStreamPayload?
    let appeared: Bool
    let isGeneratingNarrative: Bool
    var narrativeNeedsPro = false
    let onGenerateNarrative: () -> Void
    let splits: [ActivitySplit]
    let onShowCompliance: () -> Void
    /// Asks for the compliance reading of a linked session that never got one.
    var onAnalyze: (String) -> Void = { _ in }
    let onShowSubjective: () -> Void
    /// Without a map the panel starts at the top of the screen, under the floating back
    /// button, and has to leave room for it. Below a map it does not.
    let clearsBackButton: Bool
    /// Reads and writes the linked plan session's routines; nil where the page cannot.
    var tokenProvider: (() async throws -> String)?
    var isMapExpanded: Bool = false
    var onExpandToggle: () -> Void = {}
    var reassessments: [PainReassessment] = []
    var onReassess: (PainReassessment) -> Void = { _ in }
    /// Set when the answers given for this session call for adapting the plan now.
    @Environment(\.postSessionAdaptFocus) private var adaptFocus
    /// Opens one leg's own recording; nil where the page cannot push it.
    var onOpenLeg: ((String) -> Void)? = nil
    /// Marks the linked race reached, from its header.
    var onValidateGoal: () -> Void = {}
    /// A triathlon's legs, read one at a time under the course map; empty for any other session.
    var course: [TriathlonLegTrack] = []
    var courseSelection: TriathlonSelection = .overview
    var onSelectCourse: (TriathlonSelection) -> Void = { _ in }
    /// The map layout ignores the safe area: the sheet itself grows by the tab bar's height, so its
    /// last card clears the bar and no map shows under the sheet.
    var bottomInset: CGFloat = 0
    @State private var selectedChartMetrics: [ActivityChartMetric] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The records this session holds and how it compares with the last of its sport, read from
    /// what the iPhone keeps when the page opens.
    @State private var recordWins: [ActivityRecordWin] = []
    @State private var progressWin: ActivityWinsReadout.Progress?
    @State private var showsConfetti = false
    @State private var showsMoment = false

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.section) {
            if !clearsBackButton {
                HStack {
                    Spacer()
                    Capsule()
                        .fill(SharpitColor.slate.opacity(0.35))
                        .frame(width: 38, height: 5)
                    Spacer()
                }
                .padding(.top, -6)
                .padding(.bottom, -6)
                .contentShape(Rectangle())
                .onTapGesture {
                    onExpandToggle()
                }
                .gesture(
                    DragGesture(minimumDistance: 15)
                        .onEnded { value in
                            if value.translation.height > 20 {
                                onExpandToggle()
                            }
                        }
                )
            }

            // The session's head: its sport's tile on the leading side, then what it was, when, and
            // how it went against the plan (the athlete's call, 2026-11-29).
            HStack(alignment: .center, spacing: 14) {
                CliniqueSportTile(symbol: detail.type.symbolName, size: 56, sport: detail.type, isGlass: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(ActivitySheetReadout.title(sport: detail.type.label, title: detail.title))
                        .font(SharpitTypography.system(size: 22, weight: .semibold, relativeTo: .title2))
                        .tracking(-0.4)
                        .foregroundStyle(SharpitColor.foreground)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    momentLine
                    winPills
                    // Said once, here: the score and the way into its reading sit among the figures below.
                    if let verdict {
                        CliniqueStatusPill(verdict.label, status: ActivitySheetReadout.status(verdict))
                            .padding(.top, 4)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                if isMapExpanded {
                    onExpandToggle()
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 12)
            .padding(.top, clearsBackButton ? 56 : 0)

            if !course.isEmpty {
                SharpitSegmentedControl(
                    selection: Binding(get: { courseSelection }, set: { onSelectCourse($0) }),
                    options: TriathlonCourse.options(course).map { .init(value: $0.value, label: $0.label) }
                )
                .opacity(appeared ? 1 : 0)
            }

            if let track = TriathlonCourse.track(for: courseSelection, in: course) {
                TriathlonLegSections(track: track, race: detail)
                    .id(track.id)
                    .transition(courseTransition)
            } else {
                Group { overviewSections }
                    .transition(courseTransition)
            }
        }
        .padding(.horizontal, SharpitSpacing.pageInset)
        .padding(.top, SharpitSpacing.lg)
        .padding(.bottom, SharpitSpacing.lg + bottomInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Group {
                if clearsBackButton {
                    Color.clear
                } else {
                    // Drawn past its bottom edge, so pulling beyond the end never shows the map.
                    RoundedRectangle(cornerRadius: SharpitRadius.panel, style: .continuous)
                        .fill(SharpitElevatedColor.sheet)
                        .sharpitShadow(.panel)
                        .padding(.bottom, -800)
                }
            }
        )
        .environment(\.sharpitElevation, clearsBackButton ? .base : .sheet)
        .foregroundStyle(SharpitColor.foreground)
        .overlay(alignment: .top) {
            if showsConfetti { GuidedConfetti().frame(height: 700) }
        }
        .task(id: detail.id) { readWins() }
    }

    /// The day and the hour; when there is more (the end, the place, the weather), an info mark
    /// says it and the line opens it in a drawer (the athlete's call, 2026-12-04).
    @ViewBuilder
    private var momentLine: some View {
        let weather = detail.weather.map { V1ActivityWeather(rawValue: $0) }
        let text = Text(ActivitySheetReadout.moment(detail.date))
            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
            .foregroundStyle(SharpitColor.slate)
        if ActivityMomentReadout.hasMore(durationSec: detail.duration, weather: weather) {
            Button { showsMoment = true } label: {
                HStack(spacing: 6) {
                    text
                    Image(systemName: "info.circle")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityHint(String(localized: "Voir le lieu, la météo et l’heure de fin"))
            .sheet(isPresented: $showsMoment) {
                ActivityMomentSheet(rows: ActivityMomentReadout.rows(
                    date: detail.date, durationSec: detail.duration, weather: weather
                ))
            }
        } else {
            text
        }
    }

    /// What the session won: its records, its progress on the last of its sport. Gold for a record,
    /// the good status for a gain, neutral for a step back — said either way.
    @ViewBuilder
    private var winPills: some View {
        let record = ActivityWinsReadout.recordPill(recordWins)
        if record != nil || progressWin != nil {
            VStack(alignment: .leading, spacing: 6) {
                if let record {
                    Text(record)
                        .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote))
                        .foregroundStyle(SharpitColor.foreground)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 26)
                        .background(SharpitSportTone.hue(for: .bike).opacity(0.18), in: Capsule())
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
                if let progressWin {
                    CliniqueStatusPill(progressWin.text, status: progressWin.isBetter ? .good : .unknown)
                        .transition(.opacity)
                }
            }
            .padding(.top, 4)
        }
    }

    /// Reads the wins once the page is up; a fresh record bursts into confetti once on this iPhone.
    private func readWins() {
        let wins = ActivityWinsReadout.records(of: detail.id, in: RecordsClient().storedRecords())
        let list = ActivityClient().storedActivityPage(limit: 120) ?? []
        let previous = ActivityWinsReadout.previous(of: detail.id, type: detail.type, date: detail.date, in: list)
        let progress = ActivityWinsReadout.progress(
            type: detail.type, duration: detail.duration, distanceM: effectiveDistanceM,
            volumeKg: detail.strengthVolumeKg, previous: previous
        )
        withAnimation(SharpitMotion.gated(.spring(duration: 0.35, bounce: 0))) {
            recordWins = wins
            progressWin = progress
        }
        if ActivityWinsReadout.isFresh(wins), ActivityCelebrations.claim(detail.id) {
            SharpitHaptics.play(.success)
            showsConfetti = true
        }
    }

    /// The exercises that reach their best load ever, from the library the picker keeps.
    private var strengthRecords: Set<String> {
        ActivityWinsReadout.strengthRecords(detail.strengthSets) { name in
            StrengthLibraryStore.shared.history(of: name).flatMap { exercise in
                exercise.best.weightKg.map { ($0, exercise.sessions) }
            }
        }
    }

    /// A leg's reading slides up as it fades in; under Reduce Motion it only fades. Any other
    /// session never switches, and keeps the page's own arrival.
    private var courseTransition: AnyTransition {
        if course.isEmpty { return .identity }
        return reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12))
    }

    @ViewBuilder
    private var overviewSections: some View {
            if let goal = detail.goal {
                ActivityRaceHeader(goal: goal, result: raceResult, onValidate: onValidateGoal)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 1)), value: appeared)
            }

            metricGrid
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 12)
                .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 1)), value: appeared)

            readingCards
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 12)
                .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 2)), value: appeared)

            contextSection
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 12)
                .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 2)), value: appeared)

            if !reassessments.isEmpty {
                PainReassessmentSection(items: reassessments, onAnswer: onReassess)
                    .opacity(appeared ? 1 : 0)
                    .animation(SharpitMotion.reveal, value: reassessments)
            }

            if let adaptFocus {
                PostSessionAdaptRow { router.open(.adapt(focus: adaptFocus)) }
                    .opacity(appeared ? 1 : 0)
                    .transition(.opacity)
            }

            if detail.type == .strength, !strengthExercises.isEmpty {
                ActivityStrengthSection(exercises: strengthExercises, records: strengthRecords)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 3)), value: appeared)
            }

            if let analysis = detail.raceAnalysis {
                RaceAnalysisSections(analysis: analysis, showsTotal: detail.goal == nil, onOpenLeg: onOpenLeg)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 3)), value: appeared)
            } else if detail.type == .triathlon, !detail.multisportLegs.isEmpty {
                multisportLegsSection
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 3)), value: appeared)
            }

            if detail.narrativeAnalysis != nil || detail.type.supportsCoachAnalysis {
                coachAnalysis
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 4)), value: appeared)
            }

            if hasSessionSummaryData {
                sessionSummary
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 6)), value: appeared)
            }

            // The expert reading's technical layer (ADR 0006): absent otherwise, never teased.
            if isExpertReading, let analysis = streamPayload?.analysis,
               !ActivityTechnicalSection(analysis: analysis).isEmpty {
                ActivityTechnicalSection(analysis: analysis)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 6)), value: appeared)
            }

            if detail.type == .swim, detail.swimLengths.contains(where: \.active) {
                ActivitySwimSection(lengths: detail.swimLengths)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 7)), value: appeared)
            }

            if !splits.isEmpty {
                ActivitySplitsSection(
                    splits: splits,
                    tone: tone,
                    segmentDistance: detail.type.splitDistance
                )
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 12)
                    .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 7)), value: appeared)
            }

            if !availableChartMetrics.isEmpty {
                ActivityChartsSection(
                    samples: chartSamples,
                    metrics: availableChartMetrics,
                    selection: $selectedChartMetrics
                )
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 12)
                .animation(SharpitMotion.reveal.delay(SharpitMotion.staggerDelay(index: 8)), value: appeared)
            }
    }

    private var metricGrid: some View {
        ActivityHeroCard(
            metrics: ActivityHeroMetricData.compliance(detail.plannedSession?.analysis, open: onShowCompliance)
                + ActivityHeroMetricData.primary(
                    for: detail, distanceM: effectiveDistanceM, isExpertReading: isExpertReading,
                    withLoad: detail.loadImpact == nil
                ),
            hue: SharpitSportTone.hue(for: detail.type)
        )
    }

    /// The cards that colour the page: the load against the usual, the zones, the muscles.
    @ViewBuilder
    private var readingCards: some View {
        if let impact = detail.loadImpact, let load = detail.load {
            ActivityLoadImpactCard(impact: impact, load: load, isExpertReading: isExpertReading)
        }
        if let zones = heartZones {
            ActivityZonesCard(
                title: String(localized: "Zones cardio"),
                zones: zones,
                footnote: ActivityZoneReadout.methodLine(streamPayload?.analysis?.hr?.hrZoneMethod),
                unit: "bpm"
            )
        }
        if let zones = powerZones {
            ActivityZonesCard(title: String(localized: "Zones de puissance"), zones: zones, unit: "W")
        }
        if detail.type == .strength {
            let split = MuscleSplitReadout.split(detail.strengthSets)
            if !split.slices.isEmpty {
                ActivityMuscleSplitCard(split: split.slices, unit: split.unit)
            }
        }
    }

    private var heartZones: [V1ActivityAnalysis.Zone]? {
        let zones = ActivityTechnicalReadout.zones(streamPayload?.analysis?.hr?.zones)
        return zones.isEmpty ? nil : zones
    }

    private var powerZones: [V1ActivityAnalysis.Zone]? {
        let zones = ActivityTechnicalReadout.zones(streamPayload?.analysis?.power?.zones)
        return zones.isEmpty ? nil : zones
    }

    /// What the athlete said about the session and how it matched the plan. Both open a
    /// drawer, so both are drawn as raised tiles with a chevron — weather, which opens
    /// nothing, stays a flat chip below them.
    /// What the athlete said about the session and how it matched the plan, side by side:
    /// two short readouts share one row instead of each leaving half a line empty.
    private var contextSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            ActivitySectionHeader(title: String(localized: "Ta séance"))
            contextRow(
                String(localized: "Effort · Ressenti"),
                value: ActivitySheetReadout.feedback(rpe: detail.rpe, feeling: SessionFeeling(stored: detail.feeling)),
                action: onShowSubjective,
                symbol: "gauge.with.needle"
            )
            .accessibilityHint("Ouvre l'évaluation de la séance")
            if let sessionId = detail.plannedSession?.id, let tokenProvider {
                ActivityRoutinesSection(sessionId: sessionId, around: detail.date, tokenProvider: tokenProvider)
            }
            // A session done from a goal's plan belongs to that goal already: said, not asked.
            if detail.goal == nil, let prepared = detail.plannedSession?.goal {
                CliniqueDivider().padding(.leading, 54)
                contextRow(String(localized: "Prépare l'objectif"), value: prepared.title, action: nil, symbol: "flag.checkered")
            }
            if let planned = detail.plannedSession, planned.analysis == nil {
                CliniqueDivider().padding(.leading, 54)
                if planned.awaitsAnalysis(sessionDate: detail.date, duration: detail.duration) {
                    contextRow(String(localized: "Conformité au plan"), value: String(localized: "Calcul en cours…"), action: nil, symbol: "checkmark.seal")
                } else {
                    // Hours later it will not come by itself: the row asks for it.
                    contextRow(String(localized: "Conformité au plan"), value: String(localized: "Analyser"), action: planned.id.map { id in { onAnalyze(id) } }, symbol: "checkmark.seal")
                        .accessibilityHint("Demande au coach de lire la séance")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var verdict: SessionVerdict? {
        detail.plannedSession?.analysis?.verdict.flatMap(SessionVerdict.init(rawValue:))
    }

    private func contextRow(_ title: String, value: String, action: (() -> Void)?, symbol: String? = nil) -> some View {
        ActivityContextRow(title: title, value: value, action: action, symbol: symbol)
    }

    private var coachAnalysis: some View {
        VStack(alignment: .leading, spacing: 14) {
            ActivitySectionHeader(title: String(localized: "Analyse du coach"))
            if let narrative = detail.narrativeAnalysis {
                ActivityCoachReading(narrative: narrative)
            } else if narrativeNeedsPro {
                SharpitProTeaser(
                    title: String(localized: "Analyse de séance"),
                    message: String(localized: "Le coach lit cette séance : ce qui a marché, ce qui a coûté, ce que ça change pour la suite.")
                )
            } else {
                ActivityCoachAskRow(isBusy: isGeneratingNarrative, action: onGenerateNarrative)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The athlete's own words on the session; the figures all read in the head.
    private var sessionSummary: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            ActivitySectionHeader(title: String(localized: "Tes notes"))
            SharpitExpandableText(text: detail.notes ?? "")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hasSessionSummaryData: Bool {
        detail.notes?.isEmpty == false
    }

    private var strengthExercises: [StrengthExerciseReadout] {
        StrengthExerciseReadout.exercises(from: detail.strengthSets)
    }

    private var tone: Color {
        activityTone(detail.type)
    }

    private var availableChartMetrics: [ActivityChartMetric] {
        ActivityChartMetric.available(in: chartSamples, sport: detail.type)
    }

    /// The recording, with a pool swim's lengths laid over it: pace per 100 m and swolf.
    private var chartSamples: [V1ActivityStreamSample] {
        let samples = streamPayload?.samples ?? []
        return detail.type == .swim && !detail.swimLengths.isEmpty
            ? SwimReadout.samples(samples, lengths: detail.swimLengths)
            : samples
    }

    private var dateLabel: String {
        let formatter = DateFormatter()
        formatter.locale = AppLanguage.locale
        formatter.setLocalizedDateFormatFromTemplate("d MMMM yyyy")
        return formatter.string(from: detail.date)
    }

    private var distanceValue: String {
        guard let distanceM = effectiveDistanceM else { return "—" }
        return distanceM >= 1_000
            ? String(format: "%.1f", distanceM / 1_000) + " km"
            : "\(Int(distanceM.rounded())) m"
    }

    private var effectiveDistanceM: Double? {
        detail.distanceM ?? streamPayload?.stats?.totalDistance
    }

    private var raceResult: RaceResultModel? {
        RaceResultModel.make(
            durationSec: detail.duration,
            legs: detail.multisportLegs,
            targetPerformance: detail.goal?.targetPerformance
        )
    }

    private var multisportLegsSection: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SharpitEyebrow.title(String(localized: "Enchaînement"))
            let segments = RaceLegsTimeline.segments(detail.multisportLegs)
            if !segments.isEmpty {
                RaceLegsBar(segments: segments, compact: true)
            }
            VStack(spacing: 0) {
                ForEach(RaceAnalysisReadout.legRows(detail.multisportLegs)) { row in
                    RaceLegRowLink(row: row, onOpen: onOpenLeg)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var elevationValue: String {
        guard let elevationM = detail.elevationM else { return "—" }
        return "\(Int(elevationM.rounded())) m"
    }

    private var paceValue: String {
        let seconds = detail.paceSecPerKm ?? detail.avgPaceSecPer100m
        guard let seconds else { return "—" }
        if detail.type == .swim {
            return "\(Int(seconds / 60))'\(String(format: "%02d", Int(seconds.rounded()) % 60))\""
        }
        return "\(Int(seconds / 60))'\(String(format: "%02d", Int(seconds.rounded()) % 60))\""
    }

    private var heartRateValue: String {
        detail.avgHr.map { "\(Int($0.rounded()))" } ?? "—"
    }

    private var cadenceNumber: Double? {
        detail.cadence ?? detail.avgCadence
    }

    private var cadenceValue: String {
        cadenceNumber.map { "\(Int($0.rounded()))" } ?? "—"
    }

    private var cadenceLabel: String {
        String(localized: "Cadence")
    }

    private var caloriesValue: String {
        detail.calories.map { "\(Int($0.rounded()))" } ?? "—"
    }
}

private extension V1ActivityType {
    var supportsPotentialRoute: Bool {
        switch self {
        case .run, .bike, .hike, .triathlon:
            true
        case .swim, .strength, .other:
            false
        }
    }
}

extension V1ActivityType {
    /// Per-kilometre splits read one sport's pace; a triathlon's legs are read by leg instead.
    nonisolated var supportsSplits: Bool {
        switch self {
        case .run, .bike, .hike:
            true
        case .swim, .strength, .triathlon, .other:
            false
        }
    }

    /// Metres per split: a ride is read every 5 km.
    nonisolated var splitDistance: Double { self == .bike ? 5_000 : 1_000 }

    /// The sports the coach can read on request — the server answers 422 for the others.
    var supportsCoachAnalysis: Bool {
        switch self {
        case .run, .bike, .swim, .triathlon, .strength:
            true
        case .hike, .other:
            false
        }
    }
}

/// The goal a session was raced for, read against it: the goal, its format, and the final time
/// beside the aim.
private struct ActivityRaceHeader: View {
    let goal: V1ActivityGoal
    let result: RaceResultModel?
    var onValidate: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitEyebrow(String(localized: "Objectif"), systemImage: "flag.checkered")
            Text(goal.title)
                .font(SharpitTypography.cardTitle)
                .tracking(SharpitTypography.cardTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .lineLimit(2)
            if let line = detailLine {
                Text(line)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
            if let result {
                RaceTimeReadout(result: result)
            }
            switch goal.achieved {
            case true?:
                Label("Objectif atteint", systemImage: "checkmark.seal.fill")
                    .font(SharpitTypography.meta.weight(.semibold))
                    .foregroundStyle(SharpitColor.foreground)
            case false?:
                Button("Valider l'objectif", systemImage: "checkmark.circle", action: onValidate)
                    .font(SharpitTypography.meta.weight(.semibold))
                    .foregroundStyle(SharpitColor.primary)
                    .buttonStyle(.sharpitPressable)
            case nil:
                EmptyView()
            }
        }
        .padding(SharpitSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sharpitSurface(.panel)
        .accessibilityElement(children: .contain)
    }

    private var detailLine: String? {
        let clean = { (text: String?) in text?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfBlank }
        let parts = [clean(goal.raceFormat), clean(goal.targetPerformance).map { String(localized: "Objectif · \($0)") }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }
}

private extension String {
    var nilIfBlank: String? { isEmpty ? nil : self }
}

func activityTone(_ type: V1ActivityType) -> Color {
    SharpitSportTone.label(for: type)
}

nonisolated struct ActivitySplit: Identifiable, Equatable {
    let id: Int
    let distanceLabel: String
    let paceSeconds: Double
    let variation: Double
    let heartRate: Double?
    let elevationGain: Double
    let progress: Double

    static func make(
        samples: [V1ActivityStreamSample],
        totalDuration: Double?,
        segmentDistance: Double
    ) -> [ActivitySplit] {
        guard samples.count > 1 else { return [] }
        let ordered = samples.sorted { $0.d < $1.d }
        guard let totalDistance = ordered.last?.d, totalDistance >= 500 else { return [] }
        let overallPace = totalDuration.map { $0 / totalDistance * 1_000 }
            ?? duration(for: ordered.last!, after: ordered.first!) / totalDistance * 1_000
        guard overallPace > 0 else { return [] }

        let segmentCount = Int(ceil(totalDistance / segmentDistance))
        return (0..<segmentCount).compactMap { index in
            let startDistance = Double(index) * segmentDistance
            let endDistance = min(Double(index + 1) * segmentDistance, totalDistance)
            guard
                let start = sample(at: startDistance, in: ordered),
                let end = sample(at: endDistance, in: ordered),
                end.d > start.d,
                end.t > start.t
            else { return nil }

            let distance = end.d - start.d
            let pace = (end.t - start.t) / distance * 1_000
            let points = ordered.filter { $0.d >= start.d && $0.d <= end.d }
            let heartRates = points.compactMap(\.hr)
            let elevationGain = zip(points, points.dropFirst())
                .reduce(0) { result, pair in result + max(0, (pair.1.alt ?? pair.0.alt ?? 0) - (pair.0.alt ?? pair.1.alt ?? 0)) }

            return ActivitySplit(
                id: index,
                distanceLabel: endDistance - startDistance < segmentDistance
                    // Where the split ends, like the whole ones: « 13,8 km », not its own 3,8.
                    ? String(format: String(localized: "%.1f km"), endDistance / 1_000).replacingOccurrences(of: ".", with: ",")
                    : "\(Int(endDistance / 1_000)) km",
                paceSeconds: pace,
                variation: (pace / overallPace - 1) * 100,
                heartRate: heartRates.isEmpty ? nil : heartRates.reduce(0, +) / Double(heartRates.count),
                elevationGain: elevationGain,
                progress: max(0.16, min(1, overallPace / pace))
            )
        }
    }

    /// A ride reads in km/h (its 5 km segments); a run or a swim in pace per km.
    @MainActor func figure(segmentDistance: Double) -> String {
        guard segmentDistance >= 5_000, paceSeconds > 0 else { return ActivityFormat.pace(paceSeconds) }
        return "\(RaceAnalysisReadout.pace(3_600 / paceSeconds, .kmh)) km/h"
    }

    private static func sample(at distance: Double, in samples: [V1ActivityStreamSample]) -> V1ActivityStreamSample? {
        samples.min { abs($0.d - distance) < abs($1.d - distance) }
    }

    private static func duration(for end: V1ActivityStreamSample, after start: V1ActivityStreamSample) -> Double {
        max(0, end.t - start.t)
    }
}

/// The splits as a table: where each ends, its pace or speed, its heart rate, and how it sits
/// against the session's average — a pill when it was notably faster.
struct ActivitySplitsSection: View {
    let splits: [ActivitySplit]
    let tone: Color
    let segmentDistance: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ActivitySectionTitle(splits.count == 1 ? String(localized: "1 split") : String(localized: "\(splits.count) splits"))
                .padding(.bottom, 10)
            HStack(spacing: 0) {
                Text("Split").frame(width: 64, alignment: .leading)
                Text(segmentDistance >= 5_000 ? String(localized: "Vitesse") : String(localized: "Allure")).frame(width: 96, alignment: .leading)
                Text("FC")
                Spacer(minLength: 0)
                Text("Écart")
            }
            .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
            .foregroundStyle(SharpitColor.slate)
            .padding(.vertical, 6)
            .accessibilityHidden(true)
            ForEach(splits) { split in
                CliniqueDivider()
                row(split)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ split: ActivitySplit) -> some View {
        HStack(spacing: 0) {
            Text(split.distanceLabel)
                .frame(width: 64, alignment: .leading)
            Text(split.figure(segmentDistance: segmentDistance))
                .frame(width: 96, alignment: .leading)
            Text(split.heartRate.map { "\(Int($0.rounded()))" } ?? "—")
            Spacer(minLength: SharpitSpacing.xs)
            if split.variation <= -5 {
                CliniqueStatusPill(ActivitySheetReadout.variation(split.variation), status: .good)
            } else {
                Text(ActivitySheetReadout.variation(split.variation))
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .body, digits: true))
        .foregroundStyle(SharpitColor.foreground)
        .lineLimit(1)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

/// How the session's sheet words its head and its tables.
enum ActivitySheetReadout {
    static func status(_ verdict: SessionVerdict) -> CliniqueStatus {
        switch verdict {
        case .asPlanned: .good
        case .harder, .longer: .watch
        case .easier, .shorter: .unknown
        case .different: .alert
        }
    }

    /// « Course · Tempo 3 × 10 min »; the sport alone when the session has no name of its own.
    static func title(sport: String, title: String?) -> String {
        guard let title = title.named, title.localizedCaseInsensitiveCompare(sport) != .orderedSame else { return sport }
        return title.localizedCaseInsensitiveContains(sport) ? title : "\(sport) · \(title)"
    }

    /// « Jeudi 13 novembre · 18 h 05 »: the head says when; where and in what weather open in its
    /// drawer (`ActivityMomentSheet`).
    static func moment(_ date: Date, calendar: Calendar = .current) -> String {
        let day = date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).capitalizedFirst
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let clock = "\(parts.hour ?? 0) h \(String(format: "%02d", parts.minute ?? 0))"
        return [day, clock].joinedAsFacts()
    }

    /// « 7/10 · 4/5 », the effort then the feeling; « Noter » while neither is said.
    static func feedback(rpe: Double?, feeling: SessionFeeling?) -> String {
        let parts = [rpe.map { "\(Int($0.rounded()))/10" }, feeling.map { "\($0.rawValue)/5" }].compactMap { $0 }
        return parts.isEmpty ? String(localized: "Noter") : parts.joined(separator: " · ")
    }

    /// « −6 % », « +3 % », « = »: a split against the session's average.
    static func variation(_ percent: Double) -> String {
        let rounded = Int(percent.rounded())
        if rounded == 0 { return "=" }
        return rounded < 0 ? "−\(-rounded) %" : "+\(rounded) %"
    }
}

/// A line of « Ta séance »: what it is, its reading, and the way in when it opens something.
struct ActivityContextRow: View {
    let title: String
    let value: String
    let action: (() -> Void)?
    /// The line's glyph on a quiet round tile, as the page's other lines lead.
    var symbol: String? = nil

    var body: some View {
        let line = HStack(spacing: 14) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(width: 40, height: 40)
                    .background(SharpitColor.tile, in: Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                    .foregroundStyle(SharpitColor.slate)
                Text(value)
                    .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: SharpitSpacing.xs)
            if action != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SharpitColor.slate)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        if let action {
            Button(action: action) { line }.buttonStyle(.sharpitPressable)
        } else {
            line.accessibilityElement(children: .combine)
        }
    }
}

/// A section's name on the session's sheet.
struct ActivitySectionTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(SharpitTypography.sectionTitle)
            .tracking(SharpitTypography.sectionTitleTracking)
            .foregroundStyle(SharpitColor.foreground)
            .accessibilityAddTraits(.isHeader)
    }
}

enum ActivityChartMetric: String, CaseIterable, Identifiable {
    case heartRate
    case pace
    case power
    case elevation
    case cadence
    /// A pool swim's pace per 100 m and swolf, from its lengths (the watch's FIT).
    case swimPace
    case swolf

    var id: String { rawValue }

    var label: String {
        switch self {
        case .heartRate: String(localized: "FC")
        case .pace: String(localized: "Allure")
        case .power: String(localized: "Puissance")
        case .elevation: String(localized: "Dénivelé")
        case .cadence: String(localized: "Cadence")
        case .swimPace: String(localized: "Allure")
        case .swolf: String(localized: "Swolf")
        }
    }

    var unit: String {
        switch self {
        case .heartRate: "BPM"
        case .pace: "min/km"
        case .power: "W"
        case .elevation: "m"
        case .cadence: "SPM"
        case .swimPace: "/100 m"
        case .swolf: ""
        }
    }

    func value(for sample: V1ActivityStreamSample) -> Double? {
        switch self {
        case .heartRate:
            return sample.hr
        case .pace:
            guard let speed = sample.speed, speed > 0.2 else { return nil }
            return 1_000 / speed
        case .power:
            return sample.watts
        case .elevation:
            return sample.alt
        case .cadence:
            return sample.cadence
        case .swimPace:
            guard let speed = sample.speed, speed > 0.2 else { return nil }
            return 100 / speed
        case .swolf:
            return sample.swolf
        }
    }

    /// The measures a recording carries; a swim reads its pace per 100 m, never per kilometre.
    static func available(in samples: [V1ActivityStreamSample], sport: V1ActivityType? = nil) -> [ActivityChartMetric] {
        let excluded: Set<ActivityChartMetric> = sport == .swim ? [.pace] : [.swimPace, .swolf]
        return allCases.filter { metric in !excluded.contains(metric) && samples.contains { metric.value(for: $0) != nil } }
    }

    func formatted(_ value: Double) -> String {
        switch self {
        case .pace:
            return ActivityFormat.pace(value)
        case .swimPace:
            return ActivityFormat.paceClock(value)
        case .heartRate, .power, .elevation, .cadence, .swolf:
            return "\(Int(value.rounded()))"
        }
    }
}

struct ActivityHeroMetricData: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let unit: String?
    /// Set when the figure opens its own reading: the cell is then a button.
    var action: (() -> Void)? = nil
    /// The figure's glyph on the hero card, in the sport's hue.
    var symbol: String? = nil
}

extension ActivityHeroMetricData {
    /// How the session matched the plan, first among its figures: the score opens its reading.
    static func compliance(_ analysis: V1PlannedSessionAnalysis?, open: @escaping () -> Void) -> [ActivityHeroMetricData] {
        guard let score = analysis?.complianceScore else { return [] }
        return [.init(label: String(localized: "Conformité"), value: "\(Int(score.rounded()))", unit: "/ 100", action: open, symbol: "checkmark.seal")]
    }

    /// « Résumé de séance »: what the session was, then what it cost (ADR 0006). `withLoad` false
    /// when the load has its own card (`ActivityLoadImpactCard`).
    static func primary(for detail: V1ActivityDetail, distanceM: Double?, isExpertReading: Bool, withLoad: Bool = true) -> [ActivityHeroMetricData] {
        var metrics: [ActivityHeroMetricData] = []
        if let duration = detail.duration { metrics.append(.init(label: String(localized: "Durée"), value: ActivityFormat.duration(duration), unit: nil, symbol: "clock")) }
        if detail.type == .strength {
            if !detail.strengthSets.isEmpty { metrics.append(.init(label: String(localized: "Séries"), value: "\(detail.strengthSetCount)", unit: nil, symbol: "square.stack.3d.up")) }
            if let volume = detail.strengthVolumeKg { metrics.append(.init(label: String(localized: "Volume"), value: "\(Int(volume.rounded()))", unit: "kg", symbol: "scalemass")) }
        } else if let distance = distanceM {
            metrics.append(.init(label: String(localized: "Distance"), value: distance >= 1_000 ? String(format: "%.1f", distance / 1_000).replacingOccurrences(of: ".", with: ",") : "\(Int(distance.rounded()))", unit: distance >= 1_000 ? "km" : "m", symbol: "point.topleft.down.to.point.bottomright.curvepath"))
        }
        if detail.type == .swim, let pace = detail.avgPaceSecPer100m {
            metrics.append(.init(label: String(localized: "Allure"), value: ActivityFormat.paceClock(pace), unit: "/100 m", symbol: "speedometer"))
        } else if detail.type == .bike, let distance = distanceM, let duration = detail.duration, duration > 0 {
            // A ride reads in km/h, never as a pace per km.
            metrics.append(.init(label: String(localized: "Vitesse"), value: ActivityFormat.speedKmh(distanceM: distance, duration: duration), unit: "km/h", symbol: "speedometer"))
        } else if detail.type != .strength, let pace = detail.paceSecPerKm {
            metrics.append(.init(label: String(localized: "Allure"), value: ActivityFormat.paceClock(pace), unit: "/km", symbol: "speedometer"))
        }
        if detail.type == .swim {
            if let sets = detail.swimSets { metrics.append(.init(label: String(localized: "Séries"), value: "\(Int(sets.rounded()))", unit: nil, symbol: "square.stack.3d.up")) }
            if let swolf = detail.swolf { metrics.append(.init(label: String(localized: "Swolf"), value: "\(Int(swolf.rounded()))", unit: nil, symbol: "water.waves")) }
        }
        if let heartRate = detail.avgHr, heartRate > 0 {
            metrics.append(.init(label: String(localized: "FC moyenne"), value: "\(Int(heartRate.rounded()))", unit: "bpm", symbol: "heart.fill"))
        }
        if let power = detail.avgPower, power > 0 {
            metrics.append(.init(label: String(localized: "Puissance"), value: "\(Int(power.rounded()))", unit: "W", symbol: "bolt.fill"))
        }
        if let elevation = detail.elevationM, detail.type != .swim && detail.type != .strength {
            metrics.append(.init(label: String(localized: "Dénivelé"), value: "\(Int(elevation.rounded()))", unit: "m", symbol: "mountain.2"))
        }
        if let calories = detail.calories, calories > 0 {
            metrics.append(.init(label: String(localized: "Calories"), value: "\(Int(calories.rounded()))", unit: "kcal", symbol: "flame"))
        }
        // Last, because it is what the session cost rather than what it was (ADR 0006).
        if withLoad, let load = detail.load, load > 0 {
            metrics.append(.init(
                label: isExpertReading ? "TSS" : String(localized: "Charge"),
                value: "\(Int(load.rounded()))",
                unit: nil,
                symbol: "gauge.with.needle"
            ))
        }
        return metrics
    }
}

/// A session's figures between two hairlines, three to a row: the name over the value and its
/// unit. Given a title, it reads as a section of its own.
struct ActivityMetricGrid: View {
    var title: String? = nil
    let metrics: [ActivityHeroMetricData]

    private var rows: [[ActivityHeroMetricData]] {
        stride(from: 0, to: metrics.count, by: 3).map { Array(metrics[$0..<min($0 + 3, metrics.count)]) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                ActivitySectionTitle(title).padding(.bottom, 10)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                CliniqueDivider()
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(row.enumerated()), id: \.element.id) { index, metric in
                        if index > 0 {
                            Rectangle().fill(SharpitColor.divider).frame(width: 1).accessibilityHidden(true)
                        }
                        if let action = metric.action {
                            Button(action: action) { figure(metric).contentShape(.rect) }
                                .buttonStyle(.sharpitPressable)
                                .accessibilityHint("Ouvre le détail")
                        } else {
                            figure(metric)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 16)
            }
            CliniqueDivider()
        }
    }

    private func figure(_ metric: ActivityHeroMetricData) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                Text(metric.label)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                    .foregroundStyle(SharpitColor.slate)
                    .lineLimit(1)
                if metric.action != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
            }
            (Text(metric.value)
                .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3, digits: true))
                .foregroundStyle(SharpitColor.foreground)
                + Text(metric.unit.map { " \($0)" } ?? "")
                .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                .foregroundStyle(SharpitColor.slate))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SharpitSpacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

private func computeRouteRegion(for route: [V1ActivityCoordinate]) -> MKCoordinateRegion {
    let coordinates = route.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    let latitudes = coordinates.map(\.latitude)
    let longitudes = coordinates.map(\.longitude)
    guard
        let minLatitude = latitudes.min(),
        let maxLatitude = latitudes.max(),
        let minLongitude = longitudes.min(),
        let maxLongitude = longitudes.max()
    else {
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 45.764, longitude: 4.835),
            span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
        )
    }

    return MKCoordinateRegion(
        center: CLLocationCoordinate2D(
            latitude: (minLatitude + maxLatitude) / 2,
            longitude: (minLongitude + maxLongitude) / 2
        ),
        span: MKCoordinateSpan(
            latitudeDelta: max(maxLatitude - minLatitude, 0.008) * 1.35,
            longitudeDelta: max(maxLongitude - minLongitude, 0.008) * 1.35
        )
    )
}

private struct ActivityRouteHero: View {
    let route: [V1ActivityCoordinate]
    let tone: Color
    var isExpanded: Bool = false
    /// The scope the screen's own compass and pitch toggle read; the map draws none itself.
    let mapScope: Namespace.ID
    @Binding var position: MapCameraPosition
    @Binding var isOffRoute: Bool
    @Binding var camera: MapCamera?
    var mapStyle: MapStyle = .standard(elevation: .realistic)
    /// When set, the route is drawn stretch by stretch in its intensity's tone.
    var intensity: RouteIntensity? = nil
    /// While it plays or pauses, only the part already travelled is drawn, over a faint route.
    var replay: RouteReplay? = nil
    /// A triathlon's legs, each drawn in its sport's colour; the selected one stays bright.
    var course: [TriathlonLegTrack] = []
    var courseSelection: TriathlonSelection = .overview
    /// Where the camera opens instead of the route's own region.
    var initialRegion: MKCoordinateRegion? = nil

    private var coordinates: [CLLocationCoordinate2D] {
        route.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }

    private var replayProgress: Double? { replay?.progress }

    private var drawnRoute: [V1ActivityCoordinate] {
        replayProgress.map { RouteReplayPath.prefix(route, progress: $0) } ?? route
    }

    private var drawnSegments: [RouteIntensity.Segment] {
        guard let intensity else { return [] }
        return replayProgress.map { RouteReplayPath.prefix(intensity.segments, progress: $0) } ?? intensity.segments
    }

    private var replayHead: CLLocationCoordinate2D? {
        guard replayProgress != nil, let head = drawnRoute.last else { return nil }
        return CLLocationCoordinate2D(latitude: head.latitude, longitude: head.longitude)
    }

    private var region: MKCoordinateRegion {
        computeRouteRegion(for: route)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Map(position: $position, interactionModes: isExpanded ? .all : [], scope: mapScope) {
                if replayProgress != nil {
                    MapPolyline(coordinates: coordinates)
                        .stroke(SharpitColor.slate.opacity(0.35), lineWidth: 5)
                }
                if intensity != nil {
                    ForEach(Array(drawnSegments.enumerated()), id: \.offset) { _, segment in
                        MapPolyline(coordinates: segment.coordinates.map {
                            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                        })
                        .stroke(SharpitZoneTone.color(segment.level), lineWidth: 5)
                    }
                } else if replayProgress == nil, !course.isEmpty {
                    ForEach(courseLayers) { track in
                        let isSelected = courseSelection == .leg(track.id)
                        MapPolyline(coordinates: track.route.map {
                            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                        })
                        .stroke(
                            courseColor(track).opacity(courseSelection == .overview || isSelected ? 1 : 0.3),
                            lineWidth: isSelected ? 6 : 5
                        )
                    }
                } else {
                    MapPolyline(coordinates: drawnRoute.map {
                        CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                    })
                    .stroke(tone, lineWidth: 5)
                }
                if let start = coordinates.first {
                    Annotation(String(localized: "Départ"), coordinate: start) {
                        RoutePointMarker(color: .white, stroke: tone)
                    }
                }
                if let finish = coordinates.last {
                    Annotation(String(localized: "Arrivée"), coordinate: finish) {
                        RoutePointMarker(color: tone, stroke: .white)
                    }
                }
                if let head = replayHead {
                    Annotation("", coordinate: head) {
                        Circle()
                            .fill(tone)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().stroke(.white, lineWidth: 3))
                            .shadow(color: .black.opacity(0.25), radius: 3)
                    }
                }
            }
            .mapStyle(mapStyle)
            .mapControls {}
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(isExpanded)
            .onMapCameraChange(frequency: .onEnd) { context in
                camera = context.camera
                let off = isExpanded && RouteFraming.isOffRoute(visible: context.region, route: route)
                if off != isOffRoute {
                    withAnimation(SharpitMotion.selection) { isOffRoute = off }
                }
            }

        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: .horizontal)
        .accessibilityElement(children: isExpanded ? .contain : .ignore)
        .accessibilityLabel("Tracé GPS de l’activité, \(route.count) points")
        .onAppear {
            if !route.isEmpty {
                position = .region(initialRegion ?? region)
            }
        }
    }

    /// The selected leg last, so it is drawn over the legs it crosses.
    private var courseLayers: [TriathlonLegTrack] {
        course.filter { $0.route.count > 1 }
            .sorted { (courseSelection == .leg($0.id) ? 1 : 0) < (courseSelection == .leg($1.id) ? 1 : 0) }
    }

    private func courseColor(_ track: TriathlonLegTrack) -> Color {
        track.segment.sport.map { SharpitSportTone.accent(for: $0) } ?? SharpitColor.slate
    }
}

private struct ActivityRouteLoadingSurface: View {
    var body: some View {
        ZStack {
            SharpitColor.tile
            LinearGradient(
                colors: [.clear, SharpitColor.divider],
                startPoint: .top,
                endPoint: .bottom
            )
            ProgressView()
                .tint(.secondary)
                .accessibilityLabel("Chargement de la carte")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Carte en cours de chargement")
    }
}

private struct RoutePointMarker: View {
    let color: Color
    let stroke: Color

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 13, height: 13)
            .overlay(Circle().stroke(stroke, lineWidth: 3))
            .shadow(color: .black.opacity(0.2), radius: 3)
    }
}

private struct ActivityDetailLoading: View {
    let viewportHeight: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(SharpitColor.tile)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            LinearGradient(
                colors: [.clear, SharpitColor.divider],
                startPoint: .top,
                endPoint: .bottom
            )

            ScrollView {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: viewportHeight * 0.62)

                    ActivityDetailLoadingSheet()
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityLabel("Chargement du détail")
    }
}

private struct ActivityDetailLoadingSheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.section) {
            HStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(SharpitColor.tile)
                    .frame(width: 124, height: 16)
                Spacer()
                RoundedRectangle(cornerRadius: 8)
                    .fill(SharpitColor.tile)
                    .frame(width: 104, height: 16)
            }

            RoundedRectangle(cornerRadius: 10)
                .fill(SharpitColor.tile)
                .frame(maxWidth: 300, minHeight: 40)

            HStack(spacing: SharpitSpacing.xxs) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: SharpitSpacing.cardRadius)
                        .fill(SharpitColor.tile)
                        .frame(height: 92)
                }
            }

            RoundedRectangle(cornerRadius: SharpitSpacing.cardRadius)
                .fill(SharpitColor.tile)
                .frame(height: 156)

            HStack(spacing: SharpitSpacing.xxs) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: SharpitSpacing.cardRadius)
                        .fill(SharpitColor.tile)
                        .frame(height: 92)
                }
            }
        }
        .padding(.horizontal, SharpitSpacing.pageInset)
        .padding(.top, SharpitSpacing.lg)
        .padding(.bottom, SharpitSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: SharpitRadius.panel, style: .continuous)
                .fill(SharpitElevatedColor.sheet)
                .sharpitShadow(.panel)
        )
        .environment(\.sharpitElevation, .sheet)
        .redacted(reason: .placeholder)
    }
}

/// The expanded map's card, floating at its foot: the replay, the session and its figures, what
/// the route's colours span, and what colours it. The session's name closes the map.
struct ActivityMapCard: View {
    let detail: V1ActivityDetail
    let intensity: RouteIntensity?
    let colourings: [RouteColouring]
    @Binding var colouring: RouteColouring
    let replaySymbol: String
    let replayLabel: String
    let onReplay: () -> Void
    let onDetails: () -> Void

    private var usesPace: Bool { detail.type == .run }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Button(action: onReplay) {
                    Image(systemName: replaySymbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(SharpitColor.primaryForeground)
                        .frame(width: 48, height: 48)
                        .background(SharpitColor.primary, in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel(replayLabel)
                Button(action: onDetails) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(detail.title ?? detail.type.label)
                            .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .headline))
                            .foregroundStyle(SharpitColor.foreground)
                            .lineLimit(1)
                        Text(ActivityMapReadout.figures(distanceM: detail.distanceM, duration: detail.duration, elevationM: detail.elevationM))
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Affiche les détails de la séance")
            }
            if let intensity {
                VStack(spacing: 8) {
                    HStack {
                        Text(intensity.metric == .speed && usesPace ? String(localized: "Allure") : intensity.metric.label)
                        Spacer(minLength: SharpitSpacing.xs)
                        Text(intensity.rangeText(asPace: usesPace))
                            .monospacedDigit()
                    }
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    HStack(spacing: 3) {
                        ForEach(0..<RouteIntensity.levels, id: \.self) { level in
                            Capsule().fill(SharpitZoneTone.color(level)).frame(height: 6)
                        }
                    }
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
            if !colourings.isEmpty {
                SharpitSegmentedControl(
                    selection: $colouring,
                    options: colourings.map { .init(value: $0, label: ActivityMapReadout.label($0, usesPace: usesPace)) }
                )
            }
        }
        .padding(16)
        .background(SharpitColor.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .sharpitShadow(.panel)
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }
}

/// The words of the expanded map's card.
enum ActivityMapReadout {
    /// « 12,4 km · 58 min · 68 m de dénivelé », each part only when the session carries it.
    static func figures(distanceM: Double?, duration: Double?, elevationM: Double?) -> String {
        var parts: [String] = []
        if let distanceM, distanceM > 0 {
            parts.append(distanceM >= 1_000
                ? String(format: "%.1f km", distanceM / 1_000).replacingOccurrences(of: ".", with: ",")
                : "\(Int(distanceM.rounded())) m")
        }
        if let duration, duration > 0 {
            parts.append(ActivityFormat.duration(duration))
        }
        if let elevationM, elevationM >= 1 {
            parts.append(String(localized: "\(Int(elevationM.rounded())) m de dénivelé"))
        }
        return parts.joined(separator: " · ")
    }

    static func label(_ colouring: RouteColouring, usesPace: Bool) -> String {
        switch colouring {
        case .heartRate: String(localized: "Cardio")
        case .speed: usesPace ? String(localized: "Allure") : String(localized: "Vitesse")
        case .plain: String(localized: "Uni")
        }
    }
}
