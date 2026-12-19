import Charts
import SwiftUI

// MARK: - Tints

extension V1SensitiveZone.Strategy {
    /// Signal colours only: what the zone does to the plan is a state.
    var tint: Color {
        switch self {
        case .protect: SharpitColor.signalRisk
        case .progressive: SharpitColor.signalCaution
        case .correct: SharpitColor.primary
        case .relapseWatch: SharpitColor.signalNeutral
        case .none: SharpitColor.slate
        }
    }

    var symbol: String {
        switch self {
        case .protect: "shield.lefthalf.filled"
        case .progressive: "chart.line.uptrend.xyaxis"
        case .correct: "figure.cooldown"
        case .relapseWatch: "eye"
        case .none: "minus.circle"
        }
    }
}

enum ZoneSeverityTint {
    static func color(_ severity: Int?) -> Color {
        guard let severity else { return SharpitColor.slate }
        if severity == 0 { return SharpitColor.foreground }
        if severity >= 7 { return SharpitColor.signalRisk }
        return severity >= 4 ? SharpitColor.signalCaution : SharpitColor.foreground
    }

    static func caption(_ severity: Int) -> String {
        switch severity {
        case 0: String(localized: "Aucune douleur")
        case 1...3: String(localized: "Légère")
        case 4...6: String(localized: "Modérée")
        case 7...9: String(localized: "Forte")
        default: String(localized: "Insupportable")
        }
    }
}

// MARK: - Santé entry

/// Santé's way in: what the open zones do to the plan, and the question owed, if any.
struct SensitiveZonesCard: View {
    let store: SensitiveZonesStore

    var body: some View {
        NavigationLink {
            SensitiveZonesView(store: store)
        } label: {
            SanteLinkRow(
                title: String(localized: "Zones sensibles"),
                detail: store.zones.flatMap { SensitiveZoneReadout.summary($0.zones) }
                    ?? String(localized: "Une douleur, une blessure, une posture à corriger : déclare-la."),
                status: store.zones.flatMap { SensitiveZoneReadout.prompt($0.zones) }.map { _ in String(localized: "Point à faire") }
            )
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Ouvre tes zones sensibles")
    }
}

// MARK: - List

/// Every declared zone, on its mock-up (iOS ADR 0078): the question owed, answered on the card
/// itself; the open zones with their curve and figure; the resolved ones; the body; and
/// « Signaler une zone » floating in glass at the foot.
struct SensitiveZonesView: View {
    let store: SensitiveZonesStore
    @State private var isDeclaring = false
    @State private var checkingIn: ZoneCheckinRequest?
    @State private var resolving: V1SensitiveZone?

