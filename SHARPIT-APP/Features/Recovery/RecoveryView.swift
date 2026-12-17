import Charts
import SwiftUI

/// The signals behind the day's readiness, in the causal column: the state, what limits it,
/// what the body says this morning, how it has moved, why, how sure we are.
struct RecoveryView: View {
    @State private var store: DayResourceStore<V1RecoveryResponse>
    private let tokenProvider: () async throws -> String
    private let syncClient: any SyncServing

    init(
        client: any RecoveryServing,
        tokenProvider: @escaping () async throws -> String,
        day: Date = .now,
        dataDaysClient: any DataDaysServing = SharpitClient(),
        syncClient: any SyncServing = SharpitClient()
    ) {
        self.tokenProvider = tokenProvider
        self.syncClient = syncClient
        _store = State(initialValue: DayResourceStore(
            failureMessage: String(localized: "Ta récupération n'a pas pu être chargée."),
            tokenProvider: tokenProvider,
            day: day,
            dataDays: { try await dataDaysClient.dataDays(domain: .recovery, from: $0, to: $1, token: $2) },
            fetch: { try await client.recovery(trainingDayId: $0, token: $1) }
        ))
    }

    /// Pulls the providers — the night may simply not have arrived yet — then reads every day again.
    private func syncAndReload() async {
        if let token = try? await tokenProvider() {
            _ = try? await syncClient.sync(token: token)
        }
        await store.reloadAll()
    }

    var body: some View {
        DayDetailScaffold(
            title: String(localized: "Récupération"),
            emptySymbol: "heart.text.square",
            unavailableTitle: String(localized: "Récupération indisponible"),
            store: store,
            content: { recovery in RecoverySections(recovery: recovery) },
            emptyAction: (title: String(localized: "Synchroniser maintenant"), run: syncAndReload),
            wash: .good
        )
    }
}

/// The column itself, apart from its scroll view so it can be rendered on its own.
struct RecoverySections: View {
    @Environment(ShellRouter.self) private var router: ShellRouter?
    let recovery: V1RecoveryResponse

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero
            RecoveryLimitSection(recovery: recovery)
            reading
                .padding(.top, 14)
            VStack(alignment: .leading, spacing: SharpitSpacing.section) {
                if !recovery.alerts.isEmpty {
                    RecoveryAlerts(alerts: recovery.alerts)
                }
                RecoveryMorningSection(recovery: recovery)
                let trends = RecoveryTrend.all(recovery)
                if !trends.isEmpty {
                    RecoveryTrendsSection(trends: trends)
                }
                if !recovery.keyEvidence.isEmpty {
                    RecoveryEvidenceSection(evidence: recovery.keyEvidence)
                }
            }
            .padding(.top, SharpitSpacing.section)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, SharpitSpacing.xl + 54)
    }

    @State private var ringShown: Double = 0

    /// The score in its ring, the state as the page's title, then why in a sentence.
    private var hero: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().stroke(SharpitColor.divider, lineWidth: 6)
                Circle()
                    .trim(from: 0, to: ringShown)
                    .stroke(RecoveryReadout.status(for: recovery.signal.tone).mark, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(recovery.readinessScore.map { "\(Int($0.rounded()))" } ?? "—")
                        .font(SharpitTypography.system(size: 44, weight: .semibold, relativeTo: .largeTitle, digits: true))
                        .tracking(-1.5)
                        .foregroundStyle(SharpitColor.foreground)
                    Text("sur 100")
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            .frame(width: 126, height: 126)
            .padding(.bottom, 6)
            .onAppear {
                let target = CliniqueRingMath.trim(for: recovery.readinessScore.map { $0 / 100 })
                // Swept when the screen is opened, as Résumé's rings are; a day turned right after
                // shows its ring drawn (the day's figures change in place, never replay).
                if RecoveryRingSweep.isDue {
                    RecoveryRingSweep.lastPlayed = .now
                    SharpitMotion.run(SharpitMotion.gaugeFill) { ringShown = target }
                } else {
                    ringShown = target
                }
            }
            .onChange(of: recovery.readinessScore) { _, score in
                ringShown = CliniqueRingMath.trim(for: score.map { $0 / 100 })
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(recovery.readinessScore.map { String(localized: "\(Int($0.rounded())) sur 100") } ?? String(localized: "Pas encore de score"))
            Text(recovery.signal.label)
                .font(SharpitTypography.system(size: 22, weight: .semibold, relativeTo: .title2))
                .tracking(-0.4)
                .foregroundStyle(SharpitColor.foreground)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(RecoveryReadout.summary(recovery))
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                .lineSpacing(3)
                .foregroundStyle(SharpitColor.slate)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 20)
    }

    /// How far the reading can be trusted, and the way to ask the coach about it.
    private var reading: some View {
        HStack(spacing: 12) {
            Text(RecoveryReadout.reliability(recovery))
                .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                .lineSpacing(2)
                .foregroundStyle(SharpitColor.slate)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                router?.discussWithCoach(about: CoachDiscuss.describe(.today))
            } label: {
                Text("En parler au coach")
                    .font(SharpitTypography.system(size: 14, weight: .semibold, relativeTo: .footnote))
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.sharpitPressable)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(SharpitColor.divider, lineWidth: 1))
    }
}

