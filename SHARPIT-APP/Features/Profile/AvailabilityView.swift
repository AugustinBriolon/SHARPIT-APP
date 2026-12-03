import SwiftData
import SwiftUI

/// Paramètres › Disponibilités (SHARPIT ADR-152): the structured week — hours, each day's shape, the
/// gap between two sessions — which the coach reads and the Gate checks. The gym is Matériel's.
struct AvailabilityView: View {
    @State private var store: AthleteProfileStore
    @State private var week = V1TrainingAvailability()
    @State private var saved = V1TrainingAvailability()
    @State private var hasLoaded = false
    @State private var editingDay: Int?

    init(
        client: any AthleteProfileServing,
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil
    ) {
        let store = AthleteProfileStore(client: client, tokenProvider: tokenProvider, modelContext: modelContext)
        _store = State(initialValue: store)
        // A profile kept on the iPhone opens the page at once, declared week or not.
        if let kept = store.keptProfile() {
            let week = kept.trainingAvailability ?? V1TrainingAvailability()
            _week = State(initialValue: week)
            _saved = State(initialValue: week)
            _hasLoaded = State(initialValue: true)
        }
    }

    @ViewBuilder var body: some View {
        // Unread with nothing kept, the week is unknown, not empty: an editable blank would
        // send that blank over the declared week on the first change.
        if !hasLoaded, case .failed(let message) = store.phase {
            SharpitStateMessage.failed(message) { Task { await read() } }
                .navigationTitle("Disponibilités")
                .navigationBarTitleDisplayMode(.inline)
        } else {
            page
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("Disponibilités")
                    .font(SharpitTypography.system(size: 32, weight: .semibold, relativeTo: .largeTitle))
                    .tracking(-0.6)
                    .foregroundStyle(SharpitColor.foreground)
                    .accessibilityAddTraits(.isHeader)
                section(String(localized: "Horaires")) { hours }
                section(String(localized: "Ta semaine")) { days }
                section(String(localized: "Deux séances le même jour")) { gap }
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, 110)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .cliniqueSheet(wash: .neutral, height: 240)
        .disabled(!hasLoaded)
        .navigationTitle("Disponibilités")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("") } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if week != saved {
                Button { save() } label: { Text("Enregistrer").frame(maxWidth: .infinity) }
                    .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                    .padding(.horizontal, 16)
                    .padding(.vertical, SharpitSpacing.xs)
                    .transition(.opacity)
            }
        }
        .animation(SharpitMotion.fade, value: week != saved)
        .sheet(item: Binding(get: { editingDay.map(EditedDay.init) }, set: { editingDay = $0?.id })) { day in
            DayPlanSheet(weekday: day.id, week: $week)
                .presentationDetents([.large])
                .sharpitSheet()
        }
        .task { await read() }
    }

    private func read() async {
        await store.load()
        guard store.phase == .loaded else { return }
        // The server's answer replaces the kept one, unless the athlete already changed something.
        if week == saved {
            week = store.profile.trainingAvailability ?? V1TrainingAvailability()
            saved = week
        }
        hasLoaded = true
    }

    private struct EditedDay: Identifiable { let id: Int }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            Text(title)
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func save() {
        var patch = AthleteProfilePatch()
        patch.setTrainingAvailability(week)
        store.save(patch)
        saved = week
    }

    // MARK: - Sections

    private var hours: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            Toggle(String(localized: "Pas de séance avant"), isOn: clockToggle(\.earliestStart, default: "07:30"))
            if let start = week.earliestStart {
                DatePicker(String(localized: "Avant"), selection: clockBinding(\.earliestStart, fallback: start), displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
            CliniqueDivider()
            Toggle(String(localized: "Pas de séance après"), isOn: clockToggle(\.latestEnd, default: "20:00"))
            if let end = week.latestEnd {
                DatePicker(String(localized: "Après"), selection: clockBinding(\.latestEnd, fallback: end), displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
        }
        .font(SharpitTypography.body)
    }

    private var days: some View {
        VStack(spacing: 0) {
            ForEach(V1TrainingAvailability.weekdaysMondayFirst, id: \.self) { day in
                if day != V1TrainingAvailability.weekdaysMondayFirst.first { CliniqueDivider() }
                Button { editingDay = day } label: {
                    HStack(spacing: SharpitSpacing.sm) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(AvailabilityReadout.dayName(day))
                                .font(SharpitTypography.bodyEmphasis)
                                .foregroundStyle(SharpitColor.foreground)
                            Text(AvailabilityReadout.daySummary(week.dayPlan(day), isFree: week.availableWeekdays.contains(day)))
                                .font(SharpitTypography.meta)
                                .foregroundStyle(SharpitColor.slate)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: SharpitSpacing.xs)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SharpitColor.slate.opacity(0.6))
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 12)
                    .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
            }
        }
    }

    /// The hours kept between two sessions of one day, on the page's one row of choices.
    private var gap: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitSegmentedChoice(
                options: AvailabilityReadout.gapChoices,
                label: AvailabilityReadout.gapLabel,
                selection: Binding(
                    get: { week.minHoursBetweenSessions ?? 0 },
                    set: { week.minHoursBetweenSessions = ($0 ?? 0) > 0 ? $0 : nil }
                )
            )
            Text(AvailabilityReadout.gapDetail(week.minHoursBetweenSessions))
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
    }


    private func clockToggle(_ key: WritableKeyPath<V1TrainingAvailability, String?>, default value: String) -> Binding<Bool> {
        Binding(get: { week[keyPath: key] != nil }, set: { week[keyPath: key] = $0 ? value : nil })
    }

    private func clockBinding(_ key: WritableKeyPath<V1TrainingAvailability, String?>, fallback: String) -> Binding<Date> {
        Binding(
            get: { AvailabilityReadout.date(week[keyPath: key] ?? fallback) },
            set: { week[keyPath: key] = AvailabilityReadout.clock($0) }
        )
    }
}

