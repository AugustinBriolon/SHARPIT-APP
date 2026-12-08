import SwiftData
import SwiftUI

/// Réglages → Seuils & repères: the yardstick load is read against. One white card per
/// discipline, its references as rows — name and what the value means on the left, the figure
/// typed in place on the right — saved as they are typed.
struct ThresholdsView: View {
    @State private var store: AthleteProfileStore
    @State private var form = ProfileFormState()
    @State private var autoSaveTask: Task<Void, Never>?
    @State private var hasLoaded = false
    /// The records' estimates; nil for a client that offers none.
    @State private var suggestions: ThresholdSuggestionStore?
    /// The guided tests (SHARPIT ADR-157): one to plan, or a result to apply.
    @State private var tests: ThresholdTestStore
    /// A zone method picked and not yet applied: the dialog asks where it applies first.
    @State private var pendingZoneMethod: HrZoneMethod?

    init(
        client: any AthleteProfileServing,
        tokenProvider: @escaping () async throws -> String,
        modelContext: ModelContext? = nil
    ) {
        _store = State(initialValue: AthleteProfileStore(
            client: client,
            tokenProvider: tokenProvider,
            modelContext: modelContext
        ))
        _suggestions = State(initialValue: (client as? any ThresholdEstimating).map {
            ThresholdSuggestionStore(client: $0, tokenProvider: tokenProvider)
        })
        _tests = State(initialValue: ThresholdTestStore(tokenProvider: tokenProvider, modelContext: modelContext))
    }