    var body: some View {
        Group {
            switch store.phase {
            case .unauthorized:
                SharpitStateMessage.sessionExpired()
            case .failed(let message):
                SharpitStateMessage.failed(message) { Task { await store.load() } }
            case .loading, .loaded:
                content
            }
        }
        .cliniqueSheet(wash: .neutral, height: 240)
        .navigationTitle("Zones sensibles")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("") } }
        .sheet(isPresented: $isDeclaring) {
            SensitiveZoneFormSheet(
                draft: SensitiveZoneDraft(),
                bodyParts: store.zones?.bodyParts ?? [],
                figure: store.figure,
                isNew: true
            ) { draft in
                await store.declare(draft)
            }
        }
        .sheet(item: $checkingIn) { request in
            ZoneCheckinSheet(zone: request.zone, sessions: store.recentSessions, start: request.start) { draft in
                await store.checkin(request.zone, draft)
            }
        }
        .sheet(item: $resolving) { zone in
            ZoneResolveSheet(zone: zone) {
                await store.setStatus(zone, to: "RESOLVED")
            } onNotYet: {
                checkingIn = ZoneCheckinRequest(zone: zone)
            }
        }
        .task { await store.load() }
    }

    @ViewBuilder
    private var content: some View {
        let zones = store.zones ?? V1SensitiveZones()
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Zones sensibles")
                        .font(SharpitTypography.system(size: 32, weight: .semibold, relativeTo: .largeTitle))
                        .tracking(-0.6)
                        .foregroundStyle(SharpitColor.foreground)
                        .accessibilityAddTraits(.isHeader)
                    Text(SensitiveZoneReadout.count(open: zones.open.count, resolved: zones.resolved.count))
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                }
                if zones.zones.isEmpty {
                    emptyState
                } else {
                    question(zones.open)
                    group(String(localized: "Ouvertes"), zones.open)
                    group(String(localized: "Résolues"), zones.resolved)
                    if zones.open.contains(where: { SensitiveZoneBody.isOnMap($0.bodyPart) }) {
                        SensitiveZonesBodyOverview(zones: zones.open, figure: store.figure)
                    }
                }
                Text("Indicateur Sharpit pour adapter tes séances, pas un avis médical.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, 120)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .refreshable { await store.load() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                isDeclaring = true
            } label: {
                Label("Signaler une zone", systemImage: "plus")
                    .font(SharpitTypography.bodyEmphasis)
                    .padding(.horizontal, SharpitSpacing.sm)
                    .frame(minHeight: 30)
            }
            .sharpitGlassButton(prominent: true)
            .tint(SharpitColor.foreground)
            .padding(.bottom, SharpitSpacing.sm)
        }
    }

    /// The one question owed now, answered on the card: a touch on the staircase opens the
    /// check-in with that figure; a zone quiet long enough is offered closing.
    @ViewBuilder
    private func question(_ open: [V1SensitiveZone]) -> some View {
        if let zone = open.first(where: \.resolutionSuggested) {
            VStack(alignment: .leading, spacing: 12) {
                Text("« \(zone.title) » ne fait plus mal")
                    .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("C'est résolu ?") { resolving = zone }
                        .buttonStyle(CliniqueButtonStyle(kind: .primary))
                    Button("Faire le point") { checkingIn = ZoneCheckinRequest(zone: zone) }
                        .buttonStyle(CliniqueButtonStyle(kind: .outline))
                }
            }
            .cliniqueCard()
        } else if let zone = open.first(where: { $0.followUpQuestion != nil }) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(zone.followUpQuestion ?? "")
                        .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body))
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: SharpitSpacing.xs)
                    if let last = zone.readings.last?.severity {
                        Text("dernier \(last)")
                            .font(SharpitTypography.meta)
                            .monospacedDigit()
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
                CliniqueScale(
                    title: String(localized: "Touche ta note"),
                    values: Array(0...10),
                    selection: nil,
                    word: ZoneSeverityTint.caption,
                    ends: (String(localized: "Aucune"), String(localized: "Insupportable")),
                    hue: CliniqueScaleHue.pain,
                    style: .compact
                ) { value in
                    checkingIn = ZoneCheckinRequest(zone: zone, start: ZoneCheckinDraft(severity: value))
                }
            }
            .cliniqueCard()
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ zones: [V1SensitiveZone]) -> some View {
        if !zones.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SanteSectionTitle(title)
                ForEach(zones) { zone in
                    if zone != zones.first { CliniqueDivider() }
                    NavigationLink {
                        SensitiveZoneDetailView(store: store, zoneId: zone.id)
                    } label: {
                        SensitiveZoneRow(zone: zone)
                    }
                    .buttonStyle(.sharpitPressable)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Aucune zone déclarée")
                .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body))
                .foregroundStyle(SharpitColor.foreground)
            Text("Déclare une douleur ou une blessure : le plan évite de la charger. Une posture ou un manque de mobilité : le renfo la travaille.")
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cliniqueCard()
    }
}

/// A check-in to open: the zone, and what was already answered (a figure touched on the card).
struct ZoneCheckinRequest: Identifiable {
    let zone: V1SensitiveZone
    var start = ZoneCheckinDraft()
    var id: String { zone.id }
}

extension V1SensitiveZone.Strategy {
    /// The status a strategy reads as on a pill.
    var status: CliniqueStatus {
        switch self {
        case .protect: .protect
        case .progressive: .watch
        case .correct: .good
        case .relapseWatch, .none: .unknown
        }
    }
}

/// Where a zone's pain is going, from its readings of the last two weeks.
nonisolated enum ZoneTrendReadout {
    enum Direction: Equatable { case down, up, steady }

    struct Trend: Equatable {
        let direction: Direction
        let from: Int
        let to: Int
        let days: Int
    }

    static func trend(_ readings: [V1ZoneTimelineEntry], now: Date = Date()) -> Trend? {
        let since = now.addingTimeInterval(-14 * 86_400)
        let recent = readings.filter { $0.date >= since && $0.severity != nil }
        guard let first = recent.first, let last = recent.last, first.id != last.id,
              let from = first.severity, let to = last.severity else { return nil }
        let days = max(1, Calendar.current.dateComponents([.day], from: first.date, to: last.date).day ?? 1)
        let direction: Direction = to < from ? .down : to > from ? .up : .steady
        return Trend(direction: direction, from: from, to: to, days: days)
    }

    static func word(_ direction: Direction) -> String {
        switch direction {
        case .down: String(localized: "En baisse")
        case .up: String(localized: "En hausse")
        case .steady: String(localized: "Stable")
        }
    }
}