/// One weekday edited: free or not, long or short sessions, the sports it favours, its slots.
private struct DayPlanSheet: View {
    let weekday: Int
    @Binding var week: V1TrainingAvailability
    @Environment(\.dismiss) private var dismiss

    private var plan: V1DayPlan { week.dayPlan(weekday) ?? V1DayPlan() }

    private func update(_ change: (inout V1DayPlan) -> Void) {
        var edited = plan
        change(&edited)
        week.setDayPlan(edited, for: weekday)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Toggle(String(localized: "Je peux m'entraîner ce jour"), isOn: Binding(
                        get: { week.availableWeekdays.contains(weekday) },
                        set: { free in
                            var days = week.availableWeekdays.filter { $0 != weekday }
                            if free { days.append(weekday) }
                            week.availableWeekdays = V1TrainingAvailability.ordered(days)
                        }
                    ))
                    .font(SharpitTypography.body)
                    question(String(localized: "Quelles séances ?")) {
                        SharpitSegmentedChoice(
                            options: DayKind.allCases,
                            label: \.label,
                            selection: Binding(get: { DayKind(plan.length) }, set: { kind in update { $0.length = kind?.length } })
                        )
                    }
                    question(String(localized: "Sports à privilégier")) {
                        TripSportGrid(sports: Binding(
                            get: { Set((plan.sports ?? []).compactMap(AllowedDiscipline.init(rawValue:))) },
                            set: { picked in update { $0.sports = AllowedDiscipline.allCases.filter(picked.contains).map(\.rawValue) } }
                        ))
                    }
                    question(String(localized: "Créneaux préférés")) { slots }
                }
                .padding(.horizontal, SharpitSpacing.pageInset)
                .padding(.vertical, SharpitSpacing.md)
            }
            .background(SharpitColor.card)
            .navigationTitle(AvailabilityReadout.dayName(weekday))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
    }

    private enum DayKind: CaseIterable, Hashable {
        case any, long, short

        init(_ length: V1DayPlan.Length?) {
            switch length {
            case .long: self = .long
            case .short: self = .short
            case nil: self = .any
            }
        }

        var length: V1DayPlan.Length? {
            switch self {
            case .any: nil
            case .long: .long
            case .short: .short
            }
        }

        var label: String {
            switch self {
            case .any: String(localized: "Toutes")
            case .long: String(localized: "Longues")
            case .short: String(localized: "Courtes")
            }
        }
    }

    private var slots: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            ForEach(Array((plan.slots ?? []).enumerated()), id: \.offset) { index, slot in
                HStack(spacing: SharpitSpacing.sm) {
                    DatePicker(String(localized: "De"), selection: slotBinding(index, \.start, fallback: slot.start), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Text("à").foregroundStyle(SharpitColor.slate)
                    DatePicker(String(localized: "À"), selection: slotBinding(index, \.end, fallback: slot.end), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Spacer(minLength: 0)
                    Button { update { $0.slots?.remove(at: index) } } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SharpitColor.slate)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Retirer ce créneau")
                }
            }
            if (plan.slots ?? []).count < 4 {
                Button(String(localized: "Ajouter un créneau")) {
                    update { $0.slots = ($0.slots ?? []) + [V1TimeWindow(start: "18:00", end: "20:00")] }
                }
                .buttonStyle(CliniqueButtonStyle(kind: .outline))
            }
        }
    }

    private func slotBinding(_ index: Int, _ key: WritableKeyPath<V1TimeWindow, String>, fallback: String) -> Binding<Date> {
        Binding(
            get: {
                let slots = plan.slots ?? []
                return AvailabilityReadout.date(slots.indices.contains(index) ? slots[index][keyPath: key] : fallback)
            },
            set: { date in update { $0.slots?[index][keyPath: key] = AvailabilityReadout.clock(date) } }
        )
    }

    private func question(_ title: String, @ViewBuilder answer: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(SharpitTypography.system(size: 20, weight: .semibold, relativeTo: .title3))
                .tracking(-0.3)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            answer()
        }
    }
}

