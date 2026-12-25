#if DEBUG
import SwiftUI
import WidgetKit

/// The Ink & Lime references (ADR-085), rebuilt from the shared components, to compare them
/// with the mock-ups in the simulator without an account. Debug builds only:
/// `-SharpitDesignGallery YES`, or `defaults write app.sharpit.ios SharpitDesignGallery -bool YES`
/// in the simulator when the launcher cannot pass arguments.
enum DesignGalleryDemo {
    static var isRequested: Bool {
        UserDefaults.standard.bool(forKey: "SharpitDesignGallery")
    }
}

struct DesignGalleryHost: View {
    @State private var range = "6M"

    var body: some View {
        ScrollView {
            VStack(spacing: SharpitSpacing.lg) {
                strengthCard
                cardioCard
                sleepCard
                restCard
                progressCard
                setsCard
                summaryCard
            }
            .padding(SharpitSpacing.pageInset)
        }
        .background(SharpitCanvasBackground())
    }

    private var strengthCard: some View {
        GalleryCard {
            SharpitCardHeader(title: String(localized: "Force"), symbol: "dumbbell.fill", subtitle: String(localized: "Développé couché · cette semaine"), showsChevron: false) {
                SharpitPill("NOUVEAU PR", style: .lime)
            }
            SharpitHeroFigure(value: "102,5", unit: "kg", delta: String(localized: "+5 kg"))
            Text("Ton précédent record était 97,5 kg")
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .body))
                .foregroundStyle(SharpitColor.slate)
            SharpitProgressBar(label: String(localized: "Prochain palier"), value: "102,5 / 110 kg", fraction: 0.9)
        }
    }

    private var cardioCard: some View {
        GalleryCard {
            SharpitCardHeader(title: String(localized: "Cardio"), symbol: "bolt.fill", subtitle: String(localized: "5 km le plus rapide · cette semaine"), showsChevron: false)
            SharpitHeroFigure(value: "22:14", unit: "minutes")
        }
    }

    private var sleepCard: some View {
        GalleryCard {
            SharpitCardHeader(title: String(localized: "Score de sommeil"), symbol: "moon.fill", subtitle: String(localized: "Cette nuit · 7 h 32"), showsChevron: false)
            ZStack {
                SharpitTickGauge(score: 86, showsScale: true, tone: SharpitColor.pillarSleep)
                VStack(spacing: SharpitSpacing.xxs) {
                    Text("86")
                        .font(SharpitTypography.system(size: 64, weight: .semibold, relativeTo: .largeTitle, digits: true))
                        .tracking(-2)
                    Text("sur 100")
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.slate)
                    SharpitPill(String(localized: "↑ 8 vs moy."), style: .limeSoft)
                }
                .offset(y: 10)
            }
            .padding(.horizontal, SharpitSpacing.xl)
            Divider().overlay(SharpitColor.divider)
            SharpitEyebrow(String(localized: "Ce qui l'a façonné"))
            VStack(spacing: SharpitSpacing.md) {
                breakdown(String(localized: "Durée"), 94)
                breakdown(String(localized: "Sommeil profond"), 91)
                breakdown(String(localized: "Récupération"), 88)
                breakdown(String(localized: "Régularité"), 72)
            }
        }
    }

    private func breakdown(_ label: String, _ value: Int) -> some View {
        HStack(spacing: SharpitSpacing.md) {
            Text(label)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .body))
                .frame(width: 130, alignment: .leading)
            SharpitBarTrack(fraction: Double(value) / 100, tone: SharpitColor.foreground)
                .frame(height: 8)
            Text("\(value)")
                .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body, digits: true))
                .frame(width: 30, alignment: .trailing)
        }
    }

    private var restCard: some View {
        GalleryCard {
            VStack(alignment: .leading, spacing: 2) {
                Text("Repos").font(SharpitTypography.cardTitle)
                Text("Développé couché · série 3 sur 4")
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
            }
            ZStack {
                SharpitScoreRing(fraction: 0.8, lineWidth: 18)
                VStack(spacing: 4) {
                    Text("1:00")
                        .font(SharpitTypography.system(size: 56, weight: .semibold, relativeTo: .largeTitle, digits: true))
                    Text("avant la prochaine série")
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            .frame(width: 210, height: 210)
            .frame(maxWidth: .infinity)
            HStack(spacing: SharpitSpacing.sm) {
                SharpitPrimaryButton(title: "+15 s", style: .secondary) {}
                SharpitPrimaryButton(title: String(localized: "Pause"), style: .accent, trailingSymbol: "pause.circle.fill") {}
                SharpitPrimaryButton(title: String(localized: "Passer"), trailingSymbol: "forward.circle.fill") {}
            }
        }
    }

    private var progressCard: some View {
        GalleryCard {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Développé couché").font(SharpitTypography.cardTitle)
                    Text("Progression")
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.slate)
                }
                Spacer()
                SharpitSegmentedControl(
                    selection: $range,
                    options: ["6S", "3M", "6M", "1A"].map { .init(value: $0, label: $0) }
                )
                .frame(width: 190)
            }
            SharpitHeroFigure(value: "102,5", unit: "kg")
            Divider().overlay(SharpitColor.divider)
            HStack {
                SharpitStatTile(caption: String(localized: "Meilleure série"), value: "102,5×6", isFlat: true)
                SharpitStatTile(caption: String(localized: "Volume"), value: "3 590", unit: "kg", isFlat: true)
                SharpitStatTile(caption: String(localized: "Séances"), value: "14", isFlat: true)
            }
        }
    }

    private var setsCard: some View {
        GalleryCard {
            SharpitCardHeader(title: String(localized: "Développé couché"), symbol: "dumbbell.fill", subtitle: String(localized: "Barre · Pectoraux"), showsChevron: false) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Volume")
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.slate)
                    SharpitRowFigure(value: "3 590", unit: "kg")
                }
            }
            SharpitInsetGroup {
                ForEach(Array([(12, "95"), (10, "100"), (8, "102,5"), (6, "105")].enumerated()), id: \.offset) { index, set in
                    SharpitInsetRow(title: "") {
                        SharpitNumberChip(number: index + 1)
                    } trailing: {
                        HStack(spacing: SharpitSpacing.lg) {
                            SharpitRowFigure(value: "\(set.0)", unit: "×")
                            SharpitRowFigure(value: set.1, unit: "kg")
                            SharpitCheckBox(isOn: true)
                        }
                    }
                }
                SharpitDashedAddButton(title: String(localized: "Ajouter une série")) {}
            }
        }
    }

    private var summaryCard: some View {
        GalleryCard {
            VStack(alignment: .leading, spacing: 2) {
                Text("Push day").font(SharpitTypography.cardTitle)
                Text("Pectoraux · Épaules · Triceps")
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                    .foregroundStyle(SharpitColor.slate)
            }
            SharpitInsetGroup {
                SharpitInsetRow(title: String(localized: "Développé couché")) {
                    SharpitNumberChip(number: 1)
                } trailing: {
                    SharpitPill("PR", style: .lime)
                    SharpitRowFigure(value: "3 590", unit: "kg")
                }
                SharpitInsetRow(title: String(localized: "Écarté poulie")) {
                    SharpitNumberChip(number: 2)
                } trailing: {
                    SharpitRowFigure(value: "1 460", unit: "kg")
                }
            }
            SharpitProgressBar(label: String(localized: "Effort"), value: "RPE 8,5", fraction: 0.9)
            SharpitPrimaryButton(title: String(localized: "Enregistrer la séance")) {}
        }
    }
}

private struct GalleryCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.lg) { content }
            .padding(SharpitSpacing.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sharpitSurface(.panel)
    }
}
#endif

#if DEBUG
import ActivityKit
import ClerkKit
import SwiftUI

/// A screen on demo data, to check its look in the simulator without an account.
/// Debug builds only: `defaults write app.sharpit.ios SharpitScreenDemo today|plan|activity|strength|sleep|sante|records|session`.
enum ScreenDemo {
    static var requested: String? {
        UserDefaults.standard.string(forKey: "SharpitScreenDemo")
    }
}

