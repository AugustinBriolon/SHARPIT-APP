import SwiftUI

/// What a session holds, top to bottom: who and when, its figures, what the forecast asks, its steps, then why the coach
/// wrote it. Mobility and stretches live in their own drawer (`SessionRoutinesSheet`). Shared by the
/// planned session's drawer and the proposal's page, so both read the same; each screen adds
/// its own actions under the why.
///
struct PlannedSessionSummary<Actions: View>: View {
    let preview: PlannedSessionPreview
    let steps: [V1PlannedSessionStep]
    let stepsAreDerived: Bool
    var isLoadingBreakdown = false
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
            VStack(alignment: .leading, spacing: 20) {
                header
                if let rationale = preview.rationale, !rationale.isEmpty {
                    // The coach's reason, read before the figures it explains.
                    Text(rationale)
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let change = preview.change {
                    SessionChangeCard(change: change, hue: hue)
                }
                if !preview.metrics.isEmpty {
                    figures
                }
            }
            actions
            if !preview.conditions.isEmpty || preview.weather != nil {
                SessionConditionsSection(advisories: preview.conditions, weather: preview.weather)
            }
            VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                if !steps.isEmpty {
                    PlannedSessionBreakdownList(steps: steps, derived: stepsAreDerived, hue: hue, showsShape: !isDrawnByChange)
                        .padding(.top, SharpitSpacing.xs)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else if isLoadingBreakdown {
                    HStack(spacing: SharpitSpacing.xs) {
                        ProgressView()
                        Text("Chargement du déroulé…")
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
            }
            // No « Consigne »: the déroulé already says what to do, step by step.
        }
    }

    /// « Clé » when the coach marked it, then the sport's tile beside the title and the day — the
    /// head a done activity wears, so the plan and what was done read alike (2026-11-29).
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            if preview.isKey {
                CliniqueStatusPill(String(localized: "Clé"), status: .pro)
            }
            HStack(alignment: .center, spacing: 14) {
                CliniqueSportTile(symbol: preview.symbolName, size: 56, sport: preview.sportType, isGlass: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(PlannedSessionReadout.title(sport: preview.sport, title: preview.title))
                        .font(SharpitTypography.system(size: 22, weight: .semibold, relativeTo: .title2, digits: true))
                        .tracking(-0.4)
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                    if let date = preview.date {
                        Text(date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide)).capitalizedFirst)
                            .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The figures two to a row between hairlines, each glyph in the sport's hue — the grid a done
    /// activity opens on, so a session reads the same before and after it is done.
    private var figures: some View {
        ActivityHeroCard(
            metrics: preview.metrics.map { ActivityHeroMetricData(label: $0.label, value: $0.value, unit: nil, symbol: $0.symbol) },
            hue: hue
        )
    }

    private var hue: Color { SharpitSportTone.hue(for: preview.sportType) }

    /// The change's card already draws this session, unless it was edited since.
    private var isDrawnByChange: Bool {
        guard let drawn = preview.change?.shapes?.to, let shape = SessionShapeSegment.segments(from: steps) else { return false }
        return abs(drawn.reduce(0) { $0 + $1.seconds } - shape.reduce(0) { $0 + $1.seconds }) < 60
    }

}

/// How a planned session words itself.
nonisolated enum PlannedSessionReadout {
    /// « Vélo · Seuil 2 × 12 min »; the title alone when it already names the sport or is it.
    static func title(sport: String, title: String) -> String {
        title.localizedCaseInsensitiveContains(sport) ? title : "\(sport) · \(title)"
    }
}

extension PlannedSessionSummary where Actions == EmptyView {
    init(preview: PlannedSessionPreview) {
        self.init(
            preview: preview, steps: preview.steps, stepsAreDerived: preview.stepsAreDerived
        ) { EmptyView() }
    }
}

/// A session the coach proposes, read in full. Pushed inside the generator — one sheet at a
/// time, as the HIG asks.
struct ProposedSessionPage: View {
    let session: V1GeneratedSession
    /// Off where the page is a sheet of its own, closed by a swipe: the session's name heads it.
    var showsTitle = true
    @Environment(\.isExpertReading) private var isExpertReading

    var body: some View {
        ScrollView {
            PlannedSessionSummary(preview: PlannedSessionPreview(generated: session, isExpertReading: isExpertReading))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, SharpitSpacing.md)
        }
        .cliniqueSheet(washColor: SharpitSportTone.hue(for: session.type).opacity(0.16), height: 240)
        .navigationTitle(showsTitle ? String(localized: "Séance proposée") : "")
        .navigationBarTitleDisplayMode(.inline)
    }
}