/// How the availability page words a day and turns « 07:30 » into a picker's date and back.
nonisolated enum AvailabilityReadout {
    static func dayName(_ weekday: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = AppLanguage.locale
        let names = calendar.standaloneWeekdaySymbols
        return names.indices.contains(weekday) ? names[weekday].capitalized(with: AppLanguage.locale) : ""
    }

    /// « Courtes · 12:00–14:00 · course », « Pas disponible », « Libre ».
    static func daySummary(_ plan: V1DayPlan?, isFree: Bool) -> String {
        var parts: [String] = []
        if let plan {
            switch plan.length {
            case .long: parts.append(String(localized: "Séances longues"))
            case .short: parts.append(String(localized: "Séances courtes"))
            case nil: break
            }
            if let slots = plan.slots, !slots.isEmpty {
                parts.append(slots.map { "\($0.start)–\($0.end)" }.joined(separator: ", "))
            }
            let sports = (plan.sports ?? []).compactMap(AllowedDiscipline.init(rawValue:)).map(\.label)
            if !sports.isEmpty { parts.append(sports.joined(separator: ", ")) }
        }
        if parts.isEmpty { return isFree ? String(localized: "Libre") : String(localized: "Pas de préférence") }
        return parts.joined(separator: " · ")
    }

    /// 0 is « no gap kept ».
    static let gapChoices = [0, 2, 3, 4, 6]

    static func gapLabel(_ hours: Int) -> String {
        hours == 0 ? String(localized: "Libre") : "\(hours) h"
    }

    static func gapDetail(_ hours: Int?) -> String {
        guard let hours, hours > 0 else { return String(localized: "Deux séances peuvent s'enchaîner, un brick par exemple.") }
        return String(localized: "Au moins \(hours) h entre la fin de la première et le début de la seconde.")
    }

    /// « 07:30 » as today's 07:30, for a picker.
    static func date(_ clock: String, calendar: Calendar = .current) -> Date {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return .now }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: .now) ?? .now
    }

    static func clock(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
