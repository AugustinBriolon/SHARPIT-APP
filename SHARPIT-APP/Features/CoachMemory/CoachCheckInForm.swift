import SwiftUI

/// « Programmer un point » (SHARPIT ADR-164): what the coach should look at, on which days, and
/// when — the morning or midday sync. Saving waits for the server, which may refuse it for Pro.
struct CoachCheckInForm: View {
    let store: CoachCheckInsStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CoachCheckInDraft()
    @State private var refusal: String?
    @State private var saving = false
    @FocusState private var instructionFocused: Bool
    @Environment(ProStore.self) private var pro: ProStore?

    /// Known before a word is typed: an athlete below Pro reads what the feature is instead of
    /// filling a form the server refuses.
    private var needsPro: Bool { store.needsPro || pro?.pro?.isPro == false }

    var body: some View {
        if needsPro {
            SharpitProTeaser(
                title: String(localized: "Points de suivi"),
                message: String(localized: "Le coach regarde ce que tu lui demandes, les jours que tu choisis, et te répond le matin ou à midi.")
            )
            .padding(.horizontal, 24)
            .frame(maxHeight: .infinity, alignment: .top)
            .sharpitSheet()
            .navigationTitle("Programmer un point")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            form
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Que doit regarder le coach ?")
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                    TextField(
                        String(localized: "Mes jambes sont-elles prêtes pour la sortie longue de samedi ?"),
                        text: $draft.instruction,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                    .focused($instructionFocused)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SharpitColor.outline))
                    Text("\(draft.instruction.count) / 280")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .monospacedDigit()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Quels jours ?")
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                    HStack(spacing: 6) {
                        ForEach(1...7, id: \.self) { day in
                            dayChip(day)
                        }
                    }
                    Text(draft.weekdays.isEmpty ? String(localized: "Aucun jour choisi : tous les jours.") : " ")
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Quand ?")
                        .font(SharpitTypography.sectionTitle)
                        .tracking(SharpitTypography.sectionTitleTracking)
                        .foregroundStyle(SharpitColor.foreground)
                    Picker(String(localized: "Moment"), selection: $draft.moment) {
                        Text("Le matin").tag(V1CoachCheckIn.Moment.morning)
                        Text("À midi").tag(V1CoachCheckIn.Moment.midday)
                    }
                    .pickerStyle(.segmented)
                    Toggle(String(localized: "Une seule fois"), isOn: $draft.once)
                        .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                }

                if let refusal {
                    Text(refusal)
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.statusAlertForeground)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.sm)
            .padding(.bottom, 110)
        }
        .scrollDismissesKeyboard(.interactively)
        .sharpitSheet()
        .navigationTitle("Programmer un point")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await save() }
            } label: {
                Text(saving ? String(localized: "Enregistrement…") : String(localized: "Programmer"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
            .disabled(!draft.canSave || saving)
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .onAppear { instructionFocused = true }
        .onChange(of: draft.instruction) { _, text in
            if text.count > 280 { draft.instruction = String(text.prefix(280)) }
        }
    }

    private func dayChip(_ day: Int) -> some View {
        let isOn = draft.weekdays.contains(day)
        return Button {
            if isOn { draft.weekdays.remove(day) } else { draft.weekdays.insert(day) }
        } label: {
            Text(CoachCheckInReadout.dayInitial(day))
                .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline))
                .foregroundStyle(isOn ? SharpitColor.primaryForeground : SharpitColor.foreground)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if isOn { Capsule().fill(SharpitColor.primary) } else { Color.clear.sharpitGlassTrack(in: Capsule()) }
                }
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel(CoachCheckInReadout.dayName(day))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func save() async {
        saving = true
        refusal = await store.create(draft)
        saving = false
        if refusal == nil { dismiss() }
    }
}
