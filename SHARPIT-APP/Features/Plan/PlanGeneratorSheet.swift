import SwiftUI

/// Plan's « Remplir ma semaine »: a short request, then the week as the coach writes it, then
/// the sessions to keep. The generation lives in `PlanGenerationStore`, owned by Plan, so the
/// sheet can close and reopen on it at any point.
struct PlanGeneratorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SharpitToastCenter.self) private var toastCenter: SharpitToastCenter?
    @Environment(ProStore.self) private var pro: ProStore?
    @Bindable var store: PlanGenerationStore
    var onPlanChanged: () -> Void = {}
    /// The request fits half the screen; the week being written and the proposal take all of it.
    @State private var detent: PresentationDetent = PlanGeneratorSheet.request
    private static let request = PresentationDetent.fraction(0.72)

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .padding(.horizontal, 24)
                    .padding(.vertical, SharpitSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .cliniqueSheet(wash: isReady ? .good : .neutral, height: 200)
            .navigationTitle("Remplir ma semaine")
            .navigationBarTitleDisplayMode(.inline)
            // The page names itself; the bar keeps the way out.
            .toolbar {
                ToolbarItem(placement: .principal) { Text("") }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fermer")
                }
            }
            .task { await store.loadGoals() }
        }
        .presentationDetents([Self.request, .large], selection: $detent)
        .sharpitSheet()
        .onAppear { detent = needsRoom ? .large : Self.request }
        .onChange(of: needsRoom) { _, needsRoom in detent = needsRoom ? .large : Self.request }
    }

    private var needsRoom: Bool {
        if store.needsPro { return true }
        switch store.phase {
        case .idle, .failed: return false
        case .generating, .ready, .inserting: return true
        }
    }

    private var isReady: Bool {
        switch store.phase {
        case .ready, .inserting: true
        default: false
        }
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title, digits: true))
                .tracking(-0.4)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout, digits: true))
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.needsPro {
            SharpitProTeaser(
                title: String(localized: "Plan qui s’adapte"),
                message: PlanGeneratorSheet.proMessage(freeWeekNextAt: pro?.pro?.freeWeekNextAt)
            )
            // The refusal came from a spent free week: read when the next one opens.
            .task { await pro?.load() }
        } else {
            phaseContent
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch store.phase {
        case .idle:
            request(error: nil)
        case .failed(let message):
            request(error: message)
        case .generating(let drafts):
            GeneratingWeekView(
                days: store.dayIds(drafts),
                drafts: drafts,
                stage: store.stage,
                facts: store.facts,
                isCutOff: store.isCutOff
            )
        case .ready(let plan, let selected), .inserting(let plan, let selected):
            VStack(alignment: .leading, spacing: 14) {
                ProposedWeekView(
                    days: store.dayIds(plan.sessions),
                    plan: plan,
                    selected: selected,
                    targetLoad: store.targetLoad,
                    onToggle: { store.toggle($0) }
                )
                if let insertError = store.insertError {
                    Label(insertError, systemImage: "exclamationmark.triangle")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.signalRisk)
                }
            }
        }
    }

    private var selectedGoalTitle: String {
        store.goals.first { $0.id == store.goalId }?.title ?? String(localized: "Forme générale")
    }

    private func request(error: String?) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            heading(String(localized: "Remplir ma semaine"), String(localized: "Le coach écrit tes séances autour de tes jours libres, de ta forme et de ton objectif."))
            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                SharpitFieldLabel(String(localized: "Sur combien de temps"))
                SharpitSegmentedChoice(
                    options: [3, 7, 14],
                    label: { PlanGeneratorReadout.span($0) },
                    selection: Binding(get: { Optional(store.days) }, set: { store.days = $0 ?? store.days })
                )
            }

            if !store.goals.isEmpty {
                VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                    SharpitFieldLabel(String(localized: "Vers quel objectif"))
                    Menu {
                        Picker("Objectif", selection: $store.goalId) {
                            Text("Forme générale").tag(String?.none)
                            ForEach(store.goals) { goal in
                                Text(goal.title).tag(String?.some(goal.id))
                            }
                        }
                    } label: {
                        // One line whatever the goal's name: a long title is cut, never wrapped.
                        HStack(spacing: SharpitSpacing.xs) {
                            Text(selectedGoalTitle)
                                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                                .foregroundStyle(SharpitColor.foreground)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(SharpitColor.slate)
                        }
                        .sharpitFieldWell()
                    }
                }
            }

            SharpitFormField(String(localized: "Une demande (optionnel)"), placeholder: String(localized: "Deux sorties vélo, repos vendredi…"), text: $store.focus)
            // The asks heard most, a tap each: the sheet's one slow step was typing them.
            ScrollView(.horizontal) {
                HStack(spacing: SharpitSpacing.xs) {
                    ForEach(PlanGeneratorReadout.asks, id: \.self) { ask in
                        let isOn = PlanGeneratorReadout.holds(ask, in: store.focus)
                        Button { store.focus = PlanGeneratorReadout.toggling(ask, in: store.focus) } label: {
                            Text(ask)
                                .font(SharpitTypography.system(size: 14, weight: .regular, relativeTo: .footnote))
                                .foregroundStyle(isOn ? SharpitColor.primaryForeground : SharpitColor.foreground)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(isOn ? SharpitColor.primary : SharpitColor.tile, in: Capsule())
                        }
                        .buttonStyle(.sharpitPressable)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()

            if let error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.signalRisk)
            }
        }
    }

    /// Nothing to start or keep below Pro: the teaser above says why.
    @ViewBuilder
    private var actions: some View {
        if !store.needsPro {
            switch store.phase {
            case .idle, .failed:
                Button { store.start() } label: { Text("Générer").frame(maxWidth: .infinity) }
                    .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                    .padding(.horizontal, 16)
                    .padding(.vertical, SharpitSpacing.xs)
                    .background(SharpitColor.card)
            case .generating:
                // Nothing to do but wait or close — the cross is in the bar.
                EmptyView()
            case .ready(_, let selected), .inserting(_, let selected):
                let busy = if case .inserting = store.phase { true } else { false }
                HStack(spacing: 8) {
                    Button { Task { await insert() } } label: {
                        Group {
                            if busy { ProgressView().tint(SharpitColor.primaryForeground) } else { Text(GeneratedWeekReadout.add(selected.count)) }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                    .disabled(selected.isEmpty || busy)
                    Button { store.reset() } label: {
                        Text("Refaire")
                            .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                            .foregroundStyle(SharpitColor.foreground)
                            .padding(.horizontal, 20)
                            .frame(minHeight: 52)
                            .background(SharpitColor.card, in: Capsule())
                    }
                    .buttonStyle(.sharpitPressable)
                    .disabled(busy)
                }
                .padding(6)
                .sharpitGlassCapsule()
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
            }
        }
    }

    /// What the teaser says: a spent free week names the day the next one opens.
    static func proMessage(freeWeekNextAt: Date?, locale: Locale = AppLanguage.locale) -> String {
        guard let freeWeekNextAt else {
            return String(localized: "Le coach écrit ta semaine et la réajuste quand ta forme change. Tes séances déjà au plan restent à toi.")
        }
        let day = freeWeekNextAt.formatted(.dateTime.day().month(.wide).locale(locale))
        return String(localized: "Ta semaine offerte du mois est utilisée, la prochaine s'ouvre le \(day). Avec Pro, le coach écrit chaque semaine et la réajuste quand ta forme change.")
    }

    private func insert() async {
        guard let count = await store.insert() else {
            return
        }
        toastCenter?.show(
            count == 1 ? String(localized: "Une séance ajoutée au plan") : String(localized: "\(count) séances ajoutées au plan"),
            symbol: "calendar.badge.plus",
            tone: .success,
            autoDismissAfter: 3.0
        )
        onPlanChanged()
        dismiss()
    }
}

enum PlanGeneratorReadout {
    static var asks: [String] {
        [
            String(localized: "Plus léger"),
            String(localized: "Séances courtes"),
            String(localized: "Week-end libre"),
            String(localized: "Sans course à pied"),
        ]
    }

    private static func parts(_ focus: String) -> [String] {
        focus.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func holds(_ ask: String, in focus: String) -> Bool {
        parts(focus).contains { $0.localizedCaseInsensitiveCompare(ask) == .orderedSame }
    }

    /// Adds the ask to what is typed, or takes it back out; the athlete's own words stay.
    static func toggling(_ ask: String, in focus: String) -> String {
        guard holds(ask, in: focus) else { return (parts(focus) + [ask]).joined(separator: ", ") }
        return parts(focus).filter { $0.localizedCaseInsensitiveCompare(ask) != .orderedSame }.joined(separator: ", ")
    }

    /// How far ahead the coach writes, as the choice reads.
    static func span(_ days: Int) -> String {
        switch days {
        case 7: String(localized: "1 semaine")
        case 14: String(localized: "2 semaines")
        default: String(localized: "\(days) jours")
        }
    }
}