/// One zone in the list: a dot in what the plan does with it, its name over its kind and trend,
/// its curve and its figure — or, resolved, a check and when.
private struct SensitiveZoneRow: View {
    let zone: V1SensitiveZone

    var body: some View {
        if zone.isResolved {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SharpitColor.statusGoodMark)
                    .frame(width: 8)
                    .accessibilityHidden(true)
                Text(zone.title)
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .body))
                    .foregroundStyle(SharpitColor.slate)
                Spacer(minLength: SharpitSpacing.xs)
                Text(SensitiveZoneReadout.resolved(zone.resolvedAt))
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote, digits: true))
                    .foregroundStyle(SharpitColor.slate)
            }
            .padding(.vertical, 14)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 12) {
                Circle()
                    .fill(zone.strategy.tint)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(zone.title)
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .body))
                        .foregroundStyle(SharpitColor.foreground)
                        .multilineTextAlignment(.leading)
                    Text(detail)
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
                        .foregroundStyle(zone.alarm == nil ? SharpitColor.slate : SharpitColor.signalCaution)
                        .lineLimit(1)
                }
                Spacer(minLength: SharpitSpacing.xs)
                ZoneSparkline(readings: zone.readings, tint: zone.strategy.tint)
                Text(zone.severity.map(String.init) ?? "—")
                    .font(SharpitTypography.system(size: 22, weight: .semibold, relativeTo: .title3, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                    + Text("/10")
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .footnote))
                    .foregroundStyle(SharpitColor.slate)
            }
            .padding(.vertical, 14)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
    }

    private var detail: String {
        if zone.alarm != nil { return zone.strategyLabel }
        guard let trend = ZoneTrendReadout.trend(zone.readings) else { return "\(zone.categoryLabel) · \(zone.strategyLabel.lowercased())" }
        let word = ZoneTrendReadout.word(trend.direction).lowercased()
        return "\(zone.categoryLabel) · \(word)"
    }
}

/// The last readings as a small line ending on a dot.
private struct ZoneSparkline: View {
    let readings: [V1ZoneTimelineEntry]
    let tint: Color