    private static let ownedFields: [ProfileFormField] = [
        .ftpW, .maxHr, .lthr, .runThresholdPace, .runEasyPace, .swimCss, .poolLength,
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Seuils et repères")
                        .font(SharpitTypography.system(size: 32, weight: .semibold, relativeTo: .largeTitle))
                        .tracking(-0.6)
                        .foregroundStyle(SharpitColor.foreground)
                        .accessibilityAddTraits(.isHeader)
                    Text(sourceText)
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let suggestions, suggestions.preview?.hasChanges == true {
                    ThresholdSuggestionCard(
                        store: suggestions,
                        onApply: applyEstimates
                    )
                    .transition(.opacity)
                }

                ThresholdTestsSection(store: tests) {
                    // The applied result is the profile's now: the cards below show it.
                    Task {
                        await store.refresh()
                        form = ProfileFormState(profile: store.profile)
                    }
                }

                cardioSection

                bikeSection

                runSection

                swimSection

                estimatesSection

                historySection
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.xs)
            .padding(.bottom, 96)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .cliniqueSheet(wash: suggestions?.preview?.hasChanges == true ? .watch : .neutral, height: 240)
        .navigationTitle("Seuils et repères")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("") } }
        .task {
            // The reads are independent: asked together, the guided test no longer waits
            // behind the profile, the history and the estimates, one after the other.
            async let history: Void = store.loadHistory()
            async let preview: Void? = suggestions?.loadPreview()
            async let guidedTests: Void = tests.load()
            if store.phase != .loaded {
                await store.load()
            }
            form = ProfileFormState(profile: store.profile)
            hasLoaded = true
            _ = await (history, preview, guidedTests)
        }
        // The server's profile after an apply: the form takes the stored values,
        // even where the server wrote them differently from what was shown.
        .onChange(of: suggestions?.revision) { _, _ in
            form = ProfileFormState(profile: store.profile)
        }
        .animation(SharpitMotion.reveal, value: suggestions?.preview)
        .onChange(of: store.profile) { _, newProfile in
            if !hasLoaded || form.patch(against: newProfile).isEmpty {
                form = ProfileFormState(profile: newProfile)
                hasLoaded = true
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Source

    /// Where the figures come from, said once under the title.
    private var sourceText: String {
        if let syncedAt = store.profile.thresholdsSyncedAt {
            return String(localized: "Importés de ta montre ") + SyncReadout.age(of: syncedAt, now: .now) + String(localized: ". Ils s'y règlent aussi.")
        }
        return String(localized: "Saisis à la main. Ils règlent tes zones et la charge de chaque séance.")
    }

    // MARK: - Disciplines

    private var cardioSection: some View {
        disciplineCard(title: String(localized: "Cardio")) {
            ThresholdRow(
                label: String(localized: "FC max"),
                text: $form.maxHr,
                placeholder: "190",
                unit: "bpm",
                keyboard: .numberPad,
                error: form.error(for: .maxHr),
                hint: nil,
                onChange: scheduleAutoSave
            )
            ThresholdRow(
                label: String(localized: "Seuil lactique"),
                text: $form.lthr,
                placeholder: "168",
                unit: "bpm",
                keyboard: .numberPad,
                error: form.error(for: .lthr),
                hint: lthrHint,
                onChange: scheduleAutoSave
            )
            zoneMethodRow
        }
    }

    private var zoneMethod: HrZoneMethod { store.profile.hrZoneMethod ?? .lthr }

    /// The method zones are bounded with. Never part of the auto-save: a change asks first
    /// whether it rewrites the history (SHARPIT ADR-165).
    private var zoneMethodRow: some View {
        let method = pendingZoneMethod ?? zoneMethod
        let maxHr = ProfileFieldFormat.parseInteger(form.maxHr)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: SharpitSpacing.sm) {
                Text("Zones cardiaques")
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                Spacer(minLength: SharpitSpacing.xs)
                Picker(selection: Binding(
                    get: { method },
                    set: { if $0 != zoneMethod { pendingZoneMethod = $0 } }
                )) {
                    ForEach(HrZoneMethod.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text("Zones cardiaques")
                } currentValueLabel: {
                    // The row is too narrow for « Seuil lactique (LTHR) »; the menu keeps it whole.
                    Text(method == .lthr ? "LTHR" : method.label)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(SharpitColor.foreground)
                .fixedSize()
            }
            // shortcut: no resting HR is read on this screen, so the reserve shows in percentages.
            Text(HrZoneBounds.line(method, maxHr: maxHr, lthr: ProfileFieldFormat.parseInteger(form.lthr), restingHr: nil))
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
            if method != .lthr, maxHr == nil {
                Text("Renseigne ta FC max pour utiliser cette méthode.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
            } else if method == .hrReserve {
                Text("La réserve part de ta FC de repos, lue sur ta montre.")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let since = HrZoneBounds.sinceLine(
                since: store.profile.hrZoneMethodSince,
                before: store.profile.hrZoneMethodBefore
            ) {
                Text(since)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.foreground)
            }
        }
        .padding(.vertical, 12)
        .alert(
            "Appliquer les nouvelles zones",
            isPresented: Binding(
                get: { pendingZoneMethod != nil },
                set: { if !$0 { pendingZoneMethod = nil } }
            ),
            presenting: pendingZoneMethod
        ) { picked in
            Button("À tout l'historique") { applyZoneMethod(picked, scope: .history) }
            Button("À partir d'aujourd'hui") { applyZoneMethod(picked, scope: .fromToday) }
            Button("Annuler", role: .cancel) { pendingZoneMethod = nil }
        }
    }

    private func applyZoneMethod(_ method: HrZoneMethod, scope: HrZoneMethodScope) {
        var patch = AthleteProfilePatch()
        patch.setHrZoneMethod(method, scope: scope)
        store.save(patch)
        pendingZoneMethod = nil
    }

    private var lthrHint: String {
        guard let lthr = ProfileFieldFormat.parseInteger(form.lthr),
              let maxHr = ProfileFieldFormat.parseInteger(form.maxHr), maxHr > 0
        else { return "LTHR" }
        let pct = Int((Double(lthr) / Double(maxHr) * 100).rounded())
        return String(localized: "LTHR · \(pct) % de la FC max")
    }

    private var bikeSection: some View {
        disciplineCard(title: String(localized: "Vélo")) {
            ThresholdRow(
                label: "FTP",
                text: $form.ftpW,
                placeholder: "280",
                unit: "W",
                keyboard: .numberPad,
                error: form.error(for: .ftpW),
                hint: ftpHint,
                onChange: scheduleAutoSave
            )
        }
    }

    private var ftpHint: String {
        guard let w = ProfileFieldFormat.parseInteger(form.ftpW),
              let weight = store.profile.targetWeightKg, weight > 0
        else { return String(localized: "Puissance tenue une heure") }
        return Self.oneDecimal(Double(w) / weight) + " W/kg"
    }

    private var runSection: some View {
        disciplineCard(title: String(localized: "Course à pied")) {
            ThresholdRow(
                label: String(localized: "Allure seuil"),
                text: $form.runThresholdPace,
                placeholder: "4:15",
                unit: "/km",
                keyboard: .numbersAndPunctuation,
                error: form.error(for: .runThresholdPace),
                hint: paceHint(form.runThresholdPace),
                onChange: scheduleAutoSave
            )
            ThresholdRow(
                label: String(localized: "Allure endurance"),
                text: $form.runEasyPace,
                placeholder: derivedEasyPacePlaceholder,
                unit: "/km",
                keyboard: .numbersAndPunctuation,
                error: form.error(for: .runEasyPace),
                hint: easyPaceHint,
                onChange: scheduleAutoSave
            )
        }
    }

    private var derivedEasyPacePlaceholder: String {
        guard let threshold = ProfileFieldFormat.parsePace(form.runThresholdPace), threshold > 0 else {
            return "5:00"
        }
        let derived = Int((threshold * 1.15).rounded())
        return ProfileFieldFormat.pace(Double(derived))
    }

    private var easyPaceHint: String? {
        if let hint = paceHint(form.runEasyPace) { return "Z2 · " + hint }
        if form.runEasyPace.trimmingCharacters(in: .whitespaces).isEmpty,
           ProfileFieldFormat.parsePace(form.runThresholdPace) != nil {
            return String(localized: "Z2 · vide, déduite du seuil")
        }
        return "Z2"
    }

    private func paceHint(_ text: String) -> String? {
        guard let paceSec = ProfileFieldFormat.parsePace(text), paceSec > 0 else { return nil }
        return Self.oneDecimal(3600.0 / paceSec) + " km/h"
    }

    /// « 2,6 », « 10,8 »: the comma the rest of the app reads.
    private static func oneDecimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).locale(SharpitLocale.current))
    }

    private var swimSection: some View {
        disciplineCard(title: String(localized: "Natation")) {
            ThresholdRow(
                label: String(localized: "Vitesse critique"),
                text: $form.swimCss,
                placeholder: "1:38",
                unit: "/100 m",
                keyboard: .numbersAndPunctuation,
                error: form.error(for: .swimCss),
                hint: String(localized: "CSS · allure seuil en continu"),
                onChange: scheduleAutoSave
            )
            poolLengthRow
        }
    }

    private var poolLengthRow: some View {
        HStack(spacing: SharpitSpacing.sm) {
            Text("Bassin")
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
            Spacer(minLength: SharpitSpacing.xs)
            SharpitSegmentedControl(
                selection: Binding(
                    get: { form.poolLength },
                    set: { form.poolLength = $0; scheduleAutoSave() }
                ),
                options: ["25", "50"].map { .init(value: $0, label: "\($0) m") }
            )
            .frame(width: 148)
        }
        .padding(.vertical, SharpitSpacing.sm)
    }

    // MARK: - Measured by the watch

    @ViewBuilder
    private var estimatesSection: some View {
        let running = store.profile.vo2maxRunning
        let cycling = store.profile.vo2maxCycling
        if running != nil || cycling != nil {
            disciplineCard(title: String(localized: "Mesuré par ta montre")) {
                if let running { measuredRow(String(localized: "VO₂max course"), value: running) }
                if let cycling { measuredRow(String(localized: "VO₂max vélo"), value: cycling) }
            }
        }
    }

    private func measuredRow(_ title: String, value: Int) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            Text(title)
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
            Spacer(minLength: SharpitSpacing.xs)
            SharpitRowFigure(value: "\(value)", unit: "ml/kg/min")
        }
        .frame(minHeight: SharpitSpacing.rowHeight)
        .accessibilityElement(children: .combine)
    }

    // MARK: - History

    @ViewBuilder
    private var historySection: some View {
        if !store.history.isEmpty {
            disciplineCard(title: String(localized: "Historique")) {
                ForEach(store.history) { snapshot in
                    historyRow(snapshot)
                }
            }
        }
    }

    private func historyRow(_ snapshot: V1ThresholdSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: SharpitSpacing.xs) {
                Text(snapshot.createdAt.sharpitFormatted(.dateTime.day().month(.abbreviated).year()))
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                Spacer(minLength: SharpitSpacing.xs)
                Text(snapshot.sourceLabel)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
            Text(formattedSnapshotValues(snapshot))
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
        }
        .padding(.vertical, SharpitSpacing.sm)
        .accessibilityElement(children: .combine)
    }

    private func formattedSnapshotValues(_ snapshot: V1ThresholdSnapshot) -> String {
        var parts: [String] = []
        if let ftpW = snapshot.ftpW { parts.append("\(ftpW) W") }
        if let lthr = snapshot.lthr { parts.append("\(lthr) bpm") }
        if let pace = snapshot.runThresholdPaceSecPerKm {
            parts.append(ProfileFieldFormat.pace(pace) + " /km")
        }
        if let css = snapshot.swimCssSecPer100m {
            parts.append(ProfileFieldFormat.pace(css) + " /100 m")
        }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    // MARK: - Card

    /// A discipline's references: its name, then its lines split by hairlines.
    private func disciplineCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(SharpitTypography.sectionTitle)
                .tracking(SharpitTypography.sectionTitleTracking)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Group(subviews: content()) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { CliniqueDivider() }
                        row
                    }
                }
            }
        }
    }

    // MARK: - Auto-Save

    private func scheduleAutoSave() {
        guard hasLoaded else { return }
        autoSaveTask?.cancel()
        autoSaveTask = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            performAutoSave()
        }
    }

    @MainActor
    private func performAutoSave() {
        guard Self.ownedFields.allSatisfy({ form.error(for: $0) == nil }) else { return }
        let patch = form.patch(against: store.profile)
        guard !patch.isEmpty else { return }
        store.save(patch)
        // A threshold typed by hand may settle or reopen a proposal.
        if let suggestions {
            Task {
                await store.settle()
                await suggestions.loadPreview()
            }
        }
    }

    // MARK: - Estimates

    /// The kept proposals show in the fields on the tap; a value being typed is saved first,
    /// so the estimate is written after it rather than raced by it.
    private func applyEstimates() {
        guard let suggestions else { return }
        autoSaveTask?.cancel()
        performAutoSave()
        suggestions.apply(to: store)
        form = ProfileFormState(profile: store.profile)
    }
}

// MARK: - Threshold Row

/// One reference as a row: its name and what it means on the left, the figure typed in place on
/// the right. A tap anywhere on the row puts the cursor in the figure.
private struct ThresholdRow: View {
    let label: String
    @Binding var text: String
    let placeholder: String
    let unit: String
    var keyboard: UIKeyboardType = .numberPad
    var error: String?
    var hint: String?
    var onChange: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                if let line = error ?? hint {
                    Text(line)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(error != nil ? SharpitColor.signalRisk : SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: SharpitSpacing.xs)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                TextField(placeholder, text: $text)
                    .font(SharpitTypography.system(size: 17, weight: .semibold, relativeTo: .body, digits: true))
                    .foregroundStyle(error != nil ? SharpitColor.signalRisk : SharpitColor.foreground)
                    .multilineTextAlignment(.trailing)
                    .sharpitKeyboard(keyboard)
                    .focused($isFocused)
                    .frame(width: 72)
                    .onChange(of: text) { _, _ in onChange() }
                Text(unit)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .padding(.vertical, 12)
        .frame(minHeight: SharpitSpacing.rowHeight)
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
    }
}