struct ScreenDemoHost: View {
    private static var recovery: V1RecoveryResponse? {
        let json = #"""
        {
          "apiVersion": 1, "trainingDayId": "2026-11-14", "empty": null,
          "readinessScore": 71, "signal": { "label": "\#(String(localized: "Récupération correcte"))", "tone": "good" },
          "isCalibrating": false, "limiter": "\#(String(localized: "Sommeil"))", "estimatedRecoveryDays": 1,
          "intensity": "\#(String(localized: "Modérée"))",
          "rationale": ["\#(String(localized: "Ton corps a encaissé hier, pas complètement. Le sommeil est ce qui te limite."))"],
          "dimensions": [
            { "key": "sleep", "score": 46, "status": "INSUFFICIENT" },
            { "key": "autonomic", "score": 55, "status": "NORMAL" },
            { "key": "subjective", "score": 74, "status": "NORMAL" },
            { "key": "loadContext", "score": 82, "status": "OPTIMAL" }
          ],
          "pillars": [
            { "key": "autonomic", "label": "\#(String(localized: "Équilibre normal"))", "tone": "good" },
            { "key": "load", "label": "\#(String(localized: "Charge optimale"))", "tone": "strong" }
          ],
          "dissonanceDetected": false,
          "today": { "hrv": 58, "restingHr": 49, "bodyBattery": 72, "hrvBaselineLow": 60, "hrvBaselineHigh": 68 },
          "history": [
            { "date": "2026-11-12", "hrv": 64, "restingHr": 47 },
            { "date": "2026-11-13", "hrv": 61, "restingHr": 48 },
            { "date": "2026-11-14", "hrv": 58, "restingHr": 49 }
          ],
          "alerts": [], "keyEvidence": ["Sommeil sous la cible deux nuits de suite"],
          "confidencePct": 92, "completenessLabel": "\#(String(localized: "Complètes"))"
        }
        """#
        return try? JSONDecoder().decode(V1RecoveryResponse.self, from: Data(json.utf8))
    }

    /// A night's course, as the watch would record it.
    private static var night: [HealthSleepSample] {
        let start = Calendar.current.date(bySettingHour: 23, minute: 50, second: 0, of: .now.addingTimeInterval(-86_400)) ?? .now
        let course: [(HealthSleepSample.Stage, Double)] = [
            (.awake, 18), (.core, 55), (.deep, 44), (.core, 40), (.rem, 33), (.awake, 11),
            (.core, 51), (.deep, 25), (.rem, 44), (.core, 33), (.awake, 11),
        ]
        var at = start
        return course.map { stage, minutes in
            defer { at = at.addingTimeInterval(minutes * 60) }
            return HealthSleepSample(start: at, end: at.addingTimeInterval(minutes * 60), stage: stage)
        }
    }

    private static var health: V1HealthOverview {
        func marker(_ key: V1HealthMarker.Key, _ value: Double, _ label: String, _ tone: V1HealthTone, delta: Double? = nil) -> V1HealthMarker {
            V1HealthMarker(
                key: key, value: value, basis: .average7,
                norm: V1HealthNorm(band: "b", label: label, tone: tone, reference: ""),
                trend: delta.map { V1HealthTrend(recent: value, baseline: value - $0, delta: $0, stable: false, tone: tone) },
                series: (0..<30).map { day in
                    CorpsPoint(
                        date: Calendar.current.date(byAdding: .day, value: day - 29, to: .now) ?? .now,
                        value: value * (0.94 + 0.06 * Double(day) / 29) + sin(Double(day) / 2.5 + value) * value * 0.02
                    )
                }
            )
        }
        return V1HealthOverview(
            synthesis: V1HealthSynthesis(
                biologicalAge: V1BiologicalAge(years: 31, chronologicalYears: 34, method: nil, confidence: nil, computedAt: nil),
                normed: 7, inNorm: 6,
                highlights: [
                    V1HealthHighlight(key: .restingHr, delta: -3, tone: .good),
                    V1HealthHighlight(key: .sleep, delta: -28, tone: .watch),
                ]
            ),
            watch: [V1HealthWatch(key: "sleep", title: String(localized: "Nuits courtes"), detail: String(localized: "6 h 05 en moyenne sur 7 jours, sous ton besoin de 7 h 30."))],
            vitals: [
                marker(.restingHr, 47, String(localized: "Niveau athlète"), .good, delta: -3),
                marker(.hrv, 61, String(localized: "Dans ta plage habituelle"), .good),
                marker(.sleep, 365, String(localized: "Un peu court"), .watch, delta: -28),
                marker(.vo2max, 56, String(localized: "Bien au-dessus de ton âge"), .good),
            ],
            body: [
                marker(.weight, 71.4, String(localized: "Stable"), .neutral),
                marker(.bodyFatPct, 12.8, String(localized: "Athlétique"), .good, delta: -0.4),
            ]
        )
    }

    /// A building day inside its advised zone, the week's bars behind it.
    static let effort: V1EffortResponse? = try? JSONDecoder().decode(V1EffortResponse.self, from: Data(#"""
    { "apiVersion": 1, "trainingDayId": "2026-11-13", "empty": null,
      "strain": { "score": 14.2, "label": "Charge soutenue", "subtitle": "Une journée qui construit. Le dernier bloc de tempo t'a coûté plus que prévu.", "tone": "good" },
      "verdict": { "key": "MAINTAIN", "label": "Maintenir", "tone": "good" },
      "fatigueTypeLabel": null, "trainingCapacity": "FULL", "rationale": ["Charge aiguë proche de ta charge de fond."],
      "keyEvidence": [], "consecutiveDays": 2, "estimatedDaysToFresh": 1,
      "load": { "daily": 96, "weekly": 438, "acwr": 1.09, "chronicWeeklyAvg": 402, "tsb": -6, "avgWeeklyTss": 390 },
      "dimensions": [], "dominantDimension": null, "limitingFactor": null, "overreaching": null,
      "composition": { "available": false, "dominantKey": null, "contributors": [], "signals": { "steps": 9200, "stress": 28, "bodyBattery": 61 } },
      "pmc": [], "weeklyTss": [], "confidencePct": 82, "completenessLabel": "\#(String(localized: "Complètes"))",
      "targetBand": { "algorithmVersion": "demo", "low": 11, "high": 15, "status": "within" },
      "strainPerformance": { "withinCount": 3, "dayCount": 4, "withinPct": 75, "history": [
        { "date": "2026-11-09", "strain": 6.1, "low": 5, "high": 9, "status": "within" },
        { "date": "2026-11-10", "strain": 13.4, "low": 11, "high": 15, "status": "within" },
        { "date": "2026-11-11", "strain": 0.8, "low": 0, "high": 4, "status": "within" },
        { "date": "2026-11-12", "strain": 10.5, "low": 5, "high": 9, "status": "above" },
        { "date": "2026-11-13", "strain": null, "low": 8, "high": 12, "status": null },
        { "date": "2026-11-14", "strain": null, "low": 12, "high": 16, "status": null },
        { "date": "2026-11-15", "strain": null, "low": 7, "high": 11, "status": null } ] } }
    """#.utf8))

    static let week: [V1GeneratedSession] = [
        V1GeneratedSession(date: "2026-11-16", type: .swim, intensity: "ENDURANCE", title: "Technique", description: "", durationMin: 60, load: 41),
        V1GeneratedSession(date: "2026-11-17", type: .run, intensity: "TEMPO", title: "Tempo 3 × 10 min", description: "", durationMin: 55, load: 68),
        V1GeneratedSession(date: "2026-11-19", type: .strength, intensity: "ENDURANCE", title: "Gainage", description: "", durationMin: 35, load: 0),
        V1GeneratedSession(date: "2026-11-20", type: .bike, intensity: "THRESHOLD", title: "Seuil 3 × 12 min", description: "", durationMin: 90, load: 85, isKey: true),
        V1GeneratedSession(date: "2026-11-22", type: .run, intensity: "ENDURANCE", title: "Sortie longue", description: "", durationMin: 100, load: 96),
    ]

    let screen: String
    /// Every screen the switch names; any other falls to the Résumé shell.
    static let namedScreens: Set<String> = ["account", "activity", "activity-strength", "activity-swim", "analyses", "auth-buttons", "blood", "brick-evaluation", "caffeine", "checkin", "coach-actions", "coach-checkin", "coach-memory", "coach-note", "coach-usage", "coach-usage-free", "coachcards", "compliance", "connections", "consent", "corps", "describe", "describe-photo", "describe-photo-cap", "describe-photo-free", "describe-photo-refused", "effort", "equipment", "exercise-3d", "exercise-motions", "exercise-picker", "exercise-progression", "exercise-thumbs", "features", "feeling", "food-add", "form", "form-edit", "forme", "generator", "generator-request", "goal", "goals", "home-cards", "journal", "live-session-day", "loading", "map", "meal", "meals", "morning-check", "morning-detail", "morning-easing", "muscles", "muscles-card", "notfound", "notifications", "nutrition", "offline", "ownfood", "photo-notice", "plan", "portion", "priorities", "privacy", "privacy-ai-off", "pro", "pro-page", "proposal", "quality", "recipe", "records", "recovery", "ressenti", "sante", "savedmeals", "session", "session-edit", "session-routines", "session-strength", "settings", "share", "signals", "sleep", "sleep-estimate", "sleep-lanes", "status", "strength", "strength-log", "strength-pair", "stress", "stress-sleep", "stress-strength", "targets", "teaser", "thresholds", "toast", "today-extras", "trips", "widgets", "zone-checkin", "zone-delete", "zone-detail", "zone-edit", "zone-report", "zone-report-filled", "zone-report-bottom", "zone-report-neck", "zone-stage", "zones"]
    @State private var router = ShellRouter()
    @State private var toastCenter = SharpitToastCenter()

    var body: some View {
        Group {
            switch screen {
            case "sleep-estimate":
                // A night Apple Health holds no course for: drawn from the totals, said as an estimate.
                if let sleep = Self.sleep {
                    ScrollView { SleepSections(sleep: sleep).padding(.top, SharpitSpacing.md) }
                        .cliniqueSheet(wash: .sleep)
                }
            case "sleep":
                if let sleep = Self.sleep {
                    NavigationStack {
                        ScrollView { SleepSections(sleep: sleep, segments: Self.night).padding(.top, SharpitSpacing.md) }
                            .cliniqueSheet(wash: .sleep, height: 240)
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .topBarLeading) { Button {} label: { Image(systemName: "chevron.left") } }
                                ToolbarItem(placement: .principal) { DayDetailDatePicker(selectedDay: .now, onSelect: { _ in }, label: { SleepSheetReadout.nightLabel($0) }) }
                                ToolbarItem(placement: .topBarTrailing) { Button {} label: { Image(systemName: "target") } }
                            }
                    }
                }
            case "records":
                NavigationStack {
                    RecordsView(
                        store: RecordsStore(client: DemoRecords(), tokenProvider: { "demo" }),
                        activityClient: ActivityClient(),
                        tokenProvider: { "demo" }
                    )
                }
            case "nutrition", "nutrition-empty":
                NavigationStack {
                    ScrollView {
                        DemoNutritionSections(
                            nutrition: screen == "nutrition"
                                ? NutritionReadout.placeholderResponse
                                : V1NutritionResponse(trainingDayId: TrainingDayId.today(now: .now), day: nil)
                        )
                        .padding(.top, SharpitSpacing.md)
                    }
                        .cliniqueSheet(wash: .watch, height: 240)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) { Button {} label: { Image(systemName: "chevron.left") } }
                            ToolbarItem(placement: .principal) { DayDetailDatePicker(selectedDay: .now, onSelect: { _ in }) }
                            ToolbarItem(placement: .topBarTrailing) { Button {} label: { Image(systemName: "ellipsis") } }
                        }
                }
            case "corps":
                if let weight = Self.health.marker(.weight) {
                    Color.clear.sheet(isPresented: .constant(true)) {
                        CorpsMetricDrawer(
                            metric: CorpsMetric(
                                key: .weight, value: weight.value, measuredAt: .now, source: "Withings",
                                series: weight.series, baseline: nil, note: String(localized: "Stable"), tone: .inRange
                            ),
                            target: 71, reading: weight
                        ) { _ in weight.series }
                    }
                }
            case "toast", "toast-error": // The toast held over a busy page, to judge its glass.
                ScrollView {
                    DemoNutritionSections(nutrition: NutritionReadout.placeholderResponse)
                        .padding(.top, 72)
                }
                .cliniqueSheet(wash: .watch, height: 240)
                .overlay(alignment: .top) { SharpitToastHost(center: toastCenter) }
                .task {
                    if screen == "toast" {
                        toastCenter.show(
                            String(localized: "\(3) séances ajoutées au plan"),
                            symbol: "calendar.badge.plus", tone: .success, autoDismissAfter: nil
                        )
                    } else {
                        toastCenter.show(
                            ConnectionsReadout.disconnectFailure(.garmin, error: SharpitAPIError.transport),
                            symbol: "exclamationmark.triangle", tone: .error, autoDismissAfter: nil
                        )
                    }
                }
            case "offline":
                SharpitStateMessage.failed(SharpitErrorGuidance.offline) {}
            case "notfound":
                SharpitStateMessage.notFound(
                    String(localized: "Page introuvable"),
                    detail: String(localized: "Ce lien ne mène plus nulle part.")
                )
            case "sleep-lanes": // A night with no course: figures, never a chart made up from totals.
                if let sleep = Self.sleep {
                    ScrollView { SleepSections(sleep: sleep).padding(.top, SharpitSpacing.md) }
                        .cliniqueSheet(wash: .sleep, height: 240)
                }
            case "share":
                Color.clear.sheet(isPresented: .constant(true)) { SanteShareSheet(overview: Self.health) }
            case "recovery":
                if let recovery = Self.recovery {
                    NavigationStack {
                        ScrollView { RecoverySections(recovery: recovery).padding(.top, SharpitSpacing.md) }
                            .cliniqueSheet(wash: .good, height: 240)
                            .toolbar {
                                ToolbarItem(placement: .topBarLeading) { Button {} label: { Image(systemName: "chevron.left") } }
                                ToolbarItem(placement: .principal) { DayDetailDatePicker(selectedDay: .now, onSelect: { _ in }) }
                            }
                    }
                }
            case "sante":
                TabView {
                    Tab { NavigationStack {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                SanteHero(synthesis: Self.health.synthesis, vo2max: Self.health.marker(.vo2max))
                                    .padding(.top, SharpitSpacing.xs)
                                VStack(alignment: .leading, spacing: SharpitSpacing.section) {
                                    SanteTrends(markers: SanteTrendReadout.drawable(Self.health.allMarkers))
                                    SanteTodaySection(state: SanteDayState(tiles: [
                                        .init(caption: String(localized: "Énergie"), value: "64", unit: "/100", note: String(localized: "D'habitude \(71)"), fraction: 0.64, pillar: .recovery, symbol: "bolt.fill", baseline: 0.71),
                                        .init(caption: String(localized: "Stress"), value: "52", unit: "/100", note: String(localized: "Modéré"), fraction: 0.52, pillar: .sleep, symbol: "waveform.path.ecg"),
                                        .init(caption: String(localized: "Effort visé"), value: "8–13", unit: nil, note: String(localized: "Atteint"), fraction: 1, pillar: .nutrition, symbol: "flame.fill", status: .good),
                                    ]))
                                    SanteWatchSection(items: Self.health.watch)
                                    SanteTable(title: SanteReadout.markers(Self.health.allMarkers.count), rows: Self.health.allMarkers.map(SanteTable.Row.init))
                                }
                                .padding(.horizontal, 24)
                                .padding(.top, 20)
                            }
                        }
                        .cliniqueSheet(wash: .sleep, height: 240)
                        .toolbar {
                            SharpitBarTitle(String(localized: "Santé"))
                            ToolbarItem(placement: .topBarTrailing) { Button {} label: { Image(systemName: "square.and.arrow.up") } }
                            SharpitBarGap()
                            ToolbarItem(placement: .topBarTrailing) { Button {} label: { Image(systemName: "target") } }
                        }
                    } } label: { SharpitTabLabel(String(localized: "Santé"), systemImage: "heart") }
                }
            case "journal":
                NavigationStack {
                    JournalView(client: DemoJournal(), wellness: WellnessClient(), tokenProvider: { "demo" })
                }
            case "pro":
                // Offers need the App Store: the simulator shows the page down to its plans' place.
                // Drawn in place: a sheet set to show before the window exists never opened.
                SharpitProPaywallSheet(store: ProStore(tokenProvider: { "demo" }))
            case "pro-page":
                // Réglages › Pro without a server: the free state, on the paywall's layout.
                NavigationStack { ProView(store: ProStore(tokenProvider: { "demo" })) }
            case "loading":
                SharpitLoadingInstrument()
            case "teaser":
                ScrollView {
                    SharpitProTeaser(
                        title: String(localized: "Plan qui s’adapte"),
                        message: String(localized: "Le coach écrit ta semaine et la réajuste quand ta forme change. Tes séances déjà au plan restent à toi.")
                    )
                    .padding(24)
                }
                .cliniqueSheet(wash: .coach, height: 200)
            case "generator":
                GeneratorDemo(week: Self.week)
            case "generator-request":
                Color.clear.sheet(isPresented: .constant(true)) {
                    PlanGeneratorSheet(store: PlanGenerationStore(goalClient: DemoGoals(), tokenProvider: { "demo" }))
                }
            case "goals":
                NavigationStack {
                    GoalsView(store: GoalStore(client: DemoGoals(), plannedSessionClient: nil, profileClient: nil, activityClient: nil, tokenProvider: { "demo" }))
                }
            case "equipment":
                NavigationStack {
                    EquipmentView(client: DemoEquipment(), tokenProvider: { "demo" })
                }
            case "map":
                NavigationStack {
                    ActivityDetailView(activity: "demo-map", client: DemoActivities(), tokenProvider: { "demo" })
                }
            case "activity-swim":
                NavigationStack {
                    ActivityDetailView(activity: "demo-swim", client: DemoActivities(), tokenProvider: { "demo" })
                }
            case "activity-strength":
                NavigationStack {
                    ActivityDetailView(activity: "demo-strength", client: DemoActivities(), tokenProvider: { "demo" })
                }
            case "meal":
                NavigationStack { DemoMealPage() }
            case "meals":
                NavigationStack { DemoMealsSection() }
            case "describe":
                NavigationStack {
                    FoodDescribePage(trainingDayId: TrainingDayId.today(now: .now), meal: .lunch, client: DemoFoodLog(), tokenProvider: { "demo" }, isProOverride: true, initialDescription: "Un œuf mayo en entrée, un kebab frites et une mousse au chocolat") { _ in }
                }
            case "describe-photo", "describe-photo-free", "describe-photo-refused":
                // The wait (8 s in the demo client), then the review — or the server's refusal.
                // Pro: the coach's reading, an unsure food and its alternatives. Free: the count,
                // the sources and the one Pro line (`docs/adr/0080`).
                let isPro = screen != "describe-photo-free"
                let log = DemoFoodLog(refusesPhoto: screen == "describe-photo-refused", isPro: isPro)
                NavigationStack {
                    FoodDescribePage(
                        trainingDayId: TrainingDayId.today(now: .now), meal: .lunch,
                        client: log,
                        tokenProvider: { "demo" }, isProOverride: isPro,
                        allowance: MealPhotoAllowance(client: log, tokenProvider: { "demo" }),
                        arrivingPhoto: .constant(DemoFoodLog.mealPhoto.map(MealPhotoArrival.ready) ?? .none)
                    ) { _ in }
                }
            case "describe-photo-cap":
                // A Free athlete's week spent: the next photo opens in three days.
                NavigationStack {
                    MealPhotoCapTeaser(quota: V1MealPhotoQuota(
                        tier: "free", limit: 3, remaining: 0, window: "week", nextAt: Date.now.addingTimeInterval(3 * 86_400)
                    ))
                    .navigationTitle("Photographier mon repas")
                    .navigationBarTitleDisplayMode(.inline)
                }
            case "photo-notice":
                Color.clear.sheet(isPresented: .constant(true)) { PhotoSendingNoticeSheet() }
            case "food-add":
                Color.clear.sheet(isPresented: .constant(true)) {
                    FoodAddSheet(
                        store: FoodLogStore(client: DemoFoodLog(), tokenProvider: { "demo" }),
                        request: FoodAddRequest(meal: .lunch)
                    )
                }
            case "portion":
                NavigationStack {
                    FoodPortionPage(product: DemoFoodLog.pasta, lastGrams: 200, meal: .dinner) { _, _, _ in }
                }
            case "compliance":
                if let analysis = try? JSONDecoder().decode(V1PlannedSessionAnalysis.self, from: Data("""
                {"complianceScore":72,"verdict":"too_hard","summary":"Les trois blocs sont faits, mais plus vite que prévu : tu es sorti de la zone tempo sur le dernier.",
                 "strengths":["Les trois blocs sont tenus","Durée respectée : 58 min pour 55 prévues"],
                 "improvements":["Allure 4:11 /km pour 4:20 – 4:30 prévus","Zone 4 au lieu de 3 sur le dernier bloc"],
                 "remarks":["Fréquence cardiaque moyenne 162 bpm"],
                 "recommendation":"Garde l'allure du premier bloc sur les trois : c'est là que le tempo travaille."}
                """.utf8)) {
                    ComplianceDetailSheet(title: "Tempo 3 × 10 min", analysis: analysis, onUnlink: {}, onReanalyze: {}, onDiscuss: {})
                }
            case "notifications":
                NavigationStack { NotificationPrefsView(profileClient: DemoEquipment(), tokenProvider: { "demo" }) }
            case "account":
                NavigationStack { AccountView(profileClient: DemoEquipment(), tokenProvider: { "demo" }, modelContext: nil) }
            case "proposal":
                ScrollView {
                    VStack(spacing: SharpitSpacing.sm) {
                        let steps = [String(localized: "15 min échauffement en aisance"), String(localized: "5 × 4 min au seuil, récup 90 s"), String(localized: "10 min retour au calme")]
                        ForEach([
                            ("a", "tool-createPlannedSession", CoachProposal.Status.awaiting(approvalId: "a")),
                            ("b", "tool-deletePlannedSession", .awaiting(approvalId: "b")),
                            ("c", "tool-createPlannedSession", .applied),
                            ("d", "tool-updatePlannedSession", .refused),
                            ("e", "tool-updatePlannedSession", .failed(String(localized: "Créneau déjà pris"))),
                            ("f", "tool-createPlannedSession", .accepted),
                        ], id: \.0) { id, tool, status in
                            CoachProposalCard(
                                proposal: CoachProposal(
                                    id: id, toolType: tool, status: status, headline: String(localized: "Seuil 5 × 4 min"),
                                    date: String(localized: "mar. 17 nov."), intentLine: String(localized: "Course · 55 min · Seuil · charge 78"),
                                    steps: id == "a" ? steps : []
                                ),
                                onAnswer: { _, _ in }
                            )
                        }
                    }
                    .padding(SharpitSpacing.pageInset)
                }
                .background(SharpitColor.card)
            case "targets":
                DemoTargetsSheet()
            case "widgets":
                DemoWidgetSeed()
            case "ownfood":
                NavigationStack {
                    FoodCustomPage(purpose: .edit(DemoFoodLog.pasta), save: { _ in DemoFoodLog.pasta }, onSaved: { _ in })
                }
            case "recipe":
                NavigationStack {
                    FoodRecipePage(recipe: DemoFoodLog.pasta, client: DemoFoodLog(), tokenProvider: { "demo" }, onSave: { _ in DemoFoodLog.pasta }, onSaved: { _ in })
                }
            case "forme":
                ScrollView {
                    if let load = DemoDataset.decode(V1TrainingLoad.self, DemoDataset.trainingLoad) {
                        TrainingLoadCard(load: load).padding(24)
                    }
                }
            case "analyses":
                NavigationStack { DemoAnalysesPage() }
            case "blood":
                NavigationStack { BloodTestsView(client: DemoBloodTests(), tokenProvider: { "demo" }) }
            case "priorities":
                NavigationStack { SourcePrioritiesView(client: DemoSourcePrefs(), tokenProvider: { "demo" }) }
            case "trips":
                NavigationStack { PlanTripsView(client: DemoCoachMemory(), tokenProvider: { "demo" }) }
            case "privacy":
                NavigationStack { PrivacySettingsView(client: DemoPrivacyConsents(), tokenProvider: { "demo" }) }
                    .environment(\.noteKindSuggester, DemoNoteKindSuggester())
            case "privacy-ai-off", "privacy-ai-loading":
                // Apple Intelligence switched off, then still downloading: the line says what to do.
                NavigationStack { PrivacySettingsView(client: DemoPrivacyConsents(), tokenProvider: { "demo" }) }
                    .environment(\.noteKindSuggester, DemoNoteKindSuggester(
                        modelState: screen == "privacy-ai-off" ? .notEnabled : .downloading
                    ))
            case "features":
                NavigationStack { FeaturesView(store: FeatureStore(client: DemoEquipment()), tokenProvider: { "demo" }) }
            case "savedmeals":
                NavigationStack { DemoSavedMealsPage() }
            case "quality":
                NavigationStack {
                    List {
                        if let health = DemoDataset.decode(V1FoodHealth.self, DemoDataset.foodHealth) {
                            FoodHealthSections(health: health)
                        }
                    }
                    .sharpitGroupedList()
                    .navigationTitle("Pâtes à la bolognaise")
                }
            case "coach-usage":
                // The bar's gauge in its three states, the sheet when the budget runs low, and a
                // table too wide for the screen, stacked rather than scrolled sideways.
                NavigationStack {
                    ScrollView {
                        SharpitMarkdownText(markdown: """
                        | Séance | Durée | Charge | Allure cible | Zone |
                        | --- | --- | --- | --- | --- |
                        | Tempo seuil | 45 min | 35 | 5:20–5:38/km | Z3 |
                        | Sortie longue vélo | 2 h 30 | 120 | 170–185 W | Z2 |
                        """)
                        .padding(24)
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { Button {} label: { CoachUsageBarIcon(level: .ample) } }
                        ToolbarItem(placement: .topBarTrailing) { Button {} label: { CoachUsageBarIcon(level: .low) } }
                        ToolbarItem(placement: .topBarTrailing) { Button {} label: { CoachUsageBarIcon(level: .spent) } }
                    }
                    .sheet(isPresented: .constant(true)) {
                        CoachUsageSheet(
                            quota: V1CoachQuota(isPro: true, dailyQuestions: 62, remainingQuestions: 9, usedRatio: 0.86, retryAfterSeconds: nil)
                        ) {}
                    }
                }
            case "auth-buttons":
                // Apple's and Google's buttons side by side: same shape, height and type weight.
                Color.clear.sheet(isPresented: .constant(true)) {
                    VStack(spacing: 12) {
                        SharpitAppleSignInButton {}
                        SharpitGoogleSignInButton {}
                    }
                    .padding(24)
                    .presentationDetents([.height(220)])
                }
            case "coach-usage-free":
                Color.clear.sheet(isPresented: .constant(true)) {
                    CoachUsageSheet(
                        quota: V1CoachQuota(isPro: false, dailyQuestions: 0, remainingQuestions: 0, usedRatio: 1, retryAfterSeconds: nil)
                    ) {}
                }
            case "coachcards":
                ScrollView {
                    VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                        ForEach(DemoDataset.coachServerCards(named: ProcessInfo.processInfo.arguments) ?? [DemoDataset.coachDayScores, DemoDataset.coachTargetBand, DemoDataset.coachSleepVsReadiness, DemoDataset.coachNutritionDay, DemoDataset.coachTrainingLoad, DemoDataset.coachWeekAhead], id: \.self) { json in
                            if let part = DemoDataset.decode(JSONValue.self, json), let card = CoachDataCard(part: part) {
                                CoachDataCardView(card: card)
                            }
                        }
                        CoachFollowUpsView(suggestions: [
                            String(localized: "Pourquoi ma VFC baisse cette semaine ?"),
                            String(localized: "Décale ma sortie longue à dimanche"),
                            String(localized: "Que manger avant la séance de seuil ?"),
                        ]) { _ in }
                    }
                    .padding(24)
                }
            case "feeling":
                Color.clear.sheet(isPresented: .constant(true)) { DemoSubjectiveSheet() }
            case "brick-evaluation":
                Color.clear.sheet(isPresented: .constant(true)) { DemoBrickEvaluationSheet() }
            case "goal":
                NavigationStack { DemoGoalPage() }
            case "thresholds":
                NavigationStack {
                    ThresholdsView(client: AthleteProfileClient(), tokenProvider: { "demo" })
                }
            case "consent":
                PrivacyConsentWallView(reason: .documents, initial: nil, client: PrivacyConsentClient(), tokenProvider: { "demo" }) { _ in }
            case "connections":
                NavigationStack {
                    ConnectionsView(
                        appleHealth: AppleHealthSource(reader: HealthKitReader(), client: SharpitClient()),
                        appleCalendar: AppleCalendarSource(client: SharpitClient()),
                        syncClient: SharpitClient(),
                        tokenProvider: { "demo" }
                    )
                }
            case "ressenti":
                Color.clear.sheet(isPresented: .constant(true)) {
                    RessentiDuJourSheet(client: WellnessClient(), tokenProvider: { "demo" }, athleteId: "demo", onSaved: { _ in })
                }
            case "effort":
                if let effort = Self.effort {
                    NavigationStack {
                        ScrollView { EffortSections(effort: effort).padding(.top, SharpitSpacing.md) }
                            .cliniqueSheet(wash: .good, height: 240)
                            .toolbar {
                                ToolbarItem(placement: .topBarLeading) { Button {} label: { Image(systemName: "chevron.left") } }
                                ToolbarItem(placement: .topBarTrailing) { Button(DayDetailDatePicker.shortDay(.now)) {} .foregroundStyle(SharpitColor.foreground) }
                            }
                    }
                }
            case "muscles":
                NavigationStack {
                    MuscleFreshnessView(store: MuscleFreshnessStore(client: DemoMuscleFreshness(), tokenProvider: { "demo" }))
                }
            case "muscles-card":
                let store = MuscleFreshnessStore(client: DemoMuscleFreshness(), tokenProvider: { "demo" })
                NavigationStack {
                    ScrollView { MuscleFreshnessCard(store: store).padding(24) }
                        .task { await store.load() }
                }
            case "coach-memory":
                NavigationStack {
                    CoachMemoryView(
                        client: DemoCoachMemory(), checkInClient: DemoCoachCheckIns(),
                        zones: SensitiveZonesStore(client: DemoZones(), tokenProvider: { "demo" }),
                        tokenProvider: { "demo" }
                    )
                }
            case "morning-check":
                Color.clear.sheet(isPresented: .constant(true)) {
                    MorningZoneCheckSheet(
                        check: DemoMorningCheck.check, client: DemoMorningCheck(), tokenProvider: { "demo" }
                    ) { _ in }
                }
            case "coach-note", "coach-note-on":
                // A free note that reads as an injury: « coach-note » asks the on-device consent,
                // « coach-note-on » has it and shows the model's suggestion (Apple Intelligence on the Mac).
                let _ = UserDefaults.standard.set(
                    screen == "coach-note-on" ? OnDeviceSuggestionsPreference.on.rawValue : OnDeviceSuggestionsPreference.undecided.rawValue,
                    forKey: OnDeviceSuggestionsPreference.storageKey
                )
                NavigationStack {
                    CoachMemoryEntryForm(
                        store: CoachMemoryStore(client: DemoCoachMemory(), tokenProvider: { "demo" }),
                        kinds: [.note], entry: nil,
                        prefill: {
                            var draft = MemoryEntryDraft(type: .note)
                            draft.note = "Gêne au tendon d'Achille gauche depuis la sortie longue de dimanche"
                            return draft
                        }()
                    )
                }
                // The simulator answers « available » but refuses to run the model, so the demo
                // stands in for it; the real reading is measured on device and in the evals.
                .environment(\.noteKindSuggester, DemoNoteKindSuggester())
            case "coach-checkin":
                NavigationStack {
                    CoachCheckInForm(store: CoachCheckInsStore(client: DemoCoachCheckIns(), tokenProvider: { "demo" }))
                }
            case "zone-report", "zone-report-filled", "zone-report-bottom", "zone-report-neck":
                SensitiveZoneFormSheet(
                    draft: screen == "zone-report" ? SensitiveZoneDraft() : screen == "zone-report-neck" ? DemoZoneReport.neck : DemoZoneReport.filled,
                    bodyParts: DemoZoneReport.bodyParts,
                    isNew: true
                ) { _ in true }
                .defaultScrollAnchor(screen.hasSuffix("bottom") ? .bottom : .top)
            case "zone-delete":
                Color.clear.sheet(isPresented: .constant(true)) {
                    ZoneDeleteConfirmation(title: "Genou gauche", onDelete: {}, onResolve: {})
                }
            case "zone-stage":
                DemoZoneStage()
            case "zone-detail":
                DemoZoneScreen { store in
                    NavigationStack { SensitiveZoneDetailView(store: store, zoneId: "z1") }
                }
            case "zone-checkin":
                DemoZoneScreen { store in
                    if let zone = store.zone("z1") {
                        ZoneCheckinSheet(zone: zone, sessions: store.recentSessions, start: ZoneCheckinDraft(severity: 2)) { _ in true }
                    }
                }
            case "zone-edit":
                DemoZoneScreen { store in
                    if let zone = store.zone("z1") {
                        SensitiveZoneFormSheet(
                            draft: SensitiveZoneDraft(zone: zone, offered: store.zones?.bodyParts ?? []),
                            bodyParts: store.zones?.bodyParts ?? [],
                            isNew: false,
                            onSave: { _ in true },
                            onDelete: { true }
                        )
                    }
                }
            case "zones":
                NavigationStack {
                    SensitiveZonesView(store: SensitiveZonesStore(client: DemoZones(), tokenProvider: { "demo" }))
                }
            case "settings":
                // Live clients with a demo token: the rows show what they hold offline.
                SettingsView(
                    appleHealth: AppleHealthSource(reader: HealthKitReader(), client: SharpitClient()),
                    appleCalendar: AppleCalendarSource(client: SharpitClient()),
                    syncClient: SharpitClient(),
                    profileClient: AthleteProfileClient(),
                    displayMode: DisplayModeStore(client: AthleteProfileClient()),
                    features: FeatureStore(client: AthleteProfileClient()),
                    tokenProvider: { "demo" },
                    modelContext: nil
                )
            case "plan":
                TabView {
                    Tab("Plan", systemImage: "calendar") {
                        PlanView(
                            client: DemoPlan(), linker: PlannedSessionClient(),
                            activityClient: DemoActivities(), memoryClient: DemoCoachMemory(), tokenProvider: { "demo" }
                        )
                    }
                }
            case "activity":
                TabView {
                    Tab(ShellDestination.activity.title, systemImage: ShellDestination.activity.systemImage) {
                        ActivityView(client: DemoActivities(), tokenProvider: { "demo" })
                    }
                }
            case "morning-easing":
                ScrollView {
                    MorningProposalCard(proposal: DemoBody.easingProposal, onAnswer: { _ in })
                        .padding(SharpitSpacing.md)
                }
            case "morning-detail", "morning-detail-low":
                let proposal = screen == "morning-detail" ? DemoBody.raisingProposal : DemoBody.easingProposal
                Color.clear.sheet(isPresented: .constant(true)) {
                    SessionChangeSheet(proposal: proposal, hue: SharpitSportTone.hue(for: screen == "morning-detail" ? .bike : .run)) { EmptyView() }
                }
            case "coach-actions":
                // The coach's ways in, as an empty thread shows them over the box.
                VStack {
                    Spacer()
                    CoachQuickActionList(actions: CoachQuickAction.offered(), showsDividers: false, onPick: { _ in }, inset: SharpitSpacing.xs)
                        .padding(.horizontal, SharpitSpacing.pageInset)
                        .padding(.bottom, 120)
                }
            case "home-cards":
                // Résumé's two cards a demo day lacks: the week written ahead and last week's review.
                ScrollView {
                    VStack(spacing: SharpitSpacing.md) {
                        WeekReviewHomeCard(review: V1WeeklyReview(
                            id: "demo", weekStart: "2026-12-07", content: "",
                            stats: {
                                var stats = V1WeeklyStats()
                                stats.dailyLoad = [62, nil, 85, 40, nil, 120, 70]
                                stats.sessionsCompleted = 4
                                stats.sessionsPlanned = 5
                                stats.totalDurationMin = 312
                                stats.totalLoad = 377
                                stats.prevTotalLoad = 342
                                return stats
                            }(),
                            generatedAt: .now
                        )) {}
                        PlanHorizonCard(horizon: V1TodayPlanHorizon(startDate: "2026-12-21", sessionCount: 5)) {}
                        if let sleep = Self.sleep { TonightSection(sleep: sleep) {} }
                    }
                    .padding(SharpitSpacing.lg)
                }
            case "today-extras":
                ScrollView {
                    VStack(spacing: SharpitSpacing.md) {
                        MorningProposalCard(
                            proposal: DemoBody.raisingProposal,
                            onCheckIn: {},
                            onAnswer: { _ in }
                        )
                        ConsistencyStrip(
                            consistency: V1TodayConsistency(
                                days: (0..<7).map { index in
                                    V1TodayConsistencyDay(
                                        date: "2026-10-\(13 + index)",
                                        weekdayLabel: ["L", "M", "M", "J", "V", "S", "D"][index],
                                        dayOfMonth: 13 + index,
                                        hasActivity: [true, false, true, true, false, false, false][index],
                                        isToday: index == 3,
                                        isFuture: index > 3
                                    )
                                },
                                thisWeekSessionCount: 3
                            ),
                            consecutiveWeeks: 6
                        ) {}
                        ResumeNutritionSection(phase: .loaded(NutritionReadout.placeholderDay)) {}
                        TodayTimelineStrip(events: [
                            V1DayTimelineEvent(kind: "wake", minuteOfDay: 422, title: String(localized: "Réveil"), detail: String(localized: "7 h 32 de sommeil")),
                            V1DayTimelineEvent(kind: "checkin", minuteOfDay: 450, title: String(localized: "Check-in du matin"), detail: nil),
                            V1DayTimelineEvent(kind: "session", minuteOfDay: 1080, title: String(localized: "Seuil 40 min"), detail: String(localized: "Prévue")),
                        ])
                    }
                    .padding(SharpitSpacing.pageInset)
                }
                .background(SharpitCanvasBackground())
            case "strength", "strength-dock":
                // The session run by the app: « Réduire » slides it away, the bar brings it back.
                GalleryWorkoutDockDemo(session: Self.strengthSession)
            case "strength-pair":
                GalleryWorkoutDockDemo(session: Self.pairSession)
            case "strength-log":
                // A session logged by hand: the same sets view, empty, with its exercise search.
                GuidedStrengthWorkoutView(
                    session: .logging(title: String(localized: "Séance libre"), exercises: [
                        StrengthExerciseDraft(name: "Développé couché", sets: 3, reps: 8, weightKg: 60),
                    ]),
                    finish: nil,
                    logging: GuidedStrengthLogging(tokenProvider: { "demo" }) { _ in }
                )
            case "exercise-motions":
                // Every bundled motion in one scene, to check them at a glance (-SharpitMotionPhase 0…1).
                ExerciseMotionsGallery(phase: UserDefaults.standard.object(forKey: "SharpitMotionPhase").map { _ in UserDefaults.standard.double(forKey: "SharpitMotionPhase") })
            case "exercise-thumbs":
                // Fifteen motions' stills a page, in name order, each a 120 pt cell from (21, 100):
                // what `scripts/exercise-thumbs.sh` captures and cuts (-SharpitThumbPage n).
                let names = ExerciseMotionLibrary.file.motions.keys.sorted()
                let page = Array(names.dropFirst(UserDefaults.standard.integer(forKey: "SharpitThumbPage") * 15).prefix(15))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<5, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(page.dropFirst(row * 3).prefix(3), id: \.self) { name in
                                if let motion = ExerciseMotionLibrary.file.motions[name] {
                                    ExerciseMannequinView(motion: motion, frozenPhase: motion.still ?? 0.5, isInteractive: false)
                                        .frame(width: 120, height: 120)
                                }
                            }
                        }
                    }
                }
                .padding(.leading, 21)
                .padding(.top, 100)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // Dark pass (`scripts/exercise-thumbs.sh … dark`): the simulator is dark, the cells sit on black.
                .background(UserDefaults.standard.bool(forKey: "SharpitThumbDark") ? Color.black : Color.white)
                .ignoresSafeArea()
            case "exercise-3d":
                // One exercise's mannequin as its sheet shows it (-SharpitMotion <name>, default the bench press).
                ExerciseMannequinView(
                    motion: ExerciseMotionLibrary.file.motions[UserDefaults.standard.string(forKey: "SharpitMotion") ?? "bench-press"]
                        ?? ExerciseMotionLibrary.file.motions.values.first!,
                    frozenPhase: UserDefaults.standard.object(forKey: "SharpitMotionPhase").map { _ in UserDefaults.standard.double(forKey: "SharpitMotionPhase") }
                )
                .frame(height: 320)
                .padding(SharpitSpacing.pageInset)
            case "exercise-progression":
                NavigationStack {
                    ExerciseProgressionPage(name: "Développé couché", tokenProvider: { "demo" }, preloaded: [
                        ("2026-09-20", 50.0), ("2026-10-01", 55), ("2026-10-12", 55), ("2026-10-24", 60), ("2026-11-08", 62.5), ("2026-11-20", 65),
                    ].map { day, kg in
                        V1ExerciseSession(date: day, blocks: [.init(sets: 4, reps: 8, weightKg: kg, durationSec: nil)], bestWeightKg: kg, bestDurationSec: nil, volumeKg: kg * 32)
                    })
                }
            case "exercise-picker":
                Color.clear.sheet(isPresented: .constant(true)) {
                    ExercisePickerSheet(library: [
                        V1StrengthExercise(
                            name: "Développé couché", athleteNote: "Omoplates serrées, pieds au sol", sessions: 6,
                            last: .init(date: "2026-11-10", sets: 4, reps: 8, weightKg: 60, durationSec: nil),
                            best: .init(weightKg: 70, reps: 5)
                        ),
                        V1StrengthExercise(
                            name: "Gainage planche", note: "Zone travaillée : Tronc",
                            last: .init(date: "2026-11-08", sets: 3, reps: 1, weightKg: nil, durationSec: 45),
                            best: .init(durationSec: 90)
                        ),
                    ]) { _ in }
                }
            case "live-session-day":
                // « Séance du jour » as the server's push starts it, to look at it on the lock screen.
                LiveSessionDayDemo()
            case "checkin":
                CheckinDemo()
            case "stress":
                NavigationStack {
                    ScrollView { StressDemo.cards }
                        .background(SharpitCanvasBackground())
                        .navigationTitle("Valeurs extrêmes")
                }
            case "stress-sleep":
                if let sleep = StressDemo.sleep {
                    NavigationStack {
                        ScrollView { SleepSections(sleep: sleep) }
                            .cliniqueSheet(wash: .sleep)
                            .navigationTitle("Sommeil")
                    }
                }
            case "stress-strength", "stress-strength-many":
                // « many »: forty exercises, to check the strip and the reorder column stay light.
                if let session = screen == "stress-strength-many" ? StressDemo.manyExercises : StressDemo.strengthSession {
                    GuidedStrengthWorkoutView(
                        session: session,
                        finish: GuidedStrengthFinishContext(
                            client: ActivityClient(),
                            linker: PlannedSessionClient(),
                            tokenProvider: { "demo" }
                        )
                    )
                }
            case "form", "form-stress", "form-stress-bottom":
                ActivityFormSheet(
                    mode: .create,
                    draft: screen == "form" ? .new() : StressDemo.formDraft,
                    client: DemoActivityMutator(),
                    tokenProvider: { "demo" },
                    onSaved: { _ in }
                )
                .defaultScrollAnchor(screen.hasSuffix("bottom") ? .bottom : .top)
            case "session-edit", "session-edit-stress": // The planned session written in place (docs/adr/0051).
                DemoSessionEdit(isStress: screen.hasSuffix("stress"))
            case "form-edit", "form-edit-stress":
                ActivityFormSheet(
                    mode: .edit(id: "demo"),
                    draft: screen == "form-edit" ? DemoSessionEdit.doneRun : StressDemo.formDraft,
                    client: DemoActivityMutator(),
                    tokenProvider: { "demo" },
                    onSaved: { _ in }
                )
            case "session", "session-weather":
                // Full screen rather than in its sheet: the simulator cannot drag a detent open.
                PlannedSessionDrawer(
                    preview: screen == "session" ? .demo : .demoRainyRecalibrated,
                    watch: SessionWatchContext(
                        session: V1PlannedSessionItem(id: "demo", date: PlannedSessionPreview.demoDate, type: "RUN"),
                        client: GarminWorkoutClient(),
                        tokenProvider: { "demo" },
                        onSent: {}
                    ),
                    onDiscussWithCoach: { _ in }
                )
            case "signals":
                Color.clear.sheet(isPresented: .constant(true)) {
                    JournalPrefsDrawer(store: JournalStore(client: DemoJournal(), tokenProvider: { "demo" }))
                }
            case "caffeine":
                Color.clear.sheet(isPresented: .constant(true)) {
                    CaffeineInputSheet(store: JournalStore(client: DemoJournal(), tokenProvider: { "demo" }))
                }
            case "session-strength":
                ScrollView {
                    PlannedSessionSummary(
                        preview: .demo,
                        steps: [
                            V1PlannedSessionStep(key: "a", label: "Développé couché", detail: "4 × 8 · 60 kg", target: nil, notes: "Repos 90 s"),
                            V1PlannedSessionStep(key: "b", label: "Tractions", detail: "3 × 10", target: nil, notes: nil),
                            V1PlannedSessionStep(key: "c", label: "Gainage planche", detail: "3 × 45 s", target: nil, notes: nil),
                            V1PlannedSessionStep(key: "d", label: "Rotation externe d'épaule à la bande élastique", detail: "2 × 15", target: nil, notes: "Tempo lent"),
                        ],
                        stepsAreDerived: false
                    ) { EmptyView() }
                    .padding(SharpitSpacing.pageInset)
                }
                .background(SharpitCanvasBackground())
            case "session-routines":
                // The routines drawer, writable: the session's own drawer only asks « Fait /
                // Raccourci / Sauté » with a plan editor, which the demo has none of.
                Color.clear.sheet(isPresented: .constant(true)) {
                    if let routines = PlannedSessionPreview.demo.routines {
                        SessionRoutinesSheet(routines: routines, durationMin: PlannedSessionPreview.demo.durationMin, onStatus: { _, _ in })
                    }
                }
            case "status":
                Color.clear.sheet(isPresented: .constant(true)) {
                    ActivityStatusButtonDemo()
                }
            default:
                TabView {
                    Tab {
                        // With its status and journal chips, as a signed-in athlete sees Résumé.
                        TodayView(
                            client: DemoToday(), tokenProvider: { "demo" },
                            activityStatusClient: DemoActivityStatus(status: .active),
                            journalClient: DemoJournal(), wellnessClient: WellnessClient(),
                            nutritionClient: DemoNutrition()
                        )
                    } label: { SharpitTabLabel(String(localized: "Résumé"), systemImage: "house") }
                    Tab {
                        PlanView(
                            client: DemoPlan(), linker: PlannedSessionClient(),
                            activityClient: DemoActivities(), tokenProvider: { "demo" }
                        )
                    } label: { SharpitTabLabel(String(localized: "Plan"), systemImage: "calendar") }
                    Tab { Color.clear } label: { SharpitTabLabel(ShellDestination.coach.title, systemImage: ShellDestination.coach.systemImage) }
                    Tab { Color.clear } label: { SharpitTabLabel(ShellDestination.activity.title, systemImage: ShellDestination.activity.systemImage) }
                    Tab { Color.clear } label: { SharpitTabLabel(String(localized: "Santé"), systemImage: "heart") }
                }
            }
        }
        // As `RootView` lays out its tabs, so a wide screen shows what the app shows.
        .sharpitRegularColumn()
        // The default shell is Résumé's: its wide margins as RootView draws them.
        .background { if !Self.namedScreens.contains(screen) { CliniqueBackdrop().ignoresSafeArea() } }
        .environment(router)
        .environment(toastCenter)
        .environment(Clerk.shared)
    }

    private static var sleep: V1SleepResponse? {
        let nights = (1...14).map { day in
            #"{ "date": "2026-10-\#(String(format: "%02d", day))", "minutes": \#(400 + (day * 37) % 110) }"#
        }.joined(separator: ",")
        let json = #"""
        {
          "apiVersion": 1, "trainingDayId": "2026-10-14", "nightStatus": "present", "empty": null,
          "score": 86, "adequacy": { "key": "EXCELLENT", "label": "\#(String(localized: "Ta meilleure nuit de la semaine."))" },
          "durationMin": 452, "targetMin": 480, "targetDeltaMin": -28, "delta7dMin": 32,
          "stages": { "deepMin": 92, "remMin": 110, "lightMin": 228, "awakeMin": 22 },
          "bedtimeMin": 1390, "wakeMin": 422,
          "breakdown": { "durationScore": 94, "architectureScore": 91, "restorativeRatio": 0.88 },
          "averages": { "score": 78, "durationMin": 434.4, "deepPct": 17.2, "remPct": 23, "nights": 7 },
          "regularityMin": 35.4, "recommendedBedtimeMin": 1350, "recommendedDurationMin": 495,
          "debt7Min": 96, "debt14Min": 150, "recoveryNote": null,
          "history": [\#(nights)],
          "insights": [{ "tone": "good", "title": "\#(String(localized: "Sommeil profond"))", "detail": "\#(String(localized: "32 minutes au-dessus de ton habitude."))" }],
          "confidencePct": 74
        }
        """#
        return try? JSONDecoder().decode(V1SleepResponse.self, from: Data(json.utf8))
    }

    /// Two exercises done in turn, then one alone (SHARPIT ADR-233).
    private static var pairSession: GuidedStrengthSession? {
        func exercise(_ name: String, kg: Double, rest: Double, group: String?, order: Double) -> JSONValue {
            .object([
                "exercise": .string(name), "sets": .number(3), "reps": .number(8), "weightKg": kg > 0 ? .number(kg) : .null, "restSec": .number(rest),
                "restMode": .string("time"), "group": group.map(JSONValue.string) ?? .null, "order": .number(order),
            ])
        }
        return GuidedStrengthSession.make(
            title: String(localized: "Renfo"), plannedSessionId: nil,
            prescription: .object(["version": .number(1), "sets": .array([
                exercise("Squat gobelet", kg: 23.5, rest: 30, group: "A", order: 0),
                exercise("Rowing haltère", kg: 16, rest: 105, group: "A", order: 1),
                exercise("Soulevé de terre roumain", kg: 40, rest: 30, group: "B", order: 2),
                .object([
                    "exercise": .string("Planche latérale"), "sets": .number(3), "reps": .number(0), "durationSec": .number(30),
                    "perSide": .bool(true), "restSec": .number(60), "restMode": .string("time"), "group": .string("B"), "order": .number(3),
                ]),
                exercise("Curl", kg: 10, rest: 60, group: nil, order: 4),
            ])])
        )
    }

    private static var strengthSession: GuidedStrengthSession? {
        func exercise(_ name: String, sets: Int, reps: Int, kg: Double, order: Int) -> JSONValue {
            .object([
                "exercise": .string(name), "sets": .number(Double(sets)), "reps": .number(Double(reps)),
                "weightKg": .number(kg), "restSec": .number(90), "order": .number(Double(order)),
            ])
        }
        return GuidedStrengthSession.make(
            title: String(localized: "Push day"),
            plannedSessionId: nil,
            prescription: .object([
                "version": .number(1),
                "sets": .array([
                    exercise(String(localized: "Développé couché"), sets: 4, reps: 8, kg: 100, order: 0),
                    exercise(String(localized: "Développé militaire"), sets: 4, reps: 8, kg: 60, order: 1),
                    exercise(String(localized: "Écarté poulie"), sets: 3, reps: 12, kg: 20, order: 2),
                    .object([
                        "exercise": .string(String(localized: "Étirement des fléchisseurs de la hanche")),
                        "sets": .number(3), "reps": .number(0), "durationSec": .number(30),
                        "perSide": .bool(true), "order": .number(3),
                    ]),
                ]),
            ])
        )
    }
}
/// The figures and words no screen was drawn for — a six-figure volume, a name that runs two
/// lines, a night of 23 h, a streak of 999 weeks — to check in the simulator (iPhone mini, the
/// largest Dynamic Type, dark) that nothing clips, overlaps or traps.
/// `defaults write app.sharpit.ios SharpitScreenDemo stress|stress-sleep|stress-strength`.
private enum StressDemo {
    static let longName = String(localized: "Développé couché prise serrée sur banc incliné à 30° avec chaînes et élastiques")

    static var formDraft: ActivityDraft {
        var draft = ActivityDraft(date: .now.addingTimeInterval(-86_400))
        draft.sport = .run
        draft.title = longName
        draft.durationMin = 1435
        draft.distanceText = "999,99"
        draft.elevationText = "88888"
        draft.avgHrText = "219"
        draft.rpe = 10
        draft.feeling = .veryBad
        draft.notes = String(repeating: "Jambes lourdes, vent de face. ", count: 12)
        return draft
    }

    @MainActor static var cards: some View {
        VStack(spacing: SharpitSpacing.md) {
            ActivityStrengthSection(exercises: StrengthExerciseReadout.exercises(from: [
                V1ActivityStrengthSet(exercise: longName, sets: 12, reps: 30, durationSec: nil, weightKg: 287.5),
                V1ActivityStrengthSet(exercise: String(localized: "Squat"), sets: 10, reps: 10, durationSec: nil, weightKg: 1_250),
                V1ActivityStrengthSet(exercise: String(localized: "Gainage"), sets: 99, reps: 0, durationSec: 5_400, weightKg: nil),
                V1ActivityStrengthSet(exercise: String(localized: "Tractions"), sets: 3, reps: 12, durationSec: nil, weightKg: nil),
            ]))
            MorningProposalCard(
                proposal: V1TodayMorningProposal(
                    checkInDone: false,
                    decisionId: "d", sessionId: "s", direction: .down,
                    changeSummary: String(localized: "Seuil raccourci de 2 h 30 à 45 min et passé en endurance fondamentale stricte"),
                    why: String(repeating: String(localized: "Ta VFC est très sous ta moyenne, la nuit a été courte et ta charge aiguë dépasse ta charge chronique. "), count: 4),
                    from: .init(intensityLabel: String(localized: "Seuil anaérobie lactique"), durationMin: 1_439, description: nil),
                    to: .init(intensityLabel: String(localized: "Endurance fondamentale"), durationMin: 0, description: nil)
                ),
                onCheckIn: {},
                onAnswer: { _ in }
            )
            ConsistencyStrip(
                consistency: V1TodayConsistency(
                    days: (0..<7).map { index in
                        V1TodayConsistencyDay(
                            date: "2026-10-\(13 + index)",
                            weekdayLabel: ["L", "M", "M", "J", "V", "S", "D"][index],
                            dayOfMonth: 13 + index,
                            hasActivity: true,
                            isToday: index == 6,
                            isFuture: false
                        )
                    },
                    thisWeekSessionCount: 99
                ),
                consecutiveWeeks: 999
            ) {}
            TodayTimelineStrip(events: [
                V1DayTimelineEvent(kind: "wake", minuteOfDay: 0, title: String(localized: "Réveil"), detail: String(localized: "23 h 59 de sommeil")),
                V1DayTimelineEvent(kind: "session", minuteOfDay: 1, title: longName, detail: longName),
                V1DayTimelineEvent(kind: "session", minuteOfDay: 1_439, title: String(localized: "Fin de journée"), detail: nil),
            ])
        }
        .padding(SharpitSpacing.pageInset)
    }

    static var sleep: V1SleepResponse? {
        let nights = (1...14).map { day in
            #"{ "date": "2026-10-\#(String(format: "%02d", day))", "minutes": \#(day.isMultiple(of: 2) ? 0 : 1_439) }"#
        }.joined(separator: ",")
        let json = #"""
        {
          "apiVersion": 1, "trainingDayId": "2026-10-14", "nightStatus": "present", "empty": null,
          "score": 100, "adequacy": { "key": "EXCELLENT", "label": "\#(longName)" },
          "durationMin": 1439, "targetMin": 480, "targetDeltaMin": 959, "delta7dMin": -1200,
          "stages": { "deepMin": 600, "remMin": 500, "lightMin": 300, "awakeMin": 39 },
          "bedtimeMin": 0, "wakeMin": 1439,
          "breakdown": { "durationScore": 100, "architectureScore": 0, "restorativeRatio": 1 },
          "averages": { "score": 3, "durationMin": 1439, "deepPct": 99.9, "remPct": 0, "nights": 999 },
          "regularityMin": 720, "recommendedBedtimeMin": 1439, "recommendedDurationMin": 1439,
          "debt7Min": 9999, "debt14Min": 99999, "recoveryNote": "\#(longName)",
          "history": [\#(nights)],
          "insights": [{ "tone": "good", "title": "\#(longName)", "detail": "\#(longName) \#(longName)" }],
          "confidencePct": 100
        }
        """#
        return try? JSONDecoder().decode(V1SleepResponse.self, from: Data(json.utf8))
    }

    /// Forty exercises: the nine of `strengthSession` again and again, each name told apart by a
    /// bracket (read past for the picture), the way a long circuit would be.
    static var manyExercises: GuidedStrengthSession? {
        let base = [
            String(localized: "Squat"), String(localized: "Curl"), String(localized: "Fentes marchées"),
            String(localized: "Traction (lestée)"), String(localized: "Soulevé de terre roumain"),
            String(localized: "Élévations latérales"), String(localized: "Tirage horizontal aux anneaux (Rowing)"),
            String(localized: "Mon exercice perso"),
        ]
        // « -SharpitManyExercises 1000 »: that many, each with a movement and a picture of its own.
        let count = max(40, UserDefaults.standard.integer(forKey: "SharpitManyExercises"))
        let known = count > 40 ? ExerciseMediaCatalog.browse : []
        let sets: [JSONValue] = (0..<count).map { index in
            .object([
                "exercise": .string(known.isEmpty ? "\(base[index % base.count]) (\(index / base.count + 1))" : known[index % known.count].name),
                "exerciseCatalogId": known.isEmpty ? .null : .string(known[index % known.count].id),
                "sets": .number(3), "reps": .number(10), "weightKg": .number(20),
                "restSec": .number(90), "order": .number(Double(index)),
            ])
        }
        return GuidedStrengthSession.make(
            title: String(localized: "Circuit"),
            plannedSessionId: nil,
            prescription: .object(["version": .number(1), "sets": .array(sets)])
        )
    }

    static var strengthSession: GuidedStrengthSession? {
        func exercise(_ name: String, sets: Int, reps: Int, kg: Double, order: Int) -> JSONValue {
            .object([
                "exercise": .string(name), "sets": .number(Double(sets)), "reps": .number(Double(reps)),
                "weightKg": .number(kg), "restSec": .number(600), "order": .number(Double(order)),
            ])
        }
        // The strip's worst case: ten exercises (it scrolls), a name that runs three lines, one no motion
        // draws (no hero, the strength glyph), a lone set, a hold, and exercises done and half done.
        let names = [
            longName, String(localized: "Squat"), String(localized: "Curl"),
            String(localized: "Tirage horizontal aux anneaux (Rowing)"), String(localized: "Mon exercice perso"),
            String(localized: "Fentes marchées"), String(localized: "Traction (lestée)"),
            String(localized: "Soulevé de terre roumain"), String(localized: "Élévations latérales"),
        ]
        var sets: [JSONValue] = names.enumerated().map { offset, name in
            exercise(name, sets: offset == 2 ? 1 : 4, reps: offset == 0 ? 100 : 10, kg: offset == 1 ? 1_250 : 20, order: offset)
        }
        sets.append(.object([
            "exercise": .string(String(localized: "Gainage planche")), "sets": .number(2), "reps": .number(0),
            "durationSec": .number(5_400), "order": .number(Double(names.count)),
        ]))
        var session = GuidedStrengthSession.make(
            title: longName,
            plannedSessionId: nil,
            prescription: .object(["version": .number(1), "sets": .array(sets)])
        )
        // Squat and Curl finished, the long name half done: a done thumbnail, a partial one, the rest waiting.
        for target in session?.targets ?? []
        where target.exerciseName == names[1] || target.exerciseName == names[2] || (target.exerciseName == longName && target.setNumber <= 6) {
            session?.completeSet(id: target.id)
        }
        return session
    }
}

/// A week of prescriptions around today — two missed, today's key session, a brick ahead — to
/// check Plan's rows without an account, beside the sessions `DemoActivities` records.
/// A whole morning for Résumé: the fixture's verdict, a proposal waiting, the week's regularity
/// and the day's rail, so the page reads as an athlete's does.
private struct DemoToday: TodayServing {
    func today(trainingDayId: String, token: String) async throws -> V1TodayResponse {
        var day = try await FixtureTodayClient().today(trainingDayId: trainingDayId, token: token)
        day.sessions.append(V1TodaySession(
            id: "s2", kind: .done, title: String(localized: "Mobilité 15 min"), subtitle: String(localized: "Renforcement"),
            metrics: [V1TodayMetric(label: String(localized: "Durée"), value: "15", unit: "min")], sport: String(localized: "Renforcement")
        ))
        let calendar = Calendar.current
        let weekday = (calendar.component(.weekday, from: .now) + 5) % 7
        day.consistency = V1TodayConsistency(
            days: (0..<7).map { index in
                let date = calendar.date(byAdding: .day, value: index - weekday, to: .now) ?? .now
                return V1TodayConsistencyDay(
                    date: date.formatted(.iso8601.year().month().day()),
                    weekdayLabel: String(date.formatted(.dateTime.weekday(.narrow))),
                    dayOfMonth: calendar.component(.day, from: date),
                    hasActivity: index < weekday ? index != 1 : index == weekday,
                    isToday: index == weekday, isFuture: index > weekday
                )
            },
            thisWeekSessionCount: 3
        )
        day.morningProposal = V1TodayMorningProposal(
            checkInDone: false, decisionId: "d", sessionId: "s1", direction: .down,
            changeSummary: String(localized: "Seuil raccourci à 30 min"),
            why: String(localized: "Ta VFC est sous ta moyenne et la nuit a été courte."),
            from: .init(intensityLabel: String(localized: "Seuil"), durationMin: 40, description: nil),
            to: .init(intensityLabel: String(localized: "Endurance"), durationMin: 30, description: nil)
        )
        day.timeline = [
            V1DayTimelineEvent(kind: "wake", minuteOfDay: 422, title: String(localized: "Réveil"), detail: String(localized: "7 h 32 de sommeil")),
            V1DayTimelineEvent(kind: "meal", minuteOfDay: 465, title: String(localized: "Petit-déjeuner"), detail: "520 kcal"),
            V1DayTimelineEvent(kind: "session", minuteOfDay: 750, title: String(localized: "Mobilité 15 min"), detail: String(localized: "Faite"), state: "done"),
            V1DayTimelineEvent(kind: "session", minuteOfDay: 1080, title: String(localized: "Seuil 40 min"), detail: String(localized: "Prévue"), state: "planned"),
        ]
        return day
    }
}

private struct DemoNutrition: NutritionServing {
    func nutrition(trainingDayId: String, token: String) async throws -> V1NutritionResponse {
        await MainActor.run { NutritionReadout.placeholderResponse }
    }
}

struct DemoPlan: PlannedSessionServing {
    func plannedSessions(from: Date, to: Date, token: String) async throws -> [V1PlannedSessionItem] {
        // `-SharpitDemoLatency <ms>`: the network's wait, to time what a screen shows meanwhile.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-SharpitDemoLatency"), index + 1 < arguments.count,
           let milliseconds = Int(arguments[index + 1]) {
            try? await Task.sleep(for: .milliseconds(milliseconds))
        }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        return [
            V1PlannedSessionItem(id: "p1", date: day(-2), title: String(localized: "Natation · Technique 2 400 m"), type: "SWIM", durationMin: 55),
            V1PlannedSessionItem(id: "p2", date: day(-1), title: String(localized: "Course · Tempo 3 × 10 min"), type: "RUN", durationMin: 58, isKey: true),
            V1PlannedSessionItem(id: "p3", date: today, title: String(localized: "Vélo · Seuil 2 × 12 min"), type: "BIKE", durationMin: 75, isKey: true),
            V1PlannedSessionItem(id: "p4", date: day(1), title: String(localized: "Vélo"), type: "BIKE", durationMin: 100, brickGroupId: "b1", brickOrder: 0),
            V1PlannedSessionItem(id: "p5", date: day(1), title: String(localized: "Course"), type: "RUN", durationMin: 60, brickGroupId: "b1", brickOrder: 1),
            V1PlannedSessionItem(id: "p6", date: day(2), title: String(localized: "Course · Sortie longue"), type: "RUN", durationMin: 90),
        ].filter { $0.date >= from && $0.date <= to }
    }
}

/// Three weeks of done sessions around today, for Activité's list and Plan's done rows. A
/// session's detail is not served: the list is what the demo is for.
struct DemoActivities: ActivityServing {
    func activities(token: String) async throws -> [V1ActivityListItem] {
        let formatter = ISO8601DateFormatter()
        func date(_ daysAgo: Int) -> String {
            formatter.string(from: Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(-daysAgo) * 86_400 + 7 * 3_600))
        }
        let rows: [(String, String, Int, String, Int, Int)] = [
            ("a1", "RUN", 1, String(localized: "Tempo 3 × 10 min"), 3_480, 72),
            ("a2", "BIKE", 3, String(localized: "Endurance 1 h 45"), 6_300, 88),
            ("a3", "SWIM", 4, String(localized: "Technique 2 400 m"), 3_300, 41),
            ("a4", "STRENGTH", 6, String(localized: "Gainage"), 1_500, 18),
            ("a5", "RUN", 8, String(localized: "Sortie longue"), 5_700, 96),
            ("a6", "BIKE", 10, String(localized: "Seuil 3 × 12 min"), 5_400, 85),
            ("a7", "RUN", 13, String(localized: "Footing"), 2_700, 38),
            ("a8", "SWIM", 15, String(localized: "Endurance 2 000 m"), 2_900, 36),
        ]
        let json = "[" + rows.map { id, type, daysAgo, title, duration, load in
            #"{"id":"\#(id)","type":"\#(type)","date":"\#(date(daysAgo))","title":"\#(title)","duration":\#(duration),"load":\#(load)}"#
        }.joined(separator: ",") + "]"
        return try JSONDecoder().decode([V1ActivityListItem].self, from: Data(json.utf8))
    }

    /// A run with its recording (the map, the zones, the load) and a strength session (its
    /// muscles): the list's strength line opens the second, every other line the run.
    func activity(id: String, token: String) async throws -> V1ActivityDetail {
        if id == "demo-swim" {
            // 4 × 100 m, 2 × 200 m and 100 m of drills, in a 25 m pool.
            var lengths: [String] = []
            var clock = 0.0
            func swim(_ count: Int, _ seconds: Double, _ strokes: Int, _ stroke: String, rest: Double) {
                for index in 0..<count {
                    let time = seconds + Double(index % 2) * 1.5
                    lengths.append("{\"startSec\":\(clock),\"durationSec\":\(time),\"distanceM\":25,\"active\":true,\"strokes\":\(strokes),\"stroke\":\"\(stroke)\"}")
                    clock += time
                }
                lengths.append("{\"startSec\":\(clock),\"durationSec\":\(rest),\"distanceM\":0,\"active\":false,\"strokes\":null,\"stroke\":null}")
                clock += rest
            }
            for _ in 0..<4 { swim(4, 24, 15, "freestyle", rest: 20) }
            for _ in 0..<2 { swim(8, 26, 16, "freestyle", rest: 30) }
            swim(4, 32, 18, "drill", rest: 0)
            return try JSONDecoder().decode(V1ActivityDetail.self, from: Data("""
            {"id":"demo-swim","type":"SWIM","date":"2026-11-24T18:10:00Z","title":"Nat. piscine","duration":1475,"load":38,
             "swimMetrics":{"distanceM":900,"avgPaceSecPer100m":104,"avgHr":136,"sets":7,"swolf":41,"lengths":[\(lengths.joined(separator: ","))]}}
            """.utf8))
        }
        if id == "demo-strength" || id == "a4" {
            return try JSONDecoder().decode(V1ActivityDetail.self, from: Data("""
            {"id":"demo-strength","type":"STRENGTH","date":"2026-11-23T18:10:00Z","title":"Push day","duration":3300,"load":48,
             "loadImpact":{"ratio":0.9,"ctl":53,"band":"MODERATE"},"calories":310,
             "strengthSets":[
              {"exercise":"Développé couché","sets":4,"reps":8,"weightKg":70},
              {"exercise":"Développé militaire","sets":3,"reps":10,"weightKg":40},
              {"exercise":"Dips","sets":3,"reps":12,"weightKg":10},
              {"exercise":"Élévations latérales","sets":3,"reps":15,"weightKg":10},
              {"exercise":"Extension triceps à la poulie","sets":3,"reps":12,"weightKg":25}]}
            """.utf8))
        }
        return try JSONDecoder().decode(V1ActivityDetail.self, from: Data("""
        {"id":"demo-map","type":"RUN","date":"2026-11-12T07:30:00Z","title":"Tempo 3 × 10 min","duration":3480,"load":72,
         "weather":"{\\"city\\":\\"Annecy\\",\\"avgTempC\\":4}",
         "loadImpact":{"ratio":1.4,"ctl":51,"band":"HIGH"},
         "narrativeAnalysis":{"headline":"Un tempo tenu de bout en bout, porté par une bonne fraîcheur.","narrative":"Tu as tenu 4:41/km sur les trois blocs avec une fréquence cardiaque stable autour de 154 bpm. Le troisième bloc n'a pas dérivé : ton endurance au seuil progresse. Ta nuit de 7 h 35 t'a laissé de la marge. Garde ce rythme jeudi, sans chercher à aller plus vite."},
         "runMetrics":{"distanceM":12400,"elevationM":68,"paceSecPerKm":281,"avgHr":154,"calories":780}}
        """.utf8))
    }

    /// A loop around a lake, harder in its middle third.
    func activityStream(id: String, token: String) async throws -> V1ActivityStreamPayload {
        guard id != "demo-strength", id != "a4" else { throw SharpitAPIError.server }
        if id == "demo-swim" {
            // A pool swim's recording: heart rate alone, as Garmin sends it.
            let samples = stride(from: 0, to: 1_000, by: 5).map { second -> String in
                "{\"t\":\(second),\"d\":0,\"hr\":\(120 + 25 * sin(Double(second) / 90))}"
            }
            return try JSONDecoder().decode(V1ActivityStreamPayload.self, from: Data(
                "{\"available\":true,\"samples\":[\(samples.joined(separator: ","))]}".utf8
            ))
        }
        let count = 160
        let path = (0..<count).map { index -> String in
            let angle = Double(index) / Double(count - 1) * 2 * Double.pi
            return "[\(45.9 + 0.012 * sin(angle)),\(6.13 + 0.02 * cos(angle) + 0.004 * sin(2 * angle))]"
        }
        let samples = (0..<count).map { index -> String in
            let effort = sin(Double(index) / Double(count - 1) * Double.pi)
            return "{\"t\":\(index * 22),\"d\":\(index * 78),\"hr\":\(128 + 43 * effort),\"speed\":\(3.2 + 0.8 * effort)}"
        }
        return try JSONDecoder().decode(V1ActivityStreamPayload.self, from: Data(
            "{\"available\":true,\"path\":[\(path.joined(separator: ","))],\"samples\":[\(samples.joined(separator: ","))],\"analysis\":\(Self.analysis)}".utf8
        ))
    }
    /// The run's time in each heart-rate zone, as the server words them.
    private static let analysis = #"{"hr":{"zones":[{"id":"z1","label":"Récupération","shortLabel":"Z1","seconds":420,"percent":12},{"id":"z2","label":"Endurance","shortLabel":"Z2","seconds":1080,"percent":31},{"id":"z3","label":"Tempo","shortLabel":"Z3","seconds":1260,"percent":36},{"id":"z4","label":"Seuil","shortLabel":"Z4","seconds":600,"percent":17},{"id":"z5","label":"VO2max","shortLabel":"Z5","seconds":120,"percent":4}]}}"#
    func generateNarrative(id: String, token: String) async throws -> V1ActivityDetail { throw SharpitAPIError.server }
    func updateSubjective(id: String, rpe: Double?, feeling: String?, token: String) async throws {
        try await Task.sleep(for: .milliseconds(300))  // a network's pace, so the save is seen
    }
}

/// A day half noted — a mood, two coffees, some water, one signal still open — and a reading.
private actor DemoJournal: JournalServing, JournalAnalysesServing {
    private var entry = V1DayJournalEntry(
        trainingDayId: "", factors: ["alcohol": .no], moodLabel: String(localized: "Correct"), hydrationMl: 1_200, caffeineMg: 160
    )
    private let prefs = JournalPrefs(raw: [
        "version": .number(2),
        "enabled": .object([
            "metric_mood": .bool(true), "metric_caffeine": .bool(true), "metric_hydration": .bool(true),
            "metric_driving": .bool(true), "alcohol": .bool(true), "nap": .bool(true),
        ]),
    ])

    func dayJournal(trainingDayId: String, token: String) async throws -> V1DayJournalEntry {
        entry.trainingDayId = trainingDayId
        return entry
    }

    func saveDayJournal(_ entry: V1DayJournalEntry, token: String) async throws -> V1DayJournalEntry {
        self.entry = entry
        return entry
    }

    func journalDaySignals(trainingDayId: String, token: String) async throws -> V1JournalDaySignals {
        V1JournalDaySignals(trainingDayId: trainingDayId)
    }

    func journalPrefs(token: String) async throws -> (prefs: JournalPrefs, isPro: Bool) { (prefs, true) }

    func saveJournalPrefs(_ prefs: JournalPrefs, token: String) async throws -> (prefs: JournalPrefs, isPro: Bool) { (prefs, true) }

    func journalAnalyses(token: String) async throws -> V1JournalAnalyses {
        V1JournalAnalyses(
            minDays: 7, daysWithSignal: 11, daysInSpan: 30,
            reading: V1JournalAnalysesReading(
                headline: String(localized: "Caféine après 15 h"),
                verdict: String(localized: "Score de sommeil 9 points plus bas, sur 11 nuits comparées."),
                summary: "", actionHint: "", strengths: []
            )
        )
    }
}

/// The check-in asked after a session, on the demo's first open zone.
private struct CheckinDemo: View {
    @State private var zone: V1SensitiveZone?

    var body: some View {
        Color.clear
            .task {
                let data = try? await DemoZones().sensitiveZonesData(token: "demo")
                zone = data.flatMap { try? JSONDecoder().decode(V1SensitiveZones.self, from: $0) }?.zones.first
            }
            .sheet(item: $zone) { zone in
                ZoneCheckinSheet(zone: zone, prompt: PainReassessment(zone: zone).question) { _ in true }
            }
    }
}

/// Two open zones — one with readings going down and a question owed — and a resolved one.
/// A lifter two days after a push session and a long run (SHARPIT ADR-151's payload).
private struct DemoMuscleFreshness: MuscleFreshnessServing {
    func muscleFreshnessData(trainingDayId: String, token: String) async throws -> Data {
        let muscles: [(String, Int, String)] = [
            ("pectorals", 55, "fatigued"), ("lats", 55, "fatigued"), ("triceps", 55, "fatigued"),
            ("delts", 62, "fatigued"), ("quads", 89, "recovered"), ("glutes", 96, "recovered"),
            ("hamstrings", 95, "recovered"), ("calves", 90, "recovered"), ("abs", 35, "exhausted"),
            ("biceps", 100, "calibrating"), ("forearms", 100, "calibrating"), ("spine", 100, "calibrating"),
            ("traps", 100, "calibrating"), ("adductors", 100, "calibrating"), ("abductors", 100, "calibrating"),
            ("upper back", 72, "fatigued"),
        ]
        let rows = muscles.map { #"{"muscle":"\#($0.0)","freshnessPct":\#($0.1),"state":"\#($0.2)","lastLoadedAt":null}"# }
        return Data(#"{"apiVersion":1,"trainingDayId":"\#(trainingDayId)","asOf":"","muscles":[\#(rows.joined(separator: ","))]}"#.utf8)
    }
}

/// The report's body going from « where » to the zone and back every two seconds, to watch the move.
private struct DemoZoneStage: View {
    @State private var focused = false

    var body: some View {
        VStack(spacing: SharpitSpacing.lg) {
            ZoneBodyStage(
                face: .front,
                offered: DemoZoneReport.bodyParts,
                part: "Genou",
                side: "LEFT",
                isFocused: focused,
                onPick: { _ in },
                onReturn: {}
            )
            if focused {
                ZoneKindGrid(selection: .constant("PAIN"))
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 28)).animation(ZoneStageMotion.spring.delay(0.08)),
                        removal: .opacity.animation(.easeOut(duration: 0.15))
                    ))
            }
            Spacer()
        }
        .padding(.horizontal, SharpitSpacing.pageInset)
        .padding(.top, 60)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                withAnimation(ZoneStageMotion.spring) { focused.toggle() }
            }
        }
    }
}

/// A zone screen fed by the demo zones, once they are read.
private struct DemoZoneScreen<Content: View>: View {
    @State private var store = SensitiveZonesStore(client: DemoZones(), tokenProvider: { "demo" })
    @ViewBuilder let content: (SensitiveZonesStore) -> Content

    var body: some View {
        // A clear ground so the read starts even while the content is still empty.
        ZStack { Color.clear; content(store) }.task { await store.load() }
    }
}

/// The zone report on its own (ADR 0077): blank, and a pain on the left knee at 4/10.
private enum DemoZoneReport {
    static let bodyParts = [
        "Pied", "Cheville", "Tendon d'Achille", "Mollet", "Tibia", "Genou", "Quadriceps", "Ischio",
        "Adducteurs", "Hanche", "Fessier", "Psoas", "Bassin", "Lombaires", "Dos", "Abdominaux",
        "Pectoraux", "Trapèzes", "Épaule", "Bras", "Coude", "Poignet", "Cou",
    ]

    static var neck: SensitiveZoneDraft {
        var draft = SensitiveZoneDraft.newReport()
        draft.bodyPart = "Cou"
        draft.side = "NA"
        draft.severity = 3
        return draft
    }

    static var filled: SensitiveZoneDraft {
        var draft = SensitiveZoneDraft.newReport()
        draft.bodyPart = "Genou"
        draft.side = "LEFT"
        draft.severity = 4
        return draft
    }
}

private struct DemoZones: SensitiveZoneServing {
    func sensitiveZonesData(token: String) async throws -> Data {
        Data(#"""
        { "apiVersion": 1, "bodyParts": ["Tendon d'Achille", "Bas du dos", "Genou", "Mollet", "Lombaires"],
          "recentSessions": [
            { "id": "a1", "kind": "activity", "title": "Seuil 40 min", "type": "RUN", "date": "2026-12-18T17:30:00.000Z" },
            { "id": "a2", "kind": "activity", "title": "Renfo jambes", "type": "STRENGTH", "date": "2026-12-17T07:00:00.000Z" } ],
          "zones": [
          { "id": "z1", "title": "Tendon d'Achille gauche", "category": "INJURY", "categoryLabel": "Blessure",
            "bodyPart": "Tendon d'Achille", "side": "LEFT", "sideLabel": "Gauche", "status": "ACTIVE", "statusLabel": "Active",
            "severity": 2, "affectsTraining": true, "startDate": "2026-03-18T00:00:00.000Z",
            "strategy": "progressive", "strategyLabel": "En reprise",
            "strategyDetail": "Pas de côtes deux jours de suite, course plafonnée à 35 km par semaine.",
            "followUpQuestion": "Ton tendon d'Achille, ce matin ?",
            "timeline": [
              { "id": "r8", "date": "2026-12-19T06:40:00.000Z", "kind": "reading", "label": "2/10", "severity": 2, "moment": "WAKING" },
              { "id": "r7", "date": "2026-12-18T19:10:00.000Z", "kind": "reading", "label": "3/10", "severity": 3, "moment": "AFTER", "sessionTitle": "Seuil 40 min", "comment": "Senti sur la fin, rien en descente." },
              { "id": "r6", "date": "2026-12-16T07:00:00.000Z", "kind": "reading", "label": "3/10", "severity": 3, "moment": "WAKING" },
              { "id": "r5", "date": "2026-12-13T07:00:00.000Z", "kind": "reading", "label": "4/10", "severity": 4 },
              { "id": "r4", "date": "2026-12-09T07:00:00.000Z", "kind": "reading", "label": "5/10", "severity": 5 },
              { "id": "r3", "date": "2026-12-06T07:00:00.000Z", "kind": "reading", "label": "5/10", "severity": 5 },
              { "id": "r2", "date": "2026-11-29T00:00:00.000Z", "kind": "reading", "label": "6/10", "severity": 6 },
              { "id": "r1", "date": "2026-11-22T00:00:00.000Z", "kind": "reading", "label": "7/10", "severity": 7 } ] },
          { "id": "z2", "title": "Bas du dos", "category": "PAIN", "categoryLabel": "Raideur",
            "bodyPart": "Bas du dos", "side": "NA", "status": "ACTIVE", "statusLabel": "Active", "affectsTraining": true,
            "startDate": "2026-10-06T00:00:00.000Z", "strategy": "protect", "strategyLabel": "À protéger",
            "strategyDetail": "10 min de mobilité du dos après chaque sortie vélo de plus de 2 h.", "severity": 4, "alarm": "at-rest",
            "timeline": [ { "id": "b1", "date": "2026-12-18T21:00:00.000Z", "kind": "reading", "label": "4/10", "severity": 4, "moment": "REST" },
                          { "id": "b0", "date": "2026-12-15T21:00:00.000Z", "kind": "reading", "label": "2/10", "severity": 2 } ] },
          { "id": "z3", "title": "Genou droit", "category": "INJURY", "categoryLabel": "Blessure", "bodyPart": "Genou",
            "side": "RIGHT", "sideLabel": "Droit", "status": "RESOLVED", "statusLabel": "Résolue", "affectsTraining": true,
            "startDate": "2026-04-01T00:00:00.000Z", "resolvedAt": "2026-06-12T00:00:00.000Z",
            "strategy": "none", "strategyLabel": "", "strategyDetail": "", "timeline": [] } ] }
        """#.utf8)
    }

    func updateNote(id: String, patch: PhysicalNotePatch, token: String) async throws {}
    func addCheckin(noteId: String, input: PhysicalCheckinInput, token: String) async throws {}
    func createNote(_ input: CreatePhysicalNoteInput, token: String) async throws {}
    func deleteNote(id: String, token: String) async throws {}
}

/// A race five weeks out with its projection, two figures in progress, one goal reached.
private struct DemoGoals: GoalServing {
    func goals(token: String) async throws -> [V1Goal] {
        let day = Calendar.current.date(byAdding: .day, value: 37, to: .now) ?? .now
        var race = V1Goal(title: "Triathlon M", kind: .race, targetDate: day)
        race.targetPerformance = "2 h 30"
        race.projection = V1RaceProjection(
            finishSec: 8_880, lowSec: 8_700, highSec: 9_100, targetSec: 9_000, deltaSec: -120,
            legs: [.init(kind: .swim, sec: 1_620), .init(kind: .t1, sec: 180), .init(kind: .bike, sec: 4_320), .init(kind: .t2, sec: 120), .init(kind: .run, sec: 2_640)],
            confidence: .high
        )
        var ftp = V1Goal(title: String(localized: "Seuil vélo à 280 W"), kind: .metric, targetDate: Calendar.current.date(byAdding: .month, value: 3, to: .now))
        ftp.startValue = 250; ftp.currentValue = 268; ftp.targetValue = 280; ftp.unit = "W"
        var done = V1Goal(title: String(localized: "Semi-marathon sous 1 h 32"), kind: .metric)
        done.achieved = true
        return [race, ftp, done]
    }

    func createGoal(_ input: CreateGoalInput, token: String) async throws -> V1Goal { V1Goal(title: "", kind: .metric) }
    func toggleAchieved(id: String, achieved: Bool, token: String) async throws -> V1Goal { V1Goal(title: "", kind: .metric) }
    func deleteGoal(id: String, token: String) async throws {}
    func updateGoal(id: String, fields: [String: JSONValue], token: String) async throws -> V1Goal { V1Goal(title: "", kind: .metric) }
    func achievements(limit: Int, token: String) async throws -> [V1GoalAchievement] { [] }
    func linkedActivities(goalId: String, token: String) async throws -> [V1GoalLinkedActivity] { [] }
}

/// Records as the server would send them, dated around now so « Nouveau record » shows.
private struct DemoRecords: RecordsServing {
    func records(token: String) async throws -> V1Records {
        let recent = ISO8601DateFormatter().string(from: .now.addingTimeInterval(-3 * 86_400))
        let json = #"""
        {
          "prs": {
            "run": [
              { "key": "run-distance", "label": "Plus longue sortie", "entries": [
                { "rank": 1, "value": 21400, "displayValue": "21,4 km", "sublabel": "5:02/km",
                  "activityId": "a1", "date": "\#(recent)", "title": "Semi" },
                { "rank": 2, "value": 18000, "displayValue": "18,0 km", "sublabel": "5:20/km",
                  "activityId": "a2", "date": "2026-08-01T07:00:00.000Z", "title": "Sortie longue" },
                { "rank": 3, "value": 16000, "displayValue": "16,0 km", "sublabel": "5:31/km",
                  "activityId": "a4", "date": "2026-06-11T07:00:00.000Z", "title": "Sortie" }
              ] }
            ],
            "bike": [], "swim": []
          },
          "powerCurve": [],
          "runBests": [
            { "meters": 5000, "label": "5 km", "entries": [
              { "rank": 1, "value": 1334, "displayValue": "22:14", "sublabel": "4:27/km",
                "activityId": "a3", "date": "\#(recent)", "title": "Parkrun" } ] },
            { "meters": 10000, "label": "10 km", "entries": [
              { "rank": 1, "value": 2860, "displayValue": "47:40", "sublabel": "4:46/km",
                "activityId": "a5", "date": "2026-05-01T07:00:00.000Z", "title": "10 km" } ] }
          ],
          "runEfforts": [], "bikeEfforts": [],
          "streamsAnalyzed": 180, "totalActivities": 214
        }
        """#
        return try JSONDecoder().decode(V1Records.self, from: Data(json.utf8))
    }
}
private struct DemoActivityMutator: ActivityMutating {
    func createActivity(_ fields: [String: JSONValue], token: String) async throws -> String { "demo" }
    func updateActivity(id: String, fields: [String: JSONValue], token: String) async throws {}
    func deleteActivity(id: String, token: String) async throws {}
}

private struct DemoActivityStatus: ActivityStatusServing {
    /// Injured with an end date for the status drawer's demo; active on Résumé.
    var status: ActivityStatusId = .injured

    func activityStatus(token: String) async throws -> V1ActivityStatusStore {
        status == .active
            ? V1ActivityStatusStore(status: .active, retention: .untilModified)
            : V1ActivityStatusStore(status: status, retention: .untilDate("2026-12-31"))
    }
    func setActivityStatus(_ write: V1ActivityStatusWrite, token: String) async throws -> V1ActivityStatusStore {
        V1ActivityStatusStore(status: write.status, retention: write.retention ?? .untilModified)
    }
    func activityStatusDays(from: String, to: String, token: String) async throws -> [V1ActivityStatusDay] {
        [V1ActivityStatusDay(day: from, status: .active)]
    }
    func setActivityStatus(_ status: ActivityStatusId, on day: String, token: String) async throws -> V1ActivityStatusDay {
        V1ActivityStatusDay(day: day, status: status)
    }
}

/// The status drawer opened at once on a mode with an end date.
private struct ActivityStatusButtonDemo: View {
    @State private var store = ActivityStatusStore(client: DemoActivityStatus(), tokenProvider: { "demo" })

    var body: some View {
        ActivityStatusDrawer(store: store)
            .task { await store.load() }
    }
}

/// A threshold run with its routines, one of them the coach's: the drawer's demo
/// (`SharpitScreenDemo session`) and its snapshot.
extension PlannedSessionPreview {
    /// Monday 26 October 2026, noon: a fixed day so the snapshot does not move with the clock.
    static let demoDate = Date(timeIntervalSince1970: 1_793_008_800)

    static var demo: PlannedSessionPreview { demo(conditions: []) }

    /// The same run on a hot, wet day (`SharpitScreenDemo session-weather`).
    static func demo(
        conditions: [V1SessionAdvisory],
        weather: V1SessionWeather? = nil,
        change: V1PlannedSessionChange? = nil
    ) -> PlannedSessionPreview {
        func move(_ name: String, _ dose: String, _ cue: String? = nil) -> V1RoutineMove {
            V1RoutineMove(name: name, dose: dose, cue: cue)
        }
        return PlannedSessionPreview(
            sessionId: "demo",
            title: String(localized: "Seuil 5 × 3 min"),
            sport: String(localized: "Course"),
            symbolName: "figure.run",
            date: demoDate,
            metrics: [
                PlannedSessionMetric(label: String(localized: "Durée"), value: "50 min", symbol: "clock"),
                PlannedSessionMetric(label: String(localized: "Intensité"), value: String(localized: "Seuil"), symbol: "flame"),
                PlannedSessionMetric(label: String(localized: "Charge"), value: "62", symbol: "bolt"),
            ],
            durationMin: 50,
            notes: nil,
            rationale: String(localized: "Ta VFC est revenue dans ta moyenne : on remet un peu d'intensité avant le week-end long."),
            steps: [
                V1PlannedSessionStep(key: "0-0", label: String(localized: "Échauffement"), detail: String(localized: "15 min"), group: "0", kind: "warmup", seconds: 900),
                V1PlannedSessionStep(key: "1-0", label: String(localized: "Bloc"), detail: String(localized: "3 min"), target: "4:05 – 4:20 /km", group: "1", repeatCount: 5, kind: "interval", seconds: 180),
                V1PlannedSessionStep(key: "1-1", label: String(localized: "Récup"), detail: "90 s", group: "1", repeatCount: 5, kind: "recovery", seconds: 90),
                V1PlannedSessionStep(key: "2-0", label: String(localized: "Retour au calme"), detail: String(localized: "10 min"), group: "2", kind: "cooldown", seconds: 600),
            ],
            stepsAreDerived: false,
            routines: V1SessionRoutines(
                warmup: V1SessionRoutine(moves: [
                    move("Rotations de chevilles", "10 par côté"),
                    move("Balancés de jambe avant-arrière", "10 par côté"),
                    move("Fentes marchées avec rotation du buste", "6 par côté"),
                    move("Montées de genoux", "2 × 20 m"),
                ], minutes: 4, source: "library"),
                cooldown: V1SessionRoutine(moves: [
                    move("Étirement du mollet contre un mur", "30 s par côté"),
                    move("Étirement des ischios, talon sur un support bas", "30 s par côté", "Dos droit, bascule du bassin"),
                    move("Fente basse, étirement du psoas", "30 s par côté", "Bassin rétroversé, sans cambrer"),
                ], minutes: 3, source: "coach", optional: true)
            ),
            isKey: true,
            conditions: conditions,
            weather: weather,
            change: change
        )
    }

    /// A cold, wet morning and the recalibration accepted at breakfast (`session-weather`).
    static var demoRainyRecalibrated: PlannedSessionPreview {
        demo(
            conditions: [.rainRisk, .coldRisk],
            weather: V1SessionWeather(minTemperatureC: 3.6, maxTemperatureC: 5.2, totalPrecipitationMm: 1.4, maxPrecipitationProbabilityPct: 70, maxWindMps: 4.2),
            change: V1PlannedSessionChange(at: Calendar.current.date(bySettingHour: 7, minute: 40, second: 0, of: .now) ?? .now)
        )
    }
}
#endif

#if DEBUG
private struct GalleryWorkoutDockDemo: View {
    let session: GuidedStrengthSession?
    @State private var dock = GuidedWorkoutDock()

    var body: some View {
        TabView {
            Tab("Résumé", systemImage: "house") {
                NavigationStack { Text("Résumé").navigationTitle("Résumé") }
            }
            Tab("Plan", systemImage: "calendar") {
                NavigationStack { Text("Plan").navigationTitle("Plan") }
            }
        }
        .modifier(GuidedWorkoutDockHost(dock: dock))
        .task {
            guard let session else { return }
            dock.start(session, finish: GuidedStrengthFinishContext(
                client: ActivityClient(), linker: PlannedSessionClient(), tokenProvider: { "demo" }
            ))
        }
    }
}
#endif

#if DEBUG
import SwiftUI

/// A triathlete who also lifts at home, for Matériel.
private struct DemoEquipment: AthleteProfileServing {
    private static let profile = Data("""
    {"practicedSports":{"version":1,"sports":["triathlon","strength"]},
     "equipment":{"version":1,"strengthVenue":"home","owned":["bike_home_trainer","bike_power_meter","swim_pool","run_track"]}}
    """.utf8)

    func athleteProfile(token: String) async throws -> V1AthleteProfile {
        try JSONDecoder().decode(V1AthleteProfile.self, from: Self.profile)
    }

    func patchAthleteProfile(_ patch: AthleteProfilePatch, token: String) async throws -> V1AthleteProfile {
        try await athleteProfile(token: token)
    }

    func thresholdHistory(token: String) async throws -> [V1ThresholdSnapshot] { [] }
}

/// A lunch of four foods, read from an in-memory log.
private struct DemoMealPage: View {
    @State private var store = FoodLogStore(client: DemoFoodLog(), tokenProvider: { "demo" })

    var body: some View {
        FoodLogMealPage(store: store, meal: .lunch, flags: [])
            .task { await store.load(trainingDayId: TrainingDayId.today(now: .now)) }
    }
}

/// The Nutrition column with its day's log, so the meals show as they do once read.
private struct DemoNutritionSections: View {
    let nutrition: V1NutritionResponse
    @State private var store = FoodLogStore(client: DemoFoodLog(), tokenProvider: { "demo" })

    var body: some View {
        NutritionSections(nutrition: nutrition, foodLog: store)
            .task { await store.load(trainingDayId: TrainingDayId.today(now: .now)) }
    }
}

private struct DemoMealsSection: View {
    @State private var store = FoodLogStore(client: DemoFoodLog(), tokenProvider: { "demo" })
    @State private var addRequest: FoodAddRequest?

    var body: some View {
        ScrollView {
            FoodLogMealsSection(store: store, flags: []) { addRequest = FoodAddRequest(meal: $0) }
                .padding(24)
        }
        .task { await store.load(trainingDayId: TrainingDayId.today(now: .now)) }
        .sheet(item: $addRequest) { FoodAddSheet(store: store, request: $0) }
    }
}

/// One day's log and nothing else: every write is refused, the demo is for reading the pages.
private struct DemoFoodLog: FoodLogServing {
    /// A photo is refused as the server refuses one with no meal on it.
    var refusesPhoto = false
    /// Below Pro a photo answers its sources and the week's count, nothing else.
    var isPro = true

    /// A drawn plate, made small as a real photo is.
    static var mealPhoto: Data? {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 1_600, height: 1_200)).image { context in
            UIColor(red: 0.36, green: 0.25, blue: 0.18, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1_600, height: 1_200))
            UIColor(white: 0.96, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 300, y: 100, width: 1_000, height: 1_000))
            UIColor.systemOrange.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 420, y: 300, width: 420, height: 380))
            UIColor.systemGreen.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 760, y: 520, width: 380, height: 340))
            UIColor.systemYellow.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 800, y: 240, width: 260, height: 240))
        }
        return CoachPhoto.prepared(picture, longEdge: CoachPhoto.mealLongEdge)
    }
    static let pasta = V1FoodProduct(
        id: "demo-pasta", source: "CIQUAL", name: String(localized: "Pâtes complètes, cuites"),
        kcalPer100g: 124, proteinPer100g: 4.8, carbsPer100g: 25, fatPer100g: 0.9, fiberPer100g: 3.6
    )

    /// A whole day, a food or more in each meal, adding up to the 1 850 kcal the demo day reads.
    func day(trainingDayId: String, token: String) async throws -> V1FoodLogDay {
        func entry(_ id: String, _ meal: String, _ name: String, _ grams: Int, _ kcal: Int, _ protein: Int, _ carbs: Int, _ fat: Int, group: String? = nil) -> String {
            let grouped = group.map { #","groupId":"g1","groupLabel":"\#($0)""# } ?? ""
            return #"{"id":"\#(id)","meal":"\#(meal)","name":"\#(name)","grams":\#(grams),"kcal":\#(kcal),"protein":\#(protein),"carbs":\#(carbs),"fat":\#(fat)\#(grouped)}"#
        }
        let dish = String(localized: "Poulet, riz et courgettes")
        let entries = [
            entry("b1", "BREAKFAST", String(localized: "Flocons d'avoine"), 60, 230, 8, 40, 4),
            entry("b2", "BREAKFAST", String(localized: "Banane"), 120, 107, 1, 27, 0),
            entry("b3", "BREAKFAST", String(localized: "Yaourt grec"), 150, 183, 9, 6, 13),
            entry("1", "LUNCH", String(localized: "Riz basmati, cuit"), 220, 286, 6, 62, 1, group: dish),
            entry("2", "LUNCH", String(localized: "Blanc de poulet grillé"), 150, 248, 46, 0, 5, group: dish),
            entry("3", "LUNCH", String(localized: "Courgettes sautées"), 180, 61, 3, 6, 3, group: dish),
            entry("4", "LUNCH", String(localized: "Huile d'olive"), 14, 126, 0, 0, 14),
            entry("d1", "DINNER", String(localized: "Pavé de saumon"), 120, 250, 25, 0, 16),
            entry("d2", "DINNER", String(localized: "Pâtes complètes, cuites"), 170, 209, 8, 43, 2),
            entry("s1", "SNACKS", String(localized: "Amandes"), 25, 150, 5, 2, 13),
        ].joined(separator: ",")
        return try JSONDecoder().decode(V1FoodLogDay.self, from: Data("""
        {"trainingDayId":"\(trainingDayId)","recent":[],"targets":{"mode":"GRAMS","kcal":2850,"proteinG":150,"carbsG":380,"fatG":90},
         "entries":[\(entries)]}
        """.utf8))
    }

    func add(_ draft: FoodLogDraft, token: String) async throws -> V1FoodLogEntry { throw SharpitAPIError.server }
    func add(_ drafts: [FoodLogDraft], groupLabel: String?, token: String) async throws -> [V1FoodLogEntry] { throw SharpitAPIError.server }
    func deleteGroup(id: String, token: String) async throws { throw SharpitAPIError.server }
    func update(entryId: String, _ change: FoodLogEntryChange, token: String) async throws -> V1FoodLogEntry { throw SharpitAPIError.server }
    func delete(entryId: String, token: String) async throws { throw SharpitAPIError.server }
    func search(_ query: String, token: String) async throws -> V1FoodSearchResults { throw SharpitAPIError.server }
    func product(barcode: String, token: String) async throws -> V1FoodProduct? { nil }
    func createCustomFood(_ draft: FoodCustomDraft, token: String) async throws -> V1FoodProduct { throw SharpitAPIError.server }
    func ownFoods(token: String) async throws -> [V1FoodProduct] { [Self.pasta] }
    func updateCustomFood(id: String, _ draft: FoodCustomDraft, token: String) async throws -> V1FoodProduct { throw SharpitAPIError.server }
    func deleteCustomFood(id: String, token: String) async throws { throw SharpitAPIError.server }
    func setTargets(_ targets: V1NutritionTargets, trainingDayId: String, token: String) async throws -> V1NutritionTargets { targets }
    func setSkipped(_ meal: FoodLogMeal, skipped: Bool, trainingDayId: String, token: String) async throws -> [FoodLogMeal] { [] }
    func copy(from fromDayId: String, meal: FoodLogMeal?, to toDayId: String, token: String) async throws -> [V1FoodLogEntry] { [] }
    func savedMeals(token: String) async throws -> [V1SavedMeal] { DemoDataset.decode([V1SavedMeal].self, DemoDataset.savedMeals) ?? [] }
    func saveMeal(name: String, trainingDayId: String, meal: FoodLogMeal, groupId: String?, token: String) async throws -> V1SavedMeal { throw SharpitAPIError.server }
    func deleteSavedMeal(id: String, token: String) async throws { throw SharpitAPIError.server }
    func logSavedMeal(id: String, trainingDayId: String, meal: FoodLogMeal, token: String) async throws -> [V1FoodLogEntry] { [] }
    func saveRecipe(id: String?, _ draft: FoodRecipeDraft, token: String) async throws -> V1FoodProduct { throw SharpitAPIError.server }
    func photoQuota(token: String) async throws -> V1MealPhotoQuota {
        isPro
            ? V1MealPhotoQuota(tier: "pro", limit: 20, remaining: 20, window: "day")
            : V1MealPhotoQuota(tier: "free", limit: 3, remaining: 3, window: "week")
    }

    func describeMeal(_ description: String, photo: Data?, token: String) async throws -> V1DescribedFoodList {
        if photo != nil {
            // Long enough to outlast the launch splash, so the wait can be looked at.
            try? await Task.sleep(for: .seconds(8))
            if refusesPhoto {
                throw FoodDescribeRefusal(message: "Je ne vois pas de repas sur cette photo. Reprends-la de plus près, ou décris ton repas.")
            }
        }
        // Confidence and alternatives are Pro's, on a photo; the source is everyone's.
        let reads = isPro && photo != nil
        let dishes = [
            V1DescribedDish(name: "Œuf mayonnaise", items: [
                V1DescribedFood(name: "Œuf dur", grams: 55, kcal: 74, protein: 7, carbs: 0, fat: 5, per100g: .init(kcal: 134, protein: 13.5, carbs: 0.5, fat: 8.6), source: "ciqual", confidence: reads ? "high" : nil),
                V1DescribedFood(name: "Mayonnaise", grams: 30, kcal: 207, protein: 0, carbs: 0, fat: 23, per100g: .init(kcal: 690, protein: 1.3, carbs: 1.5, fat: 76), source: "ciqual", confidence: reads ? "high" : nil),
            ]),
            V1DescribedDish(name: "Kebab frites", items: [
                V1DescribedFood(name: "Pain pita", grams: 90, kcal: 248, protein: 8, carbs: 50, fat: 1, per100g: .init(kcal: 275, protein: 9, carbs: 55, fat: 1.2), source: "ciqual", confidence: reads ? "high" : nil),
                V1DescribedFood(
                    name: "Viande de kebab", grams: 150, kcal: 375, protein: 27, carbs: 3, fat: 28, per100g: .init(kcal: 250, protein: 18, carbs: 2, fat: 19),
                    source: "estimate", confidence: reads ? "low" : nil,
                    alternatives: reads ? [
                        V1DescribedFoodAlternative(name: "Émincé de poulet rôti", per100g: .init(kcal: 165, protein: 28, carbs: 0, fat: 6), source: "ciqual"),
                        V1DescribedFoodAlternative(name: "Agneau, épaule rôtie", per100g: .init(kcal: 280, protein: 22, carbs: 0, fat: 21), source: "ciqual"),
                    ] : nil
                ),
                V1DescribedFood(name: "Sauce algérienne", grams: 40, kcal: 144, protein: 0, carbs: 4, fat: 14, per100g: .init(kcal: 360, protein: 1, carbs: 10, fat: 35), source: "product", confidence: reads ? "medium" : nil),
                V1DescribedFood(name: "Frites", grams: 200, kcal: 620, protein: 7, carbs: 76, fat: 30, per100g: .init(kcal: 310, protein: 3.4, carbs: 38, fat: 15), source: "eaten", confidence: reads ? "high" : nil),
            ]),
            V1DescribedDish(name: "Mousse au chocolat", items: [
                V1DescribedFood(name: "Mousse au chocolat", grams: 100, kcal: 303, protein: 6, carbs: 26, fat: 19, per100g: .init(kcal: 303, protein: 6, carbs: 26, fat: 19), source: "ciqual", confidence: reads ? "high" : nil),
            ]),
        ]
        guard photo != nil else { return V1DescribedFoodList(dishes: dishes) }
        // Sample sentences on the demo day (2 850 kcal, 150 g of protein); the server computes the real ones.
        return V1DescribedFoodList(
            dishes: dishes,
            photoQuota: isPro
                ? V1MealPhotoQuota(tier: "pro", limit: 20, remaining: 19, window: "day")
                : V1MealPhotoQuota(tier: "free", limit: 3, remaining: 2, window: "week"),
            reading: isPro ? V1MealReading(sentences: [
                "Ce repas couvre 69 % de ton énergie du jour et 55 g de protéines sur 150.",
                "Il te reste 880 kcal pour ce soir.",
                "Ta sortie vélo est dans 3 h : les glucides sont là.",
            ]) : nil
        )
    }
}

private struct DemoTargetsSheet: View {
    @State private var store = FoodLogStore(client: DemoFoodLog(), tokenProvider: { "demo" })
    @State private var isLoaded = false

    var body: some View {
        // The sheet reads the targets once, at its creation: shown only when the day is read.
        Color.clear
            .sheet(isPresented: $isLoaded) { NutritionTargetsSheet(store: store, profileClient: DemoEquipment(), tokenProvider: { "demo" }) }
            .task {
                await store.load(trainingDayId: TrainingDayId.today(now: .now))
                isLoaded = true
            }
    }
}

private struct DemoAnalysesPage: View {
    @State private var store = JournalAnalysesStore(client: DemoJournalAnalyses(), tokenProvider: { "demo" })

    var body: some View {
        JournalAnalysesView(store: store).task { await store.load() }
    }
}

private struct DemoSavedMealsPage: View {
    @State private var store = SavedMealsStore(client: DemoFoodLog(), tokenProvider: { "demo" })

    var body: some View {
        SavedMealsPage(store: store, meal: .lunch) { _ in }.task { await store.load() }
    }
}

private struct DemoGoalPage: View {
    @State private var store = GoalStore(client: DemoGoals(), plannedSessionClient: nil, profileClient: nil, activityClient: nil, tokenProvider: { "demo" })

    var body: some View {
        Group {
            if let race = store.goals.first {
                GoalDetailView(goalId: race.id, fallback: race, store: store)
            } else {
                ProgressView()
            }
        }
        .task { await store.load() }
    }
}
#endif

#if DEBUG
/// Feeds « Dernière activité » a session and its maps, so the widget can be placed and read on
/// the simulator's Home Screen without an account (`SharpitScreenDemo widgets`).
private struct DemoWidgetSeed: View {
    @State private var outcome = "…"

    /// A run through Annecy: out along the canal, back by the avenues.
    private static let route: [V1ActivityCoordinate] = [
        (45.8992, 6.1262), (45.9003, 6.1238), (45.9018, 6.1215), (45.9036, 6.1196), (45.9057, 6.1183),
        (45.9079, 6.1176), (45.9098, 6.1158), (45.9112, 6.1131), (45.9108, 6.1098), (45.9089, 6.1079),
        (45.9066, 6.1072), (45.9044, 6.1081), (45.9027, 6.1102), (45.9016, 6.1131), (45.9012, 6.1163),
        (45.9004, 6.1193), (45.8989, 6.1214),
    ].map { V1ActivityCoordinate(latitude: $0.0, longitude: $0.1) }

    var body: some View {
        Text(outcome)
            .font(SharpitTypography.body)
            .task {
                let drawn = await LatestActivityMapImage.write(route: Self.route)
                let activity = WidgetSnapshot.LatestActivity(
                    activity: V1ActivityListItem(
                        id: "preview", type: .run, date: Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now,
                        title: "Sortie au bord du lac", duration: 1_694, distanceM: 5_200
                    ),
                    route: WidgetRoute.fit(Self.route.map { [$0.latitude, $0.longitude] }),
                    mapActivityId: drawn ? "preview" : nil
                )
                _ = WidgetSnapshotStore.update { $0.latestActivity = activity }
                WidgetCenter.shared.reloadAllTimelines()
                outcome = drawn ? "Widget alimenté, cartes dessinées." : "Widget alimenté, sans carte."
            }
    }
}
#endif

#if DEBUG
/// A planned session's edit page on a coach's run, or on the worst a generated week writes
/// (`SharpitScreenDemo session-edit`, `session-edit-stress`).
private struct DemoSessionEdit: View {
    let isStress: Bool
    @State private var draft: PlannedSessionDraft
    private let original: PlannedSessionDraft

    init(isStress: Bool) {
        self.isStress = isStress
        let session = isStress ? Self.stressSession : Self.coachSession
        let draft = PlannedSessionDraft(session: session)
        original = draft
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            PlannedSessionFormContent(draft: $draft, original: original, requirement: nil, failure: nil, load: isStress ? nil : 62)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") {} }
                    ToolbarItem(placement: .confirmationAction) { Button("Enregistrer") {}.disabled(draft == original) }
                }
        }
    }

    static var doneRun: ActivityDraft {
        var draft = ActivityDraft(date: .now.addingTimeInterval(-3 * 3600))
        draft.title = "Sortie du matin"
        draft.durationMin = 52
        draft.distanceText = "10,1"
        draft.elevationText = "120"
        draft.avgHrText = "146"
        draft.rpe = 6
        draft.feeling = .good
        draft.notes = "Jambes lourdes au début, bien ensuite"
        return draft
    }

    private static func step(_ kind: String, seconds: Double? = nil, meters: Double? = nil) -> JSONValue {
        let duration: JSONValue = seconds.map { .object(["type": .string("time"), "seconds": .number($0)]) }
            ?? .object(["type": .string("distance"), "meters": .number(meters ?? 400)])
        return .object(["kind": .string(kind), "duration": duration, "target": .object(["metric": .string("none")])])
    }

    private static func prescription(_ blocks: [JSONValue]) -> JSONValue {
        .object(["version": .number(1), "sport": .string("RUN"), "blocks": .array(blocks)])
    }

    private static func repeated(_ times: Double, _ steps: [JSONValue]) -> JSONValue {
        .object(["kind": .string("repeat"), "iterations": .number(times), "steps": .array(steps)])
    }

    private static func single(_ step: JSONValue) -> JSONValue {
        .object(["kind": .string("step"), "step": step])
    }

    private static var coachSession: V1PlannedSessionItem {
        V1PlannedSessionItem(
            id: "demo-edit", date: PlannedSessionPreview.demoDate, startTime: "18:00", title: "Seuil 5 × 3 min",
            type: "RUN", durationMin: 50, intensity: "THRESHOLD", load: 62,
            endurancePrescription: prescription([
                single(step("warmup", seconds: 900)),
                repeated(5, [step("interval", seconds: 180), step("recovery", seconds: 90)]),
                single(step("cooldown", seconds: 600)),
            ]),
            breakdown: V1PlannedSessionBreakdown(steps: [
                V1PlannedSessionStep(key: "0", label: "Échauffement", detail: "15 min"),
                V1PlannedSessionStep(key: "1-0", label: "Bloc", detail: "3 min", target: "4:05 – 4:20 /km", group: "1", repeatCount: 5),
                V1PlannedSessionStep(key: "1-1", label: "Récup", detail: "90 s", group: "1", repeatCount: 5),
                V1PlannedSessionStep(key: "2", label: "Retour au calme", detail: "10 min"),
            ]),
            isKey: true
        )
    }

    private static var stressSession: V1PlannedSessionItem {
        V1PlannedSessionItem(
            id: "demo-edit-stress", date: PlannedSessionPreview.demoDate.addingTimeInterval(5 * 86_400),
            title: "Endurance fondamentale avec 12 × 400 m et 3 × 2 km allure semi",
            type: "RUN", durationMin: 185,
            endurancePrescription: prescription([
                single(step("warmup", seconds: 1500)),
                repeated(12, [step("interval", meters: 400), step("recovery", seconds: 75)]),
                repeated(3, [step("interval", meters: 2000), step("recovery", meters: 500)]),
                single(step("cooldown", seconds: 1200)),
            ]),
            breakdown: V1PlannedSessionBreakdown(steps: [
                V1PlannedSessionStep(key: "0", label: "Échauffement progressif jusqu’en zone 2, avec 4 éducatifs", target: "Z1 → Z2 · 130–145 bpm"),
                V1PlannedSessionStep(key: "1-0", label: "Bloc au seuil anaérobie, relâché", target: "3:35 – 3:45 /km · 172–178 bpm", group: "1", repeatCount: 12),
                V1PlannedSessionStep(key: "1-1", label: "Récupération en trot très lent", group: "1", repeatCount: 12),
                V1PlannedSessionStep(key: "2-0", label: "Allure semi-marathon", target: "4:12 – 4:18 /km", group: "2", repeatCount: 3),
                V1PlannedSessionStep(key: "2-1", label: "Footing", group: "2", repeatCount: 3),
                V1PlannedSessionStep(key: "3", label: "Retour au calme en footing très lent puis étirements"),
            ]),
            isKey: false
        )
    }
}
#endif

#if DEBUG
/// Starts « Séance du jour » for a run an hour ahead, as push-to-start would (SHARPIT-WEBAPP ADR-182).
private struct LiveSessionDayDemo: View {
    @State private var started = false
    /// Seconds to the start: an hour by default, `-SharpitLiveStartsIn 60` to watch it end.
    private static var lead: TimeInterval {
        let value = UserDefaults.standard.double(forKey: "SharpitLiveStartsIn")
        return value > 0 ? value : 3_540
    }

    var body: some View {
        Text(started ? "Séance du jour lancée : verrouille l'écran." : "Lancement…")
            .task {
                for activity in Activity<SessionDayAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
                let attributes = SessionDayAttributes(
                    sessionId: "demo", sport: "RUN", title: "Sortie longue · Course", detail: "70 min",
                    startsAt: Date.now.addingTimeInterval(Self.lead).timeIntervalSince1970, isKey: false,
                    blocks: [.init(work: false, seconds: 600), .init(work: true, seconds: 3_000), .init(work: false, seconds: 600)]
                )
                started = (try? Activity.request(attributes: attributes, content: .init(state: .init(), staleDate: nil))) != nil
            }
    }
}
/// The session's drawer on a store the demo keeps, so a tap is seen to stick.
private struct DemoSubjectiveSheet: View {
    @State private var store = ActivitySubjectiveStore(
        activityId: "demo", rpe: 7, feeling: nil, client: DemoActivities(), tokenProvider: { "demo" }
    )

    var body: some View {
        SubjectiveEditorSheet(store: store).sharpitSheet()
    }
}

/// The brick's evaluation on a store the demo keeps, read from an answer the web left half done.
private struct DemoBrickEvaluationSheet: View {
    @State private var store = BrickEvaluationStore(
        brickGroupId: "demo-brick", client: DemoBrickEvaluation(), tokenProvider: { "demo" }
    )

    var body: some View {
        BrickEvaluationSheet(store: store).task { await store.load() }
    }
}

private struct DemoBrickEvaluation: BrickEvaluationServing {
    func evaluation(brickGroupId: String, token: String) async throws -> V1BrickEvaluation? {
        V1BrickEvaluation(brickGroupId: brickGroupId, rpe: 7, transitionRating: 3, feeling: nil, notes: nil)
    }

    func save(_ evaluation: V1BrickEvaluation, token: String) async throws {
        try await Task.sleep(for: .milliseconds(300))  // a network's pace, so the save is seen
    }
}

#endif

#if DEBUG
/// The demo's stand-in for Apple's model: reads every note as an injury.
struct DemoNoteKindSuggester: NoteKindSuggesting {
    var modelState: OnDeviceModelState = .ready
    func prewarm() {}
    func suggestKind(for text: String) async -> CoachMemoryType? {
        // Long enough to see the reading's edge on a screenshot.
        try? await Task.sleep(for: .seconds(4))
        return .injury
    }
}

/// « Remplir ma semaine » on a fixed week, the wait then the proposal, paced as the server paces it.
private struct GeneratorDemo: View {
    let week: [V1GeneratedSession]
    @State private var written = 0
    @State private var stage: V1PlanStage = .reading
    @State private var isDone = ProcessInfo.processInfo.arguments.contains("-SharpitGeneratorReady")
    @State private var selected: Set<Int> = [0, 1, 2, 3, 4]
    private static let days = (16...22).map { "2026-11-\($0)" }
    private static let facts: [V1PlanFact] = [
        V1PlanFact(kind: .load, value: 412), V1PlanFact(kind: .recovery, value: 71),
        V1PlanFact(kind: .busyDays, value: 2), V1PlanFact(kind: .zone, label: "Genou gauche"),
        V1PlanFact(kind: .goal, value: 76, label: "Semi de Paris"),
    ]

    var body: some View {
        ScrollView {
            Group {
                if isDone {
                    ProposedWeekView(
                        days: Self.days,
                        plan: V1GeneratedPlan(summary: "Une semaine de base : deux séances dures, le reste en endurance.", sessions: week),
                        selected: selected, targetLoad: 310,
                        onToggle: { selected.formSymmetricDifference([$0]) }
                    )
                } else {
                    GeneratingWeekView(days: Self.days, drafts: Array(week.prefix(written)), stage: stage, facts: stage == .reading ? [] : Self.facts)
                }
            }
            .padding(24)
        }
        .cliniqueSheet(wash: isDone ? .good : .neutral, height: 200)
        .task {
            guard !isDone, !ProcessInfo.processInfo.arguments.contains("-SharpitGeneratorHold") else { written = 2; stage = .writing; return }
            try? await Task.sleep(for: .seconds(2))
            stage = .thinking
            // Long enough to outlast the launch splash, so the wait can be looked at.
            try? await Task.sleep(for: .seconds(8))
            stage = .writing
            for count in 1...week.count {
                written = count
                try? await Task.sleep(for: .seconds(1.2))
            }
            stage = .checking
            try? await Task.sleep(for: .seconds(1.5))
            isDone = true
        }
    }
}
#endif

#if DEBUG
/// A morning change as the server words it, for the proposal card and « Ce qui a changé ».
enum DemoBody {
    static let changes: [V1SessionChangeRow] = [
        .init(label: "Blocs", from: "Aucun", to: "3 × 8 min tempo"),
        .init(label: "Cible", from: "98–123 W", to: "137–145 W"),
        .init(label: "Charge", from: "45", to: "53", delta: "+18 %"),
    ]
    static let evidence: [V1BodySignal] = [
        .init(label: "VFC sur 7 jours", value: "70 ms", reference: "67 à 73 ms", status: .good, key: "HRV_TREND", days: nights(around: 69, by: 3, last: 70), low: 67, high: 73),
        .init(label: "VFC cette nuit", value: "79 ms", reference: "64 ms au moins", status: .good, key: "HRV_NIGHT", days: nights(around: 70, by: 11, last: 79), low: 64),
        .init(label: "FC au repos", value: "45 bpm", reference: "49 bpm au plus", status: .good, key: "RESTING_HR", days: nights(around: 47, by: 3, last: 45), high: 49),
        .init(label: "Sommeil", value: "7 h 32", reference: "6 h au moins", status: .good, key: "SLEEP", days: nights(around: 430, by: 60, last: 452), low: 360),
        .init(label: "Fatigue d’entraînement", value: "Basse", reference: "Basse au plus", status: .good, key: "FATIGUE"),
        .init(label: "Séances dures, 7 jours", value: "1, il y a 5 j", reference: "1 au plus, il y a 2 j", status: .good, key: "HARD_WORK", days: (0..<7).map { .init(day: day(6 - $0), value: $0 == 1 ? 1 : 0) }),
    ]
    /// A bad week: the trend and last night under the range, for an easing (`morning-easing`).
    static let lowEvidence: [V1BodySignal] = [
        .init(label: "VFC sur 7 jours", value: "58 ms", reference: "67 à 73 ms", status: .low, key: "HRV_TREND", days: nights(around: 66, by: 4, last: 58), low: 67, high: 73),
        .init(label: "VFC cette nuit", value: "52 ms", reference: "64 ms au moins", status: .low, key: "HRV_NIGHT", days: nights(around: 64, by: 11, last: 52), low: 64),
    ] + evidence.dropFirst(2)
    static let easing: [V1SessionChangeRow] = [
        .init(label: "Blocs", from: "4 × 8 min seuil", to: "Aucun"),
        .init(label: "Cible", from: "5:00–5:15 /km", to: "5:45–6:20 /km"),
        .init(label: "Durée", from: "60 min", to: "45 min", delta: "−25 %"),
        .init(label: "Charge", from: "71", to: "39", delta: "−45 %"),
    ]
    static let shapes = V1SessionShapes(
        from: [step(15, 0.3), step(50, 0.42), step(10, 0.25)],
        to: [step(15, 0.3), step(17, 0.42)] + (0..<3).flatMap { _ in [step(8, 0.69, true), step(3, 0.25)] } + [step(10, 0.25)]
    )
    static let easedShapes = V1SessionShapes(
        from: [step(15, 0.5)] + (0..<4).flatMap { _ in [step(8, 0.96, true), step(1.5, 0.4)] } + [step(7, 0.45)],
        to: [step(10, 0.5), step(28, 0.6), step(7, 0.45)]
    )

    static let raisingProposal = V1TodayMorningProposal(
        checkInDone: false,
        decisionId: "d", sessionId: "s", sessionType: "BIKE", direction: .up,
        changeSummary: "3 × 8 min tempo · charge 45 → 53",
        why: "Tous tes signaux sont dans ta plage. Des blocs au tempo entrent dans ta sortie, sans l’allonger.",
        from: .init(intensityLabel: "Endurance", durationMin: 75, description: "15 min échauffement · 50 min endurance · 10 min retour au calme"),
        to: .init(intensityLabel: "Tempo", durationMin: 75, description: "15 min échauffement · 17 min endurance · 3× (8 min tempo + 3 min récup) · 10 min retour au calme"),
        changes: changes, evidence: evidence, shapes: shapes
    )
    static let easingProposal = V1TodayMorningProposal(
        checkInDone: true,
        decisionId: "d", sessionId: "s", sessionType: "RUN", direction: .down,
        changeSummary: "Seuil → Endurance · 60 → 45 min · charge 71 → 39",
        why: "Ton corps n’a pas récupéré. Le travail dur sort de la séance, la sortie reste, facile et plus courte.",
        from: .init(intensityLabel: "Seuil", durationMin: 60, description: "15 min échauffement · 4× (8 min seuil + 1 min 30 récup) · 7 min retour au calme"),
        to: .init(intensityLabel: "Endurance", durationMin: 45, description: "10 min échauffement · 28 min endurance · 7 min retour au calme"),
        changes: easing, evidence: lowEvidence, shapes: easedShapes
    )

    private static func step(_ minutes: Double, _ cost: Double, _ isWork: Bool = false) -> V1SessionShapes.Step {
        .init(seconds: minutes * 60, cost: cost, isWork: isWork)
    }

    private static func day(_ ago: Int) -> String {
        TrainingDayId.today(now: Calendar.current.date(byAdding: .day, value: -ago, to: .now) ?? .now)
    }

    /// Four weeks that wander `by` either side of a level and end on `last`.
    private static func nights(around level: Double, by spread: Double, last: Double) -> [V1BodySignal.Day] {
        (0..<28).map { n in
            let wander = (sin(Double(n) * 1.7) + sin(Double(n) * 0.6)) / 2
            return .init(day: day(27 - n), value: n == 27 ? last : (level + spread * wander).rounded())
        }
    }
}
#endif