    var body: some View {
        let points = Array(readings.suffix(8))
        if points.count >= 2 {
            Chart(points) { entry in
                LineMark(x: .value("d", entry.date), y: .value("v", entry.severity ?? 0))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                if entry.id == points.last?.id {
                    PointMark(x: .value("d", entry.date), y: .value("v", entry.severity ?? 0))
                        .foregroundStyle(tint)
                        .symbolSize(24)
                }
            }
            .chartYScale(domain: 0...10)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(width: 56, height: 24)
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Detail

/// One zone, followed (iOS ADR 0078): the place and the figure where it stands, its curve against
/// the line the coach lightens above, what the plan does with it — a said moment named when it
/// decided —, every point with when it was felt, « Faire le point » floating in glass, and the rest
/// (edit, under watch, resolved, delete) behind « … ».
struct SensitiveZoneDetailView: View {
    let store: SensitiveZonesStore
    let zoneId: String

    @State private var isEditing = false
    @State private var checkingIn: ZoneCheckinRequest?
    @State private var resolving: V1SensitiveZone?
    @State private var confirmsDelete = false
    @State private var showsAll = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let zone = store.zone(zoneId) {
                detail(zone)
            } else {
                SharpitStateMessage.notFound(
                    String(localized: "Zone introuvable"),
                    detail: String(localized: "Elle a peut-être été supprimée.")
                )
            }
        }
        .background(SharpitColor.card)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detail(_ zone: V1SensitiveZone) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header(zone)
                if let error = store.saveError {
                    Text(error)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                }
                standing(zone)
                if zone.readings.count >= 2 {
                    ZoneDetailChart(readings: zone.readings)
                }
                plan(zone)
                points(zone)
                if let description = zone.description, !description.isEmpty {
                    VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                        SanteSectionTitle(String(localized: "Notes"))
                        Text(description)
                            .font(SharpitTypography.body)
                            .foregroundStyle(SharpitColor.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, 120)
        }
        .refreshable { await store.load() }
        .safeAreaInset(edge: .bottom, spacing: 0) { dock(zone) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { menu(zone) }
        }
        .sheet(isPresented: $isEditing) {
            SensitiveZoneFormSheet(
                draft: SensitiveZoneDraft(zone: zone, offered: store.zones?.bodyParts ?? []),
                bodyParts: store.zones?.bodyParts ?? [],
                figure: store.figure,
                isNew: false,
                onSave: { draft in await store.update(zone, with: draft) },
                onDelete: {
                    let deleted = await store.delete(zone)
                    if deleted { dismiss() }
                    return deleted
                }
            )
        }
        .sheet(item: $checkingIn) { request in
            ZoneCheckinSheet(zone: request.zone, sessions: store.recentSessions, start: request.start) { draft in
                await store.checkin(request.zone, draft)
            }
        }
        .sheet(item: $resolving) { zone in
            ZoneResolveSheet(zone: zone) {
                await store.setStatus(zone, to: "RESOLVED")
            } onNotYet: {
                checkingIn = ZoneCheckinRequest(zone: zone)
            }
        }
        .confirmationDialog(
            String(localized: "Supprimer « \(zone.title) » ?"),
            isPresented: $confirmsDelete,
            titleVisibility: .visible
        ) {
            Button("Supprimer", role: .destructive) {
                Task { if await store.delete(zone) { dismiss() } }
            }
            Button("C'est résolu") { resolving = zone }
            Button("Garder", role: .cancel) {}
        } message: {
            Text("Ses points partent avec elle et le plan ne la ménage plus. Si elle ne fait plus mal, « C'est résolu » garde l'historique.")
        }
    }

    private func header(_ zone: V1SensitiveZone) -> some View {
        HStack(spacing: 16) {
            ZoneBodyThumbnail(part: zone.bodyPart, side: zone.side, figure: store.figure, height: 150, crop: 76)
            VStack(alignment: .leading, spacing: 2) {
                Text(since(zone))
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                Text(zone.title)
                    .font(SharpitTypography.system(size: 28, weight: .semibold, relativeTo: .title))
                    .tracking(-0.6)
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private func since(_ zone: V1SensitiveZone) -> String {
        let date = zone.startDate.formatted(.dateTime.day().month(.abbreviated).locale(SharpitLocale.current))
        let relapses = SensitiveZoneReadout.relapses(zone.recurrenceCount).map { " · \($0)" } ?? ""
        return String(localized: "\(zone.categoryLabel) · depuis le \(date)\(relapses)")
    }

    private func standing(_ zone: V1SensitiveZone) -> some View {
        HStack(alignment: .lastTextBaseline) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(zone.severity.map(String.init) ?? "—")
                    .font(SharpitTypography.system(size: 64, weight: .semibold, relativeTo: .largeTitle, digits: true))
                    .tracking(-2)
                    .foregroundStyle(zone.isResolved ? SharpitColor.slate : ZoneSeverityTint.color(zone.severity))
                Text("/10")
                    .font(SharpitTypography.system(size: 18, weight: .regular, relativeTo: .body))
                    .foregroundStyle(SharpitColor.slate)
            }
            Spacer(minLength: 0)
            if let trend = ZoneTrendReadout.trend(zone.readings) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(ZoneTrendReadout.word(trend.direction))
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(trend.direction == .up ? SharpitColor.signalCaution : SharpitColor.foreground)
                    Text("\(trend.from) → \(trend.to) en \(trend.days) j")
                        .font(SharpitTypography.meta)
                        .monospacedDigit()
                        .foregroundStyle(SharpitColor.slate)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func plan(_ zone: V1SensitiveZone) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SanteSectionTitle(String(localized: "Ce que fait ton plan"))
            if let alarm = ZoneAlarmReadout.sentence(zone.alarm) {
                line(symbol: "exclamationmark.triangle", tint: SharpitColor.signalCaution, text: alarm)
            }
            line(
                symbol: zone.strategy.symbol,
                tint: zone.strategy.tint,
                text: zone.affectsTraining ? zone.strategyDetail : String(localized: "Tenue à l'écart de la génération des séances.")
            )
            if let upcoming = SensitiveZoneReadout.upcoming(zone.upcomingSessionsLoading) {
                line(symbol: "calendar", tint: SharpitColor.slate, text: upcoming)
            }
            if !zone.bodyPartRecognized {
                line(
                    symbol: "questionmark.circle",
                    tint: SharpitColor.signalCaution,
                    text: String(localized: "Zone non reconnue : le plan ne peut pas vérifier qu'il l'épargne. Choisis-la sur le corps pour qu'il le fasse.")
                )
            }
        }
    }

    private func line(symbol: String, tint: Color, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(text)
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func points(_ zone: V1SensitiveZone) -> some View {
        if !zone.timeline.isEmpty {
            let shown = showsAll ? zone.timeline : Array(zone.timeline.prefix(5))
            VStack(alignment: .leading, spacing: 0) {
                SanteSectionTitle(String(localized: "Points"))
                ForEach(shown) { entry in
                    if entry != shown.first { CliniqueDivider() }
                    HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.kind == .status ? entry.label : ZoneAlarmReadout.when(entry))
                                .font(entry.kind == .status ? SharpitTypography.bodyEmphasis : SharpitTypography.body)
                                .foregroundStyle(SharpitColor.foreground)
                            if let comment = entry.comment, !comment.isEmpty {
                                Text(comment)
                                    .font(SharpitTypography.meta)
                                    .foregroundStyle(SharpitColor.slate)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                        if entry.kind == .reading, let severity = entry.severity {
                            Text("\(severity)/10")
                                .font(SharpitTypography.bodyEmphasis)
                                .monospacedDigit()
                                .foregroundStyle(SharpitColor.foreground)
                        }
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
                if zone.timeline.count > 5 && !showsAll {
                    Button("Tout afficher (\(zone.timeline.count))") { SharpitMotion.run { showsAll = true } }
                        .font(SharpitTypography.meta.weight(.semibold))
                        .padding(.top, SharpitSpacing.xs)
                }
            }
        }
    }

    private func dock(_ zone: V1SensitiveZone) -> some View {
        Button {
            if zone.isResolved {
                Task { await store.setStatus(zone, to: "ACTIVE") }
            } else if zone.resolutionSuggested {
                resolving = zone
            } else {
                checkingIn = ZoneCheckinRequest(zone: zone)
            }
        } label: {
            Text(zone.isResolved ? String(localized: "Ça revient") : zone.resolutionSuggested ? String(localized: "C'est résolu ?") : String(localized: "Faire le point"))
                .font(SharpitTypography.bodyEmphasis)
                .frame(maxWidth: .infinity, minHeight: 30)
        }
        .sharpitGlassButton(prominent: true)
        .tint(SharpitColor.foreground)
        .padding(.horizontal, SharpitSpacing.md)
        .padding(.bottom, SharpitSpacing.sm)
    }

    private func menu(_ zone: V1SensitiveZone) -> some View {
        Menu {
            Button { isEditing = true } label: { Label("Modifier", systemImage: "pencil") }
            if !zone.isResolved {
                if zone.status == "MONITORING" {
                    Button { Task { await store.setStatus(zone, to: "ACTIVE") } } label: {
                        Label("Remettre en cours", systemImage: "arrow.uturn.backward")
                    }
                } else {
                    Button { Task { await store.setStatus(zone, to: "MONITORING") } } label: {
                        Label("Mettre sous surveillance", systemImage: "eye")
                    }
                }
                Button { resolving = zone } label: { Label("C'est résolu", systemImage: "checkmark.circle") }
            }
            Divider()
            Button(role: .destructive) { confirmsDelete = true } label: { Label("Supprimer", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis")
                .accessibilityLabel(String(localized: "Actions"))
        }
    }
}

/// The readings on the 0–10 scale, against the line above which the coach lightens the plan.
private struct ZoneDetailChart: View {
    let readings: [V1ZoneTimelineEntry]

    var body: some View {
        Chart {
            RuleMark(y: .value(String(localized: "Seuil"), SensitiveZoneOptions.painThreshold))
                .foregroundStyle(SharpitColor.signalRisk.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .annotation(position: .top, alignment: .trailing) {
                    Text("5 · le coach allège au-dessus")
                        .font(SharpitTypography.system(size: 11, weight: .regular, relativeTo: .caption2))
                        .foregroundStyle(SharpitColor.slate)
                }
            ForEach(readings) { entry in
                AreaMark(x: .value(String(localized: "Date"), entry.date), y: .value(String(localized: "Douleur"), entry.severity ?? 0))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(SharpitColor.signalCaution.opacity(0.08))
                LineMark(x: .value(String(localized: "Date"), entry.date), y: .value(String(localized: "Douleur"), entry.severity ?? 0))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(SharpitColor.signalCaution)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            if let last = readings.last {
                PointMark(x: .value(String(localized: "Date"), last.date), y: .value(String(localized: "Douleur"), last.severity ?? 0))
                    .foregroundStyle(SharpitColor.signalCaution)
                    .symbolSize(60)
            }
        }
        .chartYScale(domain: 0...10)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(SharpitLocale.current))
            }
        }
        .frame(height: 140)
        .accessibilityLabel(String(localized: "Évolution de la douleur sur 10"))
    }
}