private struct RecoveryAlerts: View {
    let alerts: [V1RecoveryAlert]

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            ForEach(alerts) { alert in
                CliniqueStatusPill(alert.label, status: RecoveryReadout.status(for: alert.tone))
            }
        }
    }
}

/// « Ce qui pèse »: each dimension of the readiness on a line — its name, a tag on the one that
/// limits, what was measured — beside its place on a track.
private struct RecoveryLimitSection: View {
    let recovery: V1RecoveryResponse

    var body: some View {
        let rows = RecoveryReadout.weights(recovery)
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                RecoverySectionTitle(String(localized: "Ce qui pèse"))
                    .padding(.bottom, 4)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { CliniqueDivider() }
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(row.name)
                                    .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .body))
                                    .foregroundStyle(SharpitColor.foreground)
                                if let tag = row.tag {
                                    Text(tag)
                                        .font(SharpitTypography.system(size: 12, weight: .regular, relativeTo: .caption2, digits: true))
                                        .foregroundStyle(CliniqueStatus.watch.foreground)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 1)
                                        .background(CliniqueStatus.watch.fill, in: Capsule())
                                        .overlay(Capsule().strokeBorder(CliniqueStatus.watch.border, lineWidth: 1))
                                }
                            }
                            if let detail = row.detail {
                                Text(detail)
                                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                                    .foregroundStyle(SharpitColor.slate)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if let position = row.position {
                            RecoveryTrack(position: position, status: row.status)
                                .frame(width: 104, height: 16)
                        }
                    }
                    .padding(.vertical, 14)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// A track with the usual range marked on it and a dot where the reading sits.
private struct RecoveryTrack: View {
    let position: Double
    let status: CliniqueStatus

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(SharpitColor.divider).frame(height: 4)
                Capsule().fill(SharpitColor.outline)
                    .frame(width: geo.size.width * 0.4, height: 4)
                    .offset(x: geo.size.width * 0.4)
                Circle()
                    .fill(status.mark)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(SharpitColor.card, lineWidth: 3).padding(-1.5))
                    .offset(x: (geo.size.width - 12) * position)
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// A section's name on the sheet.
private struct RecoverySectionTitle: View {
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

/// The evidence step: the server's reading of each pillar this morning, and the intensity it
/// advises.
private struct RecoveryMorningSection: View {
    let recovery: V1RecoveryResponse

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecoverySectionTitle(String(localized: "Ce matin"))
                .padding(.bottom, 4)
            row(String(localized: "Intensité conseillée"), recovery.intensity, tone: SharpitColor.foreground)
            ForEach(recovery.pillars) { pillar in
                CliniqueDivider()
                row(RecoveryReadout.pillarCaption(pillar.key), pillar.label, tone: SharpitColor.foreground)
            }
            if let battery = recovery.today.bodyBattery {
                CliniqueDivider()
                row(String(localized: "Batterie"), "\(Int(battery.rounded())) %", tone: SharpitColor.foreground)
            }
            if let horizon = RecoveryReadout.recoveryHorizon(recovery.estimatedRecoveryDays) {
                CliniqueDivider()
                Text(horizon)
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                    .foregroundStyle(SharpitColor.slate)
                    .padding(.vertical, 14)
            }
            if recovery.isCalibrating {
                Text("Calibration en cours. Ta norme se construit encore.")
                    .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                    .foregroundStyle(SharpitColor.slate)
            }
            if recovery.dissonanceDetected {
                CliniqueStatusPill(String(localized: "Données et ressenti divergent"), status: .watch)
                    .padding(.top, SharpitSpacing.xs)
            }
        }
    }

    private func row(_ name: String, _ value: String, tone: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
            Text(name)
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .body))
                .foregroundStyle(SharpitColor.foreground)
            Spacer(minLength: SharpitSpacing.sm)
            Text(value)
                .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .body, digits: true))
                .foregroundStyle(tone)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}

