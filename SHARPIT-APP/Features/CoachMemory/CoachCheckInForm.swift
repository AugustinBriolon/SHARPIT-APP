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

    /// One question a page, as the zone sheets ask theirs (`docs/adr/0032`): what, which days,
    /// when, then the point read back before it is kept.
    enum Step: Int, CaseIterable { case subject, days, moment, summary }

    @State private var step = Step.subject

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                answers
                Text(question)
                    .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title, digits: true))
                    .tracking(-0.4)
                    .foregroundStyle(SharpitColor.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Group {
                    switch step {
                    case .subject: subject
                    case .days: days
                    case .moment: moment
                    case .summary: summary
                    }
                }
                .transition(.opacity)
                if let refusal {
                    Text(refusal)
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.statusAlertForeground)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, SharpitSpacing.sm)
            .padding(.bottom, 110)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        // A plain sheet: with the wash, the tinted tiles and the tinted chips the page turned
        // purple (the athlete's remark, 2026-12-03). The emojis carry the colour on their own.
        .sharpitSheet()
        .navigationTitle("Programmer un point")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            SharpitBarBadge {
                Text("\(step.rawValue + 1) / \(Step.allCases.count)")
                    .font(SharpitTypography.meta)
                    .monospacedDigit()
                    .foregroundStyle(SharpitColor.slate)
            }
        }
        .safeAreaInset(edge: .bottom) {
            SharpitBareActions {
                Button {
                    if step == .summary { Task { await save() } } else { go(to: Step(rawValue: step.rawValue + 1) ?? .summary) }
                } label: {
                    Text(actionTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .primary, isLarge: true))
                .disabled(!draft.canSave || saving)
                // A disabled button is see-through; over the ideas scrolled under it, their
                // words read through its label. The sheet's own white keeps it solid.
                .background(SharpitColor.card, in: Capsule())
            }
        }
        .onAppear { instructionFocused = step == .subject }
        .onChange(of: draft.instruction) { _, text in
            if text.count > 280 { draft.instruction = String(text.prefix(280)) }
        }
    }

    private var question: String {
        switch step {
        case .subject: String(localized: "Que doit regarder le coach ?")
        case .days: String(localized: "Quels jours ?")
        case .moment: String(localized: "À quel moment ?")
        case .summary: String(localized: "C’est noté ?")
        }
    }

    private var actionTitle: String {
        if saving { return String(localized: "Enregistrement…") }
        return step == .summary ? String(localized: "Programmer") : String(localized: "Continuer")
    }

    private func go(to target: Step) {
        instructionFocused = false
        SharpitMotion.run { step = target }
    }

    /// The answers given so far, each a chip that leads back to its question.
    @ViewBuilder private var answers: some View {
        let given: [(Step, String)] = [
            (.subject, "💬 " + String(localized: "Le sujet")),
            (.days, "📅 " + CoachCheckInReadout.days(draft.weekdays.sorted())),
            (.moment, (draft.moment == .morning ? "🌅 " : "☀️ ") + CoachCheckInReadout.moment(draft.moment).capitalizedFirst),
        ].filter { $0.0.rawValue < step.rawValue }
        if !given.isEmpty {
            HStack(spacing: 6) {
                ForEach(given, id: \.0) { answer in
                    Button { go(to: answer.0) } label: {
                        Text(answer.1)
                            .font(SharpitTypography.system(size: 13, weight: .semibold, relativeTo: .footnote))
                            .foregroundStyle(SharpitColor.foreground)
                            .lineLimit(1)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(SharpitColor.tile, in: Capsule())
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityHint("Revient à cette question")
                }
            }
        }
    }

    private var subject: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(
                String(localized: "Mes jambes sont-elles prêtes pour la sortie longue de samedi ?"),
                text: $draft.instruction,
                axis: .vertical
            )
            .lineLimit(3...6)
            .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
            .focused($instructionFocused)
            .padding(.vertical, SharpitSpacing.sm)
            .sharpitFieldWell(isActive: instructionFocused)
            Text("\(draft.instruction.count) / 280")
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .monospacedDigit()
            Text("Des idées")
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .padding(.top, 10)
            ForEach(CoachCheckInReadout.ideas, id: \.text) { idea in
                choice(idea.text, emoji: idea.emoji, detail: nil, isOn: draft.instruction == idea.text) {
                    draft.instruction = idea.text
                }
            }
        }
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { day in
                    dayChip(day)
                }
            }
            Text(CoachCheckInReadout.days(draft.weekdays.sorted()))
                .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                .foregroundStyle(SharpitColor.slate)
        }
    }

    private var moment: some View {
        VStack(spacing: 10) {
            choice(String(localized: "Le matin"), emoji: "🌅", detail: String(localized: "Après ta synchronisation du matin"), isOn: draft.moment == .morning) {
                draft.moment = .morning
            }
            choice(String(localized: "À midi"), emoji: "☀️", detail: String(localized: "Après celle de midi"), isOn: draft.moment == .midday) {
                draft.moment = .midday
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The point as its line will read in the memory: the page's one touch of the coach's hue.
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SharpitColor.pillarCoach)
                    .frame(width: 34, height: 34)
                    .background(SharpitColor.pillarCoach.opacity(0.14), in: RoundedRectangle(cornerRadius: SharpitRadius.tile, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(draft.instruction.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(CoachCheckInReadout.when(draft))
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cliniqueCard()
            choice(String(localized: "Chaque semaine"), emoji: "🔁", detail: nil, isOn: !draft.once) { draft.once = false }
            choice(String(localized: "Une seule fois"), emoji: "☝️", detail: nil, isOn: draft.once) { draft.once = true }
        }
    }

    /// A bordered line to pick: lined in ink once chosen, as a sport's tile is — never a fill.
    /// Its emoji sits on a quiet neutral tile: the emoji is the colour, nothing tints around it.
    private func choice(_ title: String, emoji: String, detail: String?, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
            Text(emoji)
                .font(.system(size: 18))
                .frame(width: 36, height: 36)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: SharpitRadius.tile, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SharpitTypography.system(size: 16, weight: detail == nil ? .regular : .semibold, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                    .multilineTextAlignment(.leading)
                if let detail {
                    Text(detail)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(SharpitColor.card, in: RoundedRectangle(cornerRadius: SharpitTokens.cardShapeRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SharpitTokens.cardShapeRadius, style: .continuous)
                    .strokeBorder(isOn ? SharpitColor.foreground : SharpitColor.divider, lineWidth: isOn ? 1.5 : 1)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
