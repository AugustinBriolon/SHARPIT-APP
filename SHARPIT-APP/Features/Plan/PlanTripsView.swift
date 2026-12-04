import SwiftUI

/// Plan → « … » → Déplacements: the dated periods that change what can be planned, those under
/// way first. The server drops them once over, so nothing here is ever in the past.
struct PlanTripsView: View {
    @State private var store: CoachMemoryStore
    @State private var route: CoachMemoryFormRoute?
    @State private var hasLoaded = false
    /// Trips the athlete's calendar suggests and they have not declared (`CalendarTripDetector`).
    @State private var proposals: [CalendarTripCandidate] = []
    @State private var proposalToAdd: CalendarTripCandidate?

    private static let kinds: [CoachMemoryType] = [.travel, .constraint]

    init(client: any CoachMemoryServing, tokenProvider: @escaping () async throws -> String) {
        _store = State(initialValue: CoachMemoryStore(client: client, tokenProvider: tokenProvider))
    }

    var body: some View {
        content
            .navigationTitle("Déplacements")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(item: $route) { route in
                CoachMemoryEntryForm(store: store, kinds: Self.kinds, entry: route.entry)
            }
            .navigationDestination(item: $proposalToAdd) { proposal in
                CoachMemoryEntryForm(store: store, kinds: [.travel], entry: nil, prefill: CalendarTripDetector.draft(proposal))
            }
            .task {
                await store.load()
                hasLoaded = true
                readProposals()
            }
            // Back from the form: a trip just declared covers its event, which leaves the list.
            .onChange(of: store.entries) { _, _ in readProposals() }
    }

    @ViewBuilder private var content: some View {
        let schedule = PlanTravel.schedule(store.entries)
        if !schedule.isEmpty || !proposals.isEmpty {
            List {
                proposalSection
                section(String(localized: "En cours"), schedule.current)
                section(String(localized: "À venir"), schedule.upcoming)
            }
            .sharpitGroupedList()
            .refreshable { await store.load() }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { route = .new } label: { Text("Déclarer un déplacement").frame(maxWidth: .infinity) }
                    .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                    .padding(.horizontal, 16)
                    .padding(.vertical, SharpitSpacing.xs)
            }
        } else if !hasLoaded {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(SharpitCanvasBackground())
        } else if let failure = store.errorMessage {
            SharpitStateMessage.failed(failure) {
                Task { await store.load() }
            }
        } else {
            emptyState
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: CoachMemoryType.travel.symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(SharpitColor.slate)
                .accessibilityHidden(true)
            Text("Aucun déplacement prévu")
                .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3))
                .foregroundStyle(SharpitColor.foreground)
            Text("Dis où tu pars et quand : le plan s'allège ou se déplace sur ces jours-là.")
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
            Button("Déclarer un déplacement") { route = .new }
                .buttonStyle(CliniqueButtonStyle(kind: .primary))
                .padding(.top, 6)
        }
        .padding(.horizontal, 24)
        .padding(.top, SharpitSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SharpitColor.card)
    }

    private func readProposals() {
        proposals = CalendarTripDetector.candidates(
            AppleCalendarSync.shared.upcomingEventFacts(),
            declared: store.entries,
            dismissed: CalendarTripDismissals.all()
        )
    }

    /// « Dans ton calendrier »: each event that reads as a trip, with « Ajouter » (the form filled
    /// from it) and « Ignorer » (never proposed again).
    @ViewBuilder private var proposalSection: some View {
        if !proposals.isEmpty {
            Section(
                eyebrow: String(localized: "Dans ton calendrier"),
                footer: String(localized: "Repérés dans ton calendrier : ajoute ceux où tu pars, le plan en tiendra compte.")
            ) {
                ForEach(proposals) { proposal in
                    CalendarTripProposalRow(proposal: proposal) {
                        proposalToAdd = proposal
                    } dismiss: {
                        CalendarTripDismissals.dismiss(proposal.id)
                        withAnimation(SharpitMotion.reveal) { proposals.removeAll { $0.id == proposal.id } }
                    }
                }
            }
            .sharpitListRows()
        }
    }

    @ViewBuilder private func section(_ eyebrow: String, _ entries: [CoachMemoryEntry]) -> some View {
        if !entries.isEmpty {
            Section(eyebrow: eyebrow) {
                ForEach(entries) { entry in
                    Button { route = .edit(entry) } label: {
                        CoachMemoryEntryRow(entry: entry)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        SharpitSwipeDeleteButton {
                            Task { await store.deleteEntry(id: entry.id) }
                        }
                    }
                }
            }
            .sharpitListRows()
        }
    }
}

/// One event the calendar suggests as a trip: its name, where and when, then « Ajouter » in ink and
/// « Ignorer » plain beside it.
private struct CalendarTripProposalRow: View {
    let proposal: CalendarTripCandidate
    let add: () -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            HStack(alignment: .center, spacing: SharpitSpacing.sm) {
                Image(systemName: "calendar")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(SharpitColor.foreground)
                    .frame(width: 36, height: 36)
                    .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(proposal.title.isEmpty ? String(localized: "Événement") : proposal.title)
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.foreground)
                        .lineLimit(2)
                    Text(CalendarTripReadout.subtitle(proposal))
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption, digits: true))
                        .foregroundStyle(SharpitColor.slate)
                        .lineLimit(2)
                }
            }
            HStack(spacing: SharpitSpacing.xs) {
                Button("Ajouter", action: add)
                    .buttonStyle(CliniqueButtonStyle(kind: .primary))
                Button("Ignorer", action: dismiss)
                    .buttonStyle(CliniqueButtonStyle(kind: .plain))
                Spacer(minLength: 0)
            }
        }
        .padding(.vertical, SharpitSpacing.xxs)
    }
}

/// « Lyon · 12 – 14 déc. », or the days alone when the event names no place.
enum CalendarTripReadout {
    static func subtitle(_ proposal: CalendarTripCandidate, calendar: Calendar = .current) -> String {
        let format = Date.FormatStyle(locale: SharpitLocale.current).day().month(.abbreviated)
        let first = proposal.firstDay.formatted(format)
        let days = calendar.isDate(proposal.firstDay, inSameDayAs: proposal.lastDay)
            ? first
            : "\(first) – \(proposal.lastDay.formatted(format))"
        return [proposal.location, days].compactMap(\.self).joined(separator: " · ")
    }
}