/// « Tendances » (the athlete's call, 2026-12-17, after Bevel's list): each measure on its line —
/// its name, today's figure, where it stands against the athlete's own range as a word, the last
/// weeks as a curve over that range — and a tap opens the curve to read day by day.
private struct RecoveryTrendsSection: View {
    let trends: [RecoveryTrend]
    @State private var open: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecoverySectionTitle(String(localized: "Tendances"))
                .padding(.bottom, SharpitSpacing.xs)
            ForEach(trends) { trend in
                CliniqueDivider()
                RecoveryTrendRow(trend: trend, isOpen: open == trend.id) {
                    SharpitMotion.run(SharpitMotion.reveal) { open = open == trend.id ? nil : trend.id }
                }
            }
            CliniqueDivider()
        }
    }
}

private struct RecoveryTrendRow: View {
    let trend: RecoveryTrend
    let isOpen: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            Button(action: onToggle) {
                HStack(alignment: .center, spacing: SharpitSpacing.md) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(trend.name, systemImage: trend.symbol)
                            .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .subheadline))
                            .foregroundStyle(SharpitColor.slate)
                        (Text(trend.value).foregroundStyle(SharpitColor.foreground)
                            + Text(" \(trend.unit)").foregroundStyle(SharpitColor.slate).font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .body)))
                            .font(SharpitTypography.system(size: 28, weight: .semibold, relativeTo: .title, digits: true))
                        if let place = trend.place {
                            Label(place.label, systemImage: place.symbol)
                                .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote))
                                .foregroundStyle(place.status.foreground)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    RecoveryTrendSpark(trend: trend)
                        .frame(width: 128, height: 52)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SharpitColor.slate)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(trend.spoken)
            .accessibilityValue(isOpen ? Text("Ouvert") : Text("Fermé"))
            if isOpen {
                SharpitScrubChart(
                    points: trend.points.map { SharpitScrubPoint(date: $0.date, value: $0.value) },
                    band: trend.band,
                    axisName: trend.name,
                    height: 150,
                    axisLabel: { String(Int($0.rounded())) },
                    readout: { "\(Int($0.rounded())) \(trend.unit)" }
                )
                .transition(.opacity)
            }
        }
        .padding(.vertical, 14)
    }
}

/// The weeks as a line over the range, today a dot in its place's ink.
private struct RecoveryTrendSpark: View {
    let trend: RecoveryTrend

    var body: some View {
        Canvas { context, size in
            let values = trend.points.map(\.value)
            guard values.count > 1 else { return }
            let bounds = values + [trend.band?.lowerBound, trend.band?.upperBound].compactMap { $0 }
            guard let low = bounds.min(), let high = bounds.max() else { return }
            let inset: CGFloat = 5
            let y = { (v: Double) in size.height - inset - (size.height - 2 * inset) * CGFloat((v - low) / max(high - low, 1)) }
            let x = { (i: Int) in inset + (size.width - 2 * inset) * CGFloat(i) / CGFloat(values.count - 1) }
            if let band = trend.band {
                let top = y(band.upperBound), bottom = y(band.lowerBound)
                context.fill(
                    Path(roundedRect: CGRect(x: 0, y: top, width: size.width, height: max(bottom - top, 2)), cornerRadius: 4),
                    with: .color(SharpitColor.pillarRecovery.opacity(0.16))
                )
            }
            var curve = Path()
            curve.addLines(values.enumerated().map { CGPoint(x: x($0.offset), y: y($0.element)) })
            context.stroke(curve, with: .color(SharpitColor.pillarRecovery), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            let last = CGPoint(x: x(values.count - 1), y: y(values[values.count - 1]))
            context.fill(Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)), with: .color(SharpitColor.card))
            context.stroke(
                Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)),
                with: .color(trend.place?.status.mark ?? SharpitColor.foreground), lineWidth: 2
            )
        }
        .accessibilityHidden(true)
    }
}

/// One measure of the recovery read over the weeks the server sent.
struct RecoveryTrend: Identifiable, Equatable {
    struct Place: Equatable {
        let label: String
        let symbol: String
        let status: CliniqueStatus
    }

    let id: String
    let name: String
    let symbol: String
    let unit: String
    let points: [(date: Date, value: Double)]
    let band: ClosedRange<Double>?

    static func == (a: RecoveryTrend, b: RecoveryTrend) -> Bool {
        a.id == b.id && a.points.map(\.value) == b.points.map(\.value) && a.band == b.band
    }

    var latest: Double? { points.last?.value }
    var value: String { latest.map { String(format: unit == "ms" ? "%.0f" : "%.0f", $0) } ?? "—" }

    /// Where today's figure stands against the range; nil without either.
    var place: Place? {
        guard let latest, let band else { return nil }
        if latest < band.lowerBound {
            return Place(label: String(localized: "En dessous de la normale"), symbol: "arrow.down.circle.fill", status: .watch)
        }
        if latest > band.upperBound {
            return Place(label: String(localized: "Au-dessus de la normale"), symbol: "arrow.up.circle.fill", status: .watch)
        }
        return Place(label: String(localized: "Plage normale"), symbol: "checkmark.circle.fill", status: .good)
    }

    var spoken: String { [name, "\(value) \(unit)", place?.label].compactMap { $0 }.joined(separator: ", ") }

    /// The heart-rate variability against the server's baseline, and the resting heart rate
    /// against the athlete's own spread (mean ± one deviation of the days sent).
    static func all(_ recovery: V1RecoveryResponse) -> [RecoveryTrend] {
        func series(_ value: (V1RecoveryDay) -> Double?) -> [(date: Date, value: Double)] {
            recovery.history.compactMap { day in
                guard let v = value(day), let date = TrainingDayId.date(day.date) else { return nil }
                return (date, v)
            }
        }
        var trends: [RecoveryTrend] = []
        let hrv = series(\.hrv)
        if hrv.count > 1 {
            let band: ClosedRange<Double>? = {
                guard let low = recovery.today.hrvBaselineLow, let high = recovery.today.hrvBaselineHigh, low <= high else { return spread(hrv.map(\.value)) }
                return low...high
            }()
            trends.append(RecoveryTrend(id: "hrv", name: String(localized: "VFC au repos"), symbol: "waveform.path.ecg", unit: "ms", points: hrv, band: band))
        }
        let rhr = series(\.restingHr)
        if rhr.count > 1 {
            trends.append(RecoveryTrend(id: "rhr", name: String(localized: "FC au repos"), symbol: "heart", unit: "bpm", points: rhr, band: spread(rhr.map(\.value))))
        }
        return trends
    }

    /// Mean ± one standard deviation; nil under five days, too few to call a range.
    static func spread(_ values: [Double]) -> ClosedRange<Double>? {
        guard values.count >= 5 else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let deviation = (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
        return (mean - deviation)...(mean + deviation)
    }
}

private struct RecoveryEvidenceSection: View {
    let evidence: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecoverySectionTitle(String(localized: "Ce qui l'explique"))
                .padding(.bottom, 4)
            ForEach(Array(evidence.enumerated()), id: \.offset) { index, line in
                if index > 0 { CliniqueDivider() }
                Text(line)
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .body))
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12)
            }
        }
    }
}

/// When the recovery ring last swept, so turning the days does not replay it.
@MainActor
enum RecoveryRingSweep {
    static var lastPlayed: Date?

    // shortcut: a time window stands in for « the screen was just opened »; pass the scaffold's own
    // first-page flag instead if the ring ever replays on a slow swipe.
    static var isDue: Bool { lastPlayed.map { Date.now.timeIntervalSince($0) > 30 } ?? true }
}
