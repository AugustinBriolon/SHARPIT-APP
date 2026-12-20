import AuthenticationServices
import StoreKit
import SwiftUI
import UIKit

// MARK: - Identity

/// Who the athlete is: the first name the app greets them by, the sex and the age the coach sets
/// paces and recovery from. All three are required (`OnboardingIdentityDraft.missingWho`).
struct OnboardingIdentityStep: View {
    @Binding var draft: OnboardingIdentityDraft

    private static let birthDates: ClosedRange<Date> = {
        let calendar = Calendar.current
        let earliest = calendar.date(byAdding: .year, value: -100, to: .now) ?? .distantPast
        let latest = calendar.date(byAdding: .year, value: -12, to: .now) ?? .now
        return earliest...latest
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
            SharpitFormField(String(localized: "Prénom"), placeholder: String(localized: "Ton prénom"), text: $draft.firstName)
                .textContentType(.givenName)

            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                SharpitFieldLabel(String(localized: "Sexe"))
                SharpitSegmentedChoice(options: AthleteSex.allCases, label: \.label, selection: $draft.sex)
            }

            SharpitDateField(
                title: String(localized: "Date de naissance"),
                date: $draft.birthDate,
                range: Self.birthDates,
                resting: Calendar.current.date(byAdding: .year, value: -30, to: .now) ?? .now,
                caption: { birth in
                    let years = Calendar.current.dateComponents([.year], from: birth, to: .now).year ?? 0
                    return "\(years) ans"
                }
            )
        }
    }
}

/// The height on its tape measure, the weight on its wheel, either typed where it is read (a
/// tap on the figure). The height is owed; the weight may be left for a scale to give.
struct OnboardingMeasuresStep: View {
    @Binding var draft: OnboardingIdentityDraft

    private static let heights = 120...220
    private static let weights = 35...200

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xl) {
            measure(String(localized: "Taille")) {
                SharpitRulerPicker(value: $draft.heightCm, range: Self.heights, unit: "cm", resting: 170)
            }
            measure(String(localized: "Poids")) {
                SharpitWheelPicker(value: $draft.weightKg, range: Self.weights, unit: "kg", resting: 70)
            }
        }
        .padding(.top, SharpitSpacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(.rect)
        // A tap beside the rulers puts the number pad away: it has no return key.
        .onTapGesture {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }

    private func measure(_ title: String, @ViewBuilder ruler: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitFieldLabel(title)
            ruler()
        }
    }
}

// MARK: - Shared controls

/// One choice of a few: picked, it fills. No symbol animation and no haptic — a choice is seen by
/// its fill, nothing more.
struct OnboardingChoiceChip: View {
    let title: String
    var symbol: String?
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button {
            onSelect()
        } label: {
            HStack(spacing: SharpitSpacing.xs) {
                if let symbol {
                    Image(sharpitSymbol: symbol)
                        .symbolVariant(isSelected ? .fill : .none)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSelected ? SharpitColor.primaryForeground : SharpitColor.slate)
                        .frame(width: 22)
                }
                Text(title)
                    .font(SharpitTypography.meta.weight(.semibold))
                    .foregroundStyle(isSelected ? SharpitColor.primaryForeground : SharpitColor.foreground)
                    // A third of a 375 pt screen cannot hold « Tendon d'Achille » on one line.
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.85)
                if symbol != nil { Spacer(minLength: 0) }
            }
            .padding(.horizontal, SharpitSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget)
            .background(
                RoundedRectangle(cornerRadius: SharpitRadius.small, style: .continuous)
                    .fill(isSelected ? SharpitColor.primary : SharpitColor.tile)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A row ticked by its fill. Its glyph sits on a tile in the hue of what the row names: quiet
/// until chosen, then the tile fills and the row takes a breath of the hue (the mock-up's rows,
/// the athlete's call, 2026-12-13). The title stays ink.
struct MotivationRow: View {
    let symbol: String
    let title: String
    let detail: String
    let isSelected: Bool
    /// Ink when the row names no pillar (the coaching itself).
    var hue: Color = SharpitColor.foreground
    let onToggle: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SharpitTokens.cardShapeRadius, style: .continuous)
        return Button(action: onToggle) {
            HStack(spacing: SharpitSpacing.md) {
                Image(sharpitSymbol: symbol)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(isSelected ? SharpitColor.card : hue)
                    .frame(width: 44, height: 44)
                    .background(isSelected ? hue : SharpitColor.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(SharpitTypography.cardTitle)
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: SharpitSpacing.xs)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(isSelected ? SharpitColor.primary : SharpitColor.slate.opacity(0.45))
                    .accessibilityHidden(true)
            }
            .padding(SharpitSpacing.md)
            .background(isSelected ? hue.opacity(0.08) : Color.clear, in: shape)
            // The sports' tiles' own shape: the sheet's white, an ink line once chosen.
            .overlay(shape.strokeBorder(isSelected ? SharpitColor.primary : SharpitColor.outline, lineWidth: isSelected ? 1.5 : 1))
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Sports

/// Endurance first, complements after — the same tiles as Paramètres › Matériel.
struct OnboardingSportsStep: View {
    let store: OnboardingStore

    var body: some View {
        SportChoiceGroups(selected: Set(store.sports), isCompact: true) { store.toggleSport($0) }
    }
}

// MARK: - Practice

/// Where the athlete is in each endurance sport, said back as one sentence per sport —
/// « Depuis 1 à 3 ans, 3 fois par semaine, et je tiens 45 min sans marcher » — each part a word
/// to touch; the one staircase docked over « Continuer » sets the word touched
/// (`OnboardingPracticeDock`, `docs/adr/0084`, the athlete's mock-up A, 2026-12-20).
struct OnboardingPracticeStep: View {
    let store: OnboardingStore

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(store.practiceSports, id: \.self) { sport in
                OnboardingPracticeSentence(
                    sport: sport,
                    answer: store.practice[sport] ?? OnboardingPractice(),
                    focus: store.practiceFocus,
                    onFocus: { field in
                        SharpitMotion.run(SharpitMotion.selection) {
                            store.practiceFocus = PracticeFocus(sport: sport, field: field)
                        }
                    }
                )
            }
        }
        .padding(.top, 2)
        .onAppear { store.focusFirstPracticeWord() }
    }
}

/// The sport's tile and name, then its sentence: three words to touch, joined by its commas.
private struct OnboardingPracticeSentence: View {
    let sport: String
    let answer: OnboardingPractice
    let focus: PracticeFocus?
    let onFocus: (PracticeField) -> Void

    private var type: V1ActivityType { V1ActivityType(rawValue: sport.uppercased()) ?? .other }
    private var hue: Color { SharpitSportTone.hue(for: type) }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(sharpitSymbol: type.symbolName)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(hue)
                .frame(width: 36, height: 36)
                .background(hue.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(type.label.uppercased())
                    .font(SharpitTypography.system(size: 12, weight: .semibold, relativeTo: .caption))
                    .tracking(0.3)
                    .foregroundStyle(SharpitColor.slate)
                    .accessibilityAddTraits(.isHeader)
                SharpitFlowLayout(spacing: 4) {
                    word(.span, then: ",")
                    // « et » ends the line it opens, never alone on one.
                    word(.week, then: String(localized: ", et"))
                    word(.length, then: ".")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static let sentenceFont = SharpitTypography.system(size: 19, weight: .regular, relativeTo: .title3)

    /// A word of the sentence and the punctuation after it, held together on one baseline.
    private func word(_ field: PracticeField, then punctuation: String) -> some View {
        let answered = answer.isAnswered(field, sport: sport)
        let active = focus == PracticeFocus(sport: sport, field: field)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            Button { onFocus(field) } label: {
                Text(answer.words(field, sport: sport))
                    .font(SharpitTypography.system(size: 19, weight: answered || active ? .semibold : .regular, relativeTo: .title3))
                    .foregroundStyle(active ? SharpitColor.primaryForeground : answered ? SharpitColor.foreground : SharpitColor.slate)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                        if active {
                            shape.fill(SharpitColor.primary)
                        } else if answered {
                            shape.fill(hue.opacity(0.12))
                        } else {
                            shape.strokeBorder(SharpitColor.outline, lineWidth: 1.5)
                        }
                    }
                    .contentShape(.rect)
            }
            .buttonStyle(.sharpitPressable)
            .accessibilityLabel(PracticeQuestionTitle.of(field, sport: sport))
            .accessibilityValue(answered ? answer.words(field, sport: sport) : String(localized: "Sans réponse"))
            .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            Text(punctuation)
                .font(Self.sentenceFont)
                .foregroundStyle(SharpitColor.foreground)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 3)
    }
}

/// The question a word answers, with its sport: what VoiceOver reads on the word.
private enum PracticeQuestionTitle {
    static func of(_ field: PracticeField, sport: String) -> String {
        let name = (V1ActivityType(rawValue: sport.uppercased()) ?? .other).label
        return "\(OnboardingPractice.question(field, sport: sport)), \(name)"
    }
}

/// The one staircase of « Où tu en es », docked over « Continuer »: its title is the question of
/// the word touched, its sport opposite; a bar per answer, a word under each, slid across with
/// a notch per step. The finger lifted, the page moves to the next word left to answer.
struct OnboardingPracticeDock: View {
    let store: OnboardingStore

    var body: some View {
        if let focus = store.practiceFocus {
            let answer = store.practice[focus.sport] ?? OnboardingPractice()
            let options = OnboardingPractice.options(focus.field, sport: focus.sport)
            let type = V1ActivityType(rawValue: focus.sport.uppercased()) ?? .other
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(OnboardingPractice.question(focus.field, sport: focus.sport))
                        .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.foreground)
                    Spacer(minLength: 0)
                    Text(type.label)
                        .font(SharpitTypography.system(size: 13, weight: .regular, relativeTo: .caption))
                        .foregroundStyle(SharpitColor.slate)
                }
                OnboardingPracticeStairs(
                    options: options,
                    selection: answer.index(of: focus.field, sport: focus.sport),
                    hue: SharpitSportTone.hue(for: type),
                    onPick: { store.pickPractice($0) },
                    onRelease: {
                        SharpitMotion.run(SharpitMotion.selection) { store.advancePracticeFocus() }
                    }
                )
                .id(focus.field == .length ? focus.sport : "\(focus.field)")
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, SharpitSpacing.md)
            .overlay(alignment: .top) { CliniqueDivider() }
            .background(SharpitColor.card)
            .accessibilityElement(children: .contain)
        }
    }
}

/// Bars rising left to right, lit up to the answer in the sport's hue, the answer itself in ink,
/// a short word under each; the whole row takes the finger.
private struct OnboardingPracticeStairs: View {
    let options: [String]
    let selection: Int?
    let hue: Color
    let onPick: (Int) -> Void
    let onRelease: () -> Void

    private let barHeight: CGFloat = 60

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(options.enumerated()), id: \.offset) { index, label in
                    step(index: index, label: label)
                }
            }
            .frame(width: geo.size.width, height: barHeight + 34, alignment: .bottom)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        pick(CliniqueScaleReadout.step(at: drag.location.x, width: geo.size.width, count: options.count))
                    }
                    .onEnded { _ in onRelease() }
            )
        }
        .frame(height: barHeight + 34)
        .animation(SharpitMotion.gated(.spring(duration: 0.3, bounce: 0)), value: selection)
        .onAppear { SharpitHaptics.prepare() }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(selection.map { options[$0] } ?? String(localized: "Sans réponse"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: pick(min((selection ?? -1) + 1, options.count - 1))
            case .decrement: pick(max((selection ?? 1) - 1, 0))
            @unknown default: break
            }
        }
    }

    private func step(index: Int, label: String) -> some View {
        let chosen = index == selection
        let height = CliniqueScaleReadout.barHeight(index: index, count: options.count, maxHeight: barHeight, lowest: 0.23)
        return VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(fill(index))
                .frame(height: height)
            Text(label)
                .font(SharpitTypography.system(size: 11, weight: chosen ? .semibold : .regular, relativeTo: .caption2))
                .foregroundStyle(chosen ? SharpitColor.foreground : SharpitColor.slate)
                .multilineTextAlignment(.center)
                .lineLimit(label.contains("\n") ? 2 : 1)
                .minimumScaleFactor(0.7)
                .frame(height: 28, alignment: .top)
        }
        .frame(maxWidth: .infinity)
    }

    private func fill(_ index: Int) -> Color {
        guard let selection, index <= selection else { return SharpitColor.divider }
        return index == selection ? SharpitColor.foreground : hue
    }

    private func pick(_ index: Int) {
        guard options.indices.contains(index), index != selection else { return }
        SharpitHaptics.play(.notch(major: false))
        onPick(index)
    }
}

// MARK: - Week

/// How many sessions a week, and the days the athlete likes best. The count is nudged by − and +
/// around a flame that grows and warms with it; the days are preferences of their own, so the
/// count may pass them or stay under, and the note says what the coach then does
/// (the mock-up's page, the athlete's call, 2026-12-13).
struct OnboardingWeekStep: View {
    let store: OnboardingStore

    private let days = V1TrainingAvailability.weekdaysMondayFirst

    private var picked: [Int] { store.availability.availableWeekdays }
    private var sessions: Int { max(store.sessionsPerWeek, 1) }

    @State private var isShown = false
    @State private var rowWidth: CGFloat = 0
    /// While a finger runs along the days: what it paints (on or off) and the last day it crossed.
    @State private var paint: (isOn: Bool, last: Int)?

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xl) {
            VStack(spacing: SharpitSpacing.xs) {
                OnboardingWeekFlame(sessions: sessions)
                // The steppers flank the figure they change.
                HStack(alignment: .center, spacing: SharpitSpacing.lg) {
                    SharpitStepButton(symbol: "minus", label: String(localized: "Une séance de moins")) {
                        store.setSessionsPerWeek(sessions - 1)
                    }
                    .disabled(sessions <= 1)
                    .opacity(sessions <= 1 ? 0.35 : 1)
                    Text("\(sessions)")
                        .font(SharpitTypography.heroScore)
                        .tracking(SharpitTypography.heroScoreTracking)
                        .foregroundStyle(SharpitColor.foreground)
                        .contentTransition(.numericText(value: Double(sessions)))
                        .frame(minWidth: 64)
                    SharpitStepButton(symbol: "plus", label: String(localized: "Une séance de plus")) {
                        store.setSessionsPerWeek(sessions + 1)
                    }
                    .disabled(sessions >= 7)
                    .opacity(sessions >= 7 ? 0.35 : 1)
                }
                .staged(isShown, index: 1)
                Text(sessions == 1 ? String(localized: "séance par semaine") : String(localized: "séances par semaine"))
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.slate)
                    .staged(isShown, index: 1)
                Text(OnboardingWeekLevel.label(sessions: sessions))
                    .font(SharpitTypography.meta.weight(.semibold))
                    .foregroundStyle(SharpitColor.foreground)
                    .contentTransition(.interpolate)
                    .padding(.horizontal, SharpitSpacing.sm)
                    .frame(minHeight: 28)
                    .background(OnboardingWeekFlame.hue(sessions: sessions).opacity(0.2), in: Capsule())
                    .staged(isShown, index: 2)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)

            VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                HStack(alignment: .firstTextBaseline) {
                    SharpitFieldLabel(String(localized: "Tes jours préférés"))
                    Spacer(minLength: SharpitSpacing.xs)
                    Text(days.filter(picked.contains).map { OnboardingWeekday.shortLabels[$0] }.joined(separator: " · "))
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentTransition(.interpolate)
                }
                dayRow
            }
            .staged(isShown, index: 3)
        }
        .animation(SharpitMotion.selection, value: store.availability)
        .onAppear {
            store.proposeWeekIfNeeded()
            isShown = true
        }
    }

    /// The week as seven discs: a tap turns a day, a finger run along the row paints the days it
    /// crosses, a notch under it for each.
    private var dayRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                dayKey(day, index: index)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard rowWidth > 0 else { return }
                    let index = min(max(Int(value.location.x / (rowWidth / CGFloat(days.count))), 0), days.count - 1)
                    guard paint?.last != index else { return }
                    let day = days[index]
                    let isOn = paint?.isOn ?? !picked.contains(day)
                    if paint != nil { SharpitHaptics.play(.notch(major: false)) } else { SharpitHaptics.prepare() }
                    paint = (isOn, index)
                    guard picked.contains(day) != isOn else { return }
                    SharpitMotion.run(SharpitMotion.gated(.spring(response: 0.28, dampingFraction: 0.72))) { store.toggleWeekday(day) }
                }
                .onEnded { _ in paint = nil }
        )
    }

    /// A day as a disc with its initial: lime once preferred, ink on it in both appearances.
    private func dayKey(_ day: Int, index: Int) -> some View {
        let isOn = picked.contains(day)
        return Text(OnboardingWeekday.shortLabels[day].prefix(1))
            .font(SharpitTypography.bodyEmphasis)
            .foregroundStyle(isOn ? Color.black : SharpitColor.slate)
            .frame(width: 40, height: 40)
            .background(isOn ? SharpitColor.highlight : SharpitColor.tile, in: Circle())
            .scaleEffect(isOn ? 1 : 0.92)
            .frame(maxWidth: .infinity, minHeight: SharpitSpacing.minimumTouchTarget)
            .staged(isShown, index: 4 + index, step: 0.03)
            .accessibilityElement()
            .accessibilityLabel(OnboardingWeekday.label(day))
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { store.toggleWeekday(day) }
    }
}

private extension View {
    /// A piece of the week page arriving in its turn: it rises a little out of a blur, once.
    /// Kept to this page, seen once, where the app's plain arrival read flat (the athlete's call,
    /// 2026-12-13); near-instant under Reduce Motion.
    func staged(_ isShown: Bool, index: Int, step: Double = 0.07) -> some View {
        opacity(isShown ? 1 : 0)
            .offset(y: isShown || SharpitMotion.reduceMotion ? 0 : 12)
            .blur(radius: isShown || SharpitMotion.reduceMotion ? 0 : 4)
            .animation(SharpitMotion.gated(.spring(response: 0.5, dampingFraction: 0.86)).delay(Double(index) * step), value: isShown)
    }
}

/// The week's effort as one flame lit from its foot, no halo: taller and hotter with each session. It catches when the page opens, leaps on a session added and ducks on one taken
/// away, and sways on its own — still under Reduce Motion and Low Power Mode.
struct OnboardingWeekFlame: View {
    let sessions: Int

    /// Yellow to red, one step a session.
    static func hue(sessions: Int) -> Color {
        let ramp: [Color] = [
            Color(red: 1.00, green: 0.83, blue: 0.23), Color(red: 1.00, green: 0.76, blue: 0.20),
            Color(red: 1.00, green: 0.65, blue: 0.17), Color(red: 1.00, green: 0.54, blue: 0.12),
            Color(red: 0.98, green: 0.39, blue: 0.08), Color(red: 0.94, green: 0.27, blue: 0.06),
            Color(red: 0.88, green: 0.15, blue: 0.04),
        ]
        return ramp[min(max(sessions, 1), ramp.count) - 1]
    }

    /// 0.585 at one session, 1.095 at seven: the mock-up's own growth.
    static func scale(sessions: Int) -> CGFloat { 0.5 + CGFloat(min(max(sessions, 1), 7)) * 0.085 }

    @State private var isLit = false
    @State private var leap = 0
    @State private var grew = true

    var body: some View {
        let calm = SharpitMotion.isCalm
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: calm)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            // Two slow waves of fixed pace: only their reach grows with the count, so a change
            // of count never jumps the sway.
            fire(sway: calm ? 0 : sin(time * 3.1) * 0.6 + sin(time * 7.3) * 0.4)
        }
        .frame(width: 170, height: 180, alignment: .bottom)
        .scaleEffect(isLit ? 1 : 0.4, anchor: .bottom)
        .opacity(isLit ? 1 : 0)
        .blur(radius: isLit ? 0 : 6)
        .animation(SharpitMotion.gated(.spring(response: 0.45, dampingFraction: 0.7)), value: sessions)
        .onAppear {
            withAnimation(SharpitMotion.gated(.spring(response: 0.55, dampingFraction: 0.68))) { isLit = true }
        }
        .onChange(of: sessions) { old, new in
            guard !calm else { return }
            grew = new > old
            leap += 1
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Intensité : \(OnboardingWeekLevel.label(sessions: sessions))"))
    }

    private func fire(sway: Double) -> some View {
        let hue = Self.hue(sessions: sessions)
        let heat = CGFloat(min(max(sessions, 1), 7)) / 7
        let reach = CGFloat(sway) * (0.5 + heat)
        return ZStack(alignment: .bottom) {
            flame(hue: hue, height: 150, heat: heat)
                .scaleEffect(x: 1 - reach * 0.03, y: 1 + reach * 0.045, anchor: .bottom)
                .rotationEffect(.degrees(Double(reach) * 2), anchor: .bottom)
                .scaleEffect(Self.scale(sessions: sessions), anchor: .bottom)
                .keyframeAnimator(initialValue: CGFloat(1), trigger: leap) { view, stretch in
                    view.scaleEffect(x: 2 - stretch, y: stretch, anchor: .bottom)
                } keyframes: { _ in
                    SpringKeyframe(grew ? 1.16 : 0.88, duration: 0.14, spring: .snappy)
                    SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                }
        }
    }

    /// One flame, hot at its foot. SF Symbols' `flame.fill` carries a second flame cut out of
    /// its heart, which read as a flame in a flame (the athlete's remark, 2026-12-13): the
    /// cut-out is filled, and the whole takes one gradient.
    /// The heat is a soft light at its foot, taller with the week — never a second shape.
    private func flame(hue: Color, height: CGFloat, heat: CGFloat = 0) -> some View {
        let pale = Color(red: 1, green: 0.9, blue: 0.5)
        return LinearGradient(
            stops: [.init(color: hue, location: 0), .init(color: hue, location: 0.5 - heat * 0.2), .init(color: pale, location: 1)],
            startPoint: .top,
            endPoint: .bottom
        )
            .frame(width: height * 0.82, height: height)
            .overlay(alignment: .bottom) {
                Ellipse()
                    .fill(Color(red: 1, green: 0.97, blue: 0.78))
                    .frame(width: height * 0.46, height: height * (0.3 + heat * 0.3))
                    .blur(radius: height * 0.11)
                    .offset(y: height * 0.06)
                    .opacity(heat == 0 ? 0 : 0.9)
            }
            .mask {
                ZStack(alignment: .bottom) {
                    Image(systemName: "flame.fill")
                        .resizable()
                        .scaledToFit()
                    Ellipse()
                        .frame(width: height * 0.38, height: height * 0.5)
                        .padding(.bottom, height * 0.05)
                }
            }
    }
}

// MARK: - Goal

/// What the athlete trains for: a race, a figure to reach, or simply keeping fit. Nothing is
/// chosen for them and the page has no button: one tap shows the choice, then moves on to what
/// that choice needs (the athlete's call, 2026-12-13).
struct OnboardingGoalStep: View {
    let store: OnboardingStore

    var body: some View {
        VStack(spacing: SharpitSpacing.sm) {
            ForEach(offeredKinds) { kind in
                MotivationRow(
                    symbol: kind.symbolName,
                    title: kind.label,
                    detail: kind.detail,
                    isSelected: store.chosenGoal == kind,
                    hue: kind.pillar.color
                ) {
                    choose(kind)
                }
            }
        }
    }

    /// Strength alone has no race: a palier or keeping fit.
    private var offeredKinds: [OnboardingIntentionKind] {
        store.isStrengthOnly ? [.metric, .habit] : OnboardingIntentionKind.allCases
    }

    /// The choice is seen for a beat before the page leaves.
    private func choose(_ kind: OnboardingIntentionKind) {
        guard store.chosenGoal == nil else { return }
        SharpitMotion.run(SharpitMotion.selection) { store.chooseGoal(kind) }
        Task {
            try? await Task.sleep(for: .milliseconds(260))
            await store.advance(from: .goal)
        }
    }
}

/// One answer among a few, as a capsule that keeps its own width: an ink line once chosen.
struct OnboardingPickChip: View {
    let title: String
    var symbol: String?
    var hue: Color = SharpitColor.slate
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button {
            SharpitMotion.run(SharpitMotion.selection, onSelect)
        } label: {
            HStack(spacing: SharpitSpacing.xs) {
                if let symbol {
                    Image(sharpitSymbol: symbol)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(hue)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(SharpitTypography.meta.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1)
            }
            .padding(.horizontal, SharpitSpacing.md)
            .frame(minHeight: SharpitSpacing.minimumTouchTarget)
            .background(isSelected ? hue.opacity(0.08) : SharpitColor.card, in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? SharpitColor.foreground : SharpitColor.outline, lineWidth: isSelected ? 2 : 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// What the chosen goal needs, with nothing to type: a race is a discipline, a distance and a
/// day; a figure is one of the usual ones and its value on a ruler. A name, a place and an aim
/// are set later, in Objectifs (the athlete's call, 2026-12-13).
struct OnboardingGoalDetailStep: View {
    @Binding var draft: OnboardingIntentionDraft
    /// Practiced sports — filters which race disciplines and which figures are offered.
    var sports: Set<String> = []

    private var disciplines: [RaceDiscipline] { RaceDiscipline.offered(for: sports) }

    private var formats: [RaceFormatEntry] {
        guard let discipline = draft.discipline else { return [] }
        return RaceFormatCatalog.formats(for: discipline)
    }

    private var weeksLeft: Int {
        max(Calendar.current.dateComponents([.weekOfYear], from: .now, to: draft.raceDate).weekOfYear ?? 0, 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
            switch draft.kind {
            case .race: race
            case .metric: metric
            case .habit: EmptyView()
            }
        }
        .animation(SharpitMotion.selection, value: draft)
        .onAppear(perform: seedDisciplineIfNeeded)
    }

    @ViewBuilder
    private var race: some View {
        if disciplines.count > 1 {
            choices(String(localized: "Discipline")) {
                ForEach(disciplines) { discipline in
                    OnboardingPickChip(
                        title: discipline.label,
                        symbol: discipline.symbolName,
                        hue: discipline.hue,
                        isSelected: draft.discipline == discipline
                    ) {
                        select(discipline)
                    }
                }
            }
        }

        // A single catalog entry is chosen with its discipline — nothing to list.
        if formats.count > 1 {
            choices(String(localized: "Distance")) {
                ForEach(formats) { format in
                    OnboardingPickChip(title: format.shortLabel, isSelected: draft.formatKey == format.key) {
                        draft.formatKey = format.key
                    }
                }
            }
        }

        if draft.selectedFormat != nil {
            VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                SharpitDateField(
                    title: String(localized: "Date de la course"),
                    date: Binding(get: { draft.raceDate }, set: { if let date = $0 { draft.raceDate = date } }),
                    range: Calendar.current.startOfDay(for: .now)...Date.now.addingTimeInterval(3 * 365 * 86_400),
                    resting: draft.raceDate
                )
                HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                    Text("\(weeksLeft)")
                        .font(SharpitTypography.gaugeScore)
                        .tracking(SharpitTypography.gaugeScoreTracking)
                        .foregroundStyle(SharpitColor.foreground)
                        .contentTransition(.numericText(value: Double(weeksLeft)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(weeksLeft == 1 ? String(localized: "semaine de préparation") : String(localized: "semaines de préparation"))
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                        Text(OnboardingIntentionDraft.preparationVerdict(weeks: weeksLeft))
                            .font(SharpitTypography.bodyEmphasis)
                            .foregroundStyle(SharpitColor.foreground)
                    }
                }
                .padding(SharpitSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityElement(children: .combine)
            }
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var metric: some View {
        choices(String(localized: "Ce que tu vises")) {
            ForEach(OnboardingMetricPreset.offered(for: sports)) { preset in
                OnboardingPickChip(title: preset.title, symbol: preset.symbol, isSelected: draft.metricPreset == preset) {
                    draft.choose(preset)
                }
            }
        }

        if let preset = draft.metricPreset {
            SharpitRulerPicker(value: $draft.metricValue, range: preset.range, unit: preset.unit, resting: preset.resting)
                // A ruler per figure: its range and where it rests are the figure's own.
                .id(preset.id)
                .transition(.opacity)
        }
    }

    private func choices(_ title: String, @ViewBuilder chips: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SharpitFieldLabel(title)
            SharpitFlowLayout(spacing: SharpitSpacing.xs) { chips() }
        }
    }

    /// A discipline with one format is answered whole; with several, the distance is asked.
    private func select(_ discipline: RaceDiscipline) {
        guard draft.discipline != discipline else { return }
        draft.discipline = discipline
        let offered = RaceFormatCatalog.formats(for: discipline)
        draft.formatKey = offered.count == 1 ? offered[0].key : ""
    }

    /// The discipline is read from the sports chosen two pages before; the distance is the athlete's to tap.
    private func seedDisciplineIfNeeded() {
        guard draft.kind == .race, draft.discipline == nil, let preferred = RaceDiscipline.preferred(for: sports) else { return }
        select(preferred)
    }
}

private extension RaceDiscipline {
    var symbolName: String {
        switch self {
        case .run, .duathlon: "figure.run"
        case .trail: "mountain.2"
        case .bike: "bicycle"
        case .swim, .swimrun: "figure.pool.swim"
        case .triathlon: SharpitCustomSymbol.triathlon
        }
    }

    /// The hue its sport's tile takes on the sports page.
    var hue: Color {
        switch self {
        case .run, .trail: SharpitColor.pillarNutrition
        case .bike: SharpitColor.pillarRecovery
        case .swim: SharpitColor.pillarSleep
        case .triathlon, .duathlon, .swimrun: SharpitColor.pillarCoach
        }
    }
}

// MARK: - Injuries

/// The body step: the silhouette first — touching a zone opens its questions in a sheet, its
/// side taken from where the finger landed — the zones declared as chips under it, then the
/// health grounds, conditions with no zone, each asked where the athlete is with it
/// (SHARPIT ADR-124).
struct OnboardingInjuriesStep: View {
    let store: OnboardingStore
    @State private var editing: OnboardingInjuryDraft?
    @State private var editingGround: HealthGroundCatalog.Entry?
    @State private var face: SensitiveZoneBody.Face = .front

    private var figure: SensitiveZoneFigure { SensitiveZoneFigure(sex: store.identity.sex) }

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.lg) {
            VStack(spacing: SharpitSpacing.sm) {
                SharpitSegmentedControl(
                    selection: $face,
                    options: [
                        .init(value: .front, label: String(localized: "Face")),
                        .init(value: .back, label: String(localized: "Dos")),
                    ]
                )
                SensitiveZoneBodyMap(
                    face: face,
                    spots: SensitiveZoneBody.spots(on: face, offered: OnboardingInjuryDraft.bodyParts, figure: figure),
                    tint: { spot in isDeclared(spot) ? SharpitColor.statusGoodMark : nil },
                    onTap: open,
                    height: 360,
                    figure: figure
                )
                .frame(maxWidth: .infinity)
                declaredZones
            }

            groundsBlock
        }
        .sheet(item: $editing) { draft in
            OnboardingZoneSheet(
                draft: draft,
                isDeclared: store.injuries.contains { $0.id == draft.id }
            ) { saved in
                store.saveInjury(saved)
            } onRemove: {
                store.removeInjury(draft.bodyPart)
            }
            .sharpitSheet()
        }
        .sheet(item: $editingGround) { entry in
            HealthGroundSheet(
                entry: entry,
                declared: store.healthGrounds.first { $0.key == entry.key }
            ) { saved in
                store.saveHealthGround(saved)
            } onRemove: {
                store.removeHealthGround(entry.key)
            }
            .sharpitSheet()
        }
    }

    /// What was declared, under the silhouette: a chip per zone, which opens it again (its
    /// sheet removes it); one quiet chip while there is none.
    private var declaredZones: some View {
        SharpitFlowLayout(spacing: SharpitSpacing.xs) {
            if store.injuries.isEmpty {
                OnboardingZoneChip(title: String(localized: "Rien à signaler"), symbol: "checkmark.circle", tint: SharpitColor.statusGoodMark)
            } else {
                ForEach(store.injuries) { injury in
                    Button { editing = injury } label: {
                        OnboardingZoneChip(
                            title: injury.title.prefix(1).uppercased() + injury.title.dropFirst(),
                            symbol: (injury.kind ?? .pain).symbolName,
                            tint: ZoneSeverityTint.color(injury.asksForState ? injury.pain : nil)
                        )
                    }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityHint(String(localized: "Ouvre la zone pour la modifier ou la retirer"))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .animation(SharpitMotion.selection, value: store.injuries)
    }

    /// One chip per ground, its glyph on a tile in its own hue: declared, the tile fills and the
    /// stage is read beside the name. A tap opens its question.
    private var groundsBlock: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
            SharpitFieldLabel(String(localized: "Un terrain à ménager ?"))
            SharpitFlowLayout(spacing: SharpitSpacing.xs) {
                ForEach(HealthGroundCatalog.entries(for: store.identity.sex)) { entry in
                    groundChip(entry)
                }
            }
            .animation(SharpitMotion.selection, value: store.healthGrounds)
        }
    }

    private func groundChip(_ entry: HealthGroundCatalog.Entry) -> some View {
        let declared = store.healthGrounds.first { $0.key == entry.key }
        let stage = declared.flatMap { $0.details ?? entry.stage($0.stage)?.label }
        let hue = entry.hue
        return Button {
            editingGround = entry
        } label: {
            HStack(spacing: SharpitSpacing.xs) {
                Image(systemName: entry.symbolName)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(declared == nil ? hue : SharpitColor.card)
                    .frame(width: 28, height: 28)
                    .background(declared == nil ? SharpitColor.tile : hue, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                Text(entry.label)
                    .font(SharpitTypography.meta.weight(declared == nil ? .medium : .semibold))
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1)
                if let stage {
                    Text(stage)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .lineLimit(1)
                        .frame(maxWidth: 140)
                        .fixedSize()
                }
            }
            .padding(.leading, SharpitSpacing.xs)
            .padding(.trailing, SharpitSpacing.sm + 2)
            .frame(minHeight: SharpitSpacing.minimumTouchTarget)
            .background(declared == nil ? SharpitColor.card : hue.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(declared == nil ? SharpitColor.outline : SharpitColor.foreground, lineWidth: declared == nil ? 1 : 2))
            .contentShape(Capsule())
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityValue(stage ?? "")
        .accessibilityAddTraits(declared == nil ? .isButton : [.isButton, .isSelected])
    }

    private func isDeclared(_ spot: SensitiveZoneBody.Spot) -> Bool {
        guard let injury = store.injuries.first(where: { $0.bodyPart == spot.part }) else { return false }
        return SensitiveZoneBody.isSelected(spot, part: injury.bodyPart, side: injury.side?.rawValue ?? "NA")
    }

    /// A new zone starts on the side touched; a declared one touched on its other side opens as
    /// both — the sheet never asks the side.
    private func open(_ spot: SensitiveZoneBody.Spot) {
        let touched = OnboardingInjuryDraft.Side(rawValue: spot.side.rawValue)
        guard var declared = store.injuries.first(where: { $0.bodyPart == spot.part }) else {
            editing = OnboardingInjuryDraft(bodyPart: spot.part, side: touched)
            return
        }
        declared.side = OnboardingInjuryDraft.sideAfterTouch(declared: declared.side, touched: touched)
        editing = declared
    }
}

private extension HealthGroundCatalog.Entry {
    /// The hue of the ground's tile: the pillar it touches, so the chips are told apart at a glance.
    var hue: Color {
        switch key {
        case "asthma": SharpitColor.pillarSleep
        case "diabetes", "osteoarthritis": SharpitColor.pillarNutrition
        case "menstrual_cycle", "cardiovascular": SharpitColor.pillarCoach
        case "pregnancy", "postpartum", "osteoporosis": SharpitColor.pillarRecovery
        default: SharpitColor.slate
        }
    }
}

/// A declared zone under the silhouette: its glyph in the severity's hue, its name in ink.
private struct OnboardingZoneChip: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: SharpitSpacing.xs) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(title)
                .font(SharpitTypography.meta.weight(.semibold))
                .foregroundStyle(SharpitColor.foreground)
                .lineLimit(1)
        }
        .padding(.horizontal, SharpitSpacing.sm)
        .frame(minHeight: 36)
        .overlay(Capsule().strokeBorder(SharpitColor.outline, lineWidth: 1))
        .padding(.vertical, (SharpitSpacing.minimumTouchTarget - 36) / 2)
        .contentShape(.rect)
    }
}

// MARK: - Privacy

/// The consents, the last thing asked before the account. Two decisions as cards — health, which
/// SharpIt cannot work without, and the AI coach, optional — each with its switch; the two
/// documents are accepted by the page's button, named and readable above it.
struct OnboardingPrivacyStep: View {
    @Binding var consents: OnboardingConsents
    @State private var openDocument: LegalDocument?
    @Environment(\.noteKindSuggester) private var suggester

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            OnboardingConsentCard(
                isOn: $consents.health,
                symbol: "heart",
                hue: SharpitColor.pillarSleep,
                title: String(localized: "Mes données de santé"),
                detail: String(localized: "Sommeil, récupération, fatigue : sans elles, le coach ne peut rien décider."),
                tag: String(localized: "Nécessaire")
            )
            OnboardingConsentCard(
                isOn: $consents.ai,
                symbol: "bolt",
                hue: SharpitColor.pillarCoach,
                title: String(localized: "Le coach IA"),
                detail: String(localized: "Rédige tes séances, tes bilans et ta première semaine."),
                tag: String(localized: "Recommandé")
            )
            if consents.onDeviceSuggestions != nil {
                OnboardingConsentCard(
                    isOn: Binding(get: { consents.onDeviceSuggestions ?? false }, set: { consents.onDeviceSuggestions = $0 }),
                    symbol: "apple.intelligence",
                    hue: SharpitColor.slate,
                    title: OnDeviceSuggestionsCopy.title,
                    detail: OnDeviceSuggestionsCopy.detail,
                    tag: String(localized: "Optionnel")
                )
            } else if let pending = OnDeviceSuggestionsCopy.pending(suggester.modelState) {
                Label(pending, systemImage: "apple.intelligence")
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }

            (Text("Jamais vendues, jamais de pub. ").foregroundStyle(SharpitColor.foreground).fontWeight(.semibold)
                + Text("Tes données servent ton entraînement, et tu les supprimes avec ton compte dans Paramètres."))
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
                .padding(SharpitSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            // The two documents are accepted by the page's button, which says so.
            VStack(alignment: .leading, spacing: 0) {
                Text("En continuant, tu acceptes :")
                    .foregroundStyle(SharpitColor.slate)
                ForEach(LegalDocument.allCases) { document in
                    Button { openDocument = document } label: { Text(document.title).underline() }
                        .frame(minHeight: SharpitSpacing.minimumTouchTarget)
                }
            }
            .font(SharpitTypography.meta)
            .foregroundStyle(SharpitColor.foreground)

            Text(PrivacyCopy.healthDisclaimer)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .fixedSize(horizontal: false, vertical: true)
        }
        // Offered only where the model runs: elsewhere the line would promise nothing.
        .onAppear {
            if consents.onDeviceSuggestions == nil, suggester.isAvailable { consents.onDeviceSuggestions = false }
        }
        .sheet(item: $openDocument) { document in
            LegalDocumentSheet(document: document)
        }
    }
}

/// One consent as a card: its glyph on a tile in its hue, what it allows, whether it is needed,
/// and the system's switch. Given, the card takes an ink line and a breath of the hue.
private struct OnboardingConsentCard: View {
    @Binding var isOn: Bool
    let symbol: String
    let hue: Color
    let title: String
    let detail: String
    let tag: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SharpitTokens.cardShapeRadius, style: .continuous)
        Toggle(isOn: $isOn) {
            HStack(alignment: .top, spacing: SharpitSpacing.md) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(isOn ? SharpitColor.card : hue)
                    .frame(width: 44, height: 44)
                    .background(isOn ? hue : SharpitColor.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(SharpitTypography.cardTitle)
                        .foregroundStyle(SharpitColor.foreground)
                    Text(detail)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(tag)
                        .font(SharpitTypography.label.weight(.semibold))
                        .foregroundStyle(SharpitColor.foreground)
                        .padding(.horizontal, SharpitSpacing.xs)
                        .frame(minHeight: 22)
                        .background(hue.opacity(0.14), in: Capsule())
                        .padding(.top, 2)
                }
            }
        }
        .padding(SharpitSpacing.md)
        .background(isOn ? hue.opacity(0.08) : Color.clear, in: shape)
        .overlay(shape.strokeBorder(isOn ? SharpitColor.primary : SharpitColor.outline, lineWidth: isOn ? 1.5 : 1))
        .animation(SharpitMotion.selection, value: isOn)
    }
}

// MARK: - Account

// MARK: - First week

/// The week the coach planned while the athlete linked their sources.
/// For free athletes, details are locked and a subscription screen is proposed.
struct OnboardingFirstWeekStep: View {
    let store: OnboardingStore
    @State private var opened: V1GeneratedSession?

    var body: some View {
        switch store.firstWeek {
        case .idle, .generating:
            generating
        case .ready(let summary, let sessions):
            ready(summary: summary, sessions: sessions)
        case .unavailable:
            note(
                symbol: "calendar.badge.exclamationmark",
                title: String(localized: "Pas de semaine sans le coach IA"),
                detail: String(localized: "Active-le dans Paramètres › Confidentialité, puis demande ta semaine depuis le Plan.")
            )
        case .failed(let message):
            VStack(alignment: .leading, spacing: SharpitSpacing.md) {
                note(symbol: "exclamationmark.triangle", title: String(localized: "Semaine non prête"), detail: message)
                Button("Réessayer") { store.startFirstWeek() }
                    .buttonStyle(CliniqueButtonStyle(kind: .outline))
            }
        }
    }

    private var generating: some View {
        OnboardingWeekReading(startedAt: store.firstWeekStartedAt)
    }

    /// The week: the coach's sentence, cut at two lines, then one line a session under its
    /// sport's tile, the key one named (`docs/adr/0063`, `0064`).
    private func ready(summary: String, sessions: [V1GeneratedSession]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !summary.isEmpty {
                Text(summary)
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(2)
                    .padding(.bottom, SharpitSpacing.sm)
            }

            ForEach(Array(sessions.enumerated()), id: \.offset) { _, session in
                CliniqueDivider()
                Button { opened = session } label: { OnboardingWeekRow(session: session) }
                    .buttonStyle(.sharpitPressable)
                    .accessibilityHint("Ouvre le détail de la séance")
            }

            ForEach(Array(store.firstWeekSetAside.enumerated()), id: \.offset) { _, entry in
                CliniqueDivider()
                GeneratedSessionRow(
                    session: entry.session,
                    day: GeneratedWeekReadout.overline(entry.session, rank: 0),
                    isKept: false,
                    note: entry.reason ?? String(localized: "Écartée par le contrôle de sécurité."),
                    canToggle: false
                )
            }
        }
        .sheet(item: $opened) { session in
            // A drawer closes by a swipe: a grabber, no « Fermer », no bar title.
            ProposedSessionPage(session: session, showsTitle: false)
                .presentationDragIndicator(.visible)
                .sharpitSheet()
        }
    }

    private func note(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: SharpitSpacing.md) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(SharpitColor.slate)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(SharpitTypography.cardTitle)
                    .foregroundStyle(SharpitColor.foreground)
                Text(detail)
                    .font(SharpitTypography.body)
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(SharpitSpacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sharpitSurface(.panel)
    }
}

/// The wait for the first week: what the coach reads, ticked one after the other, the writing
/// still turning until the week is there (`docs/adr/0063`).
private struct OnboardingWeekReading: View {
    static let steps = [
        String(localized: "Ton objectif"),
        String(localized: "Ta semaine type"),
        String(localized: "Ton corps"),
        String(localized: "Séances écrites et vérifiées"),
    ]

    /// When the coach was asked: a page come back to resumes on the line reached, never from the top.
    var startedAt: Date?
    private static let pace = 0.62

    /// The line being read; the last one holds until the week replaces this view.
    @State private var current = 0

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xxs) {
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                line(step, isDone: index < current, isNow: index == current)
            }
        }
        .animation(SharpitMotion.fade, value: current)
        .task {
            if let startedAt {
                current = min(Self.steps.count - 1, max(0, Int(Date.now.timeIntervalSince(startedAt) / Self.pace)))
            }
            while current < Self.steps.count - 1 {
                try? await Task.sleep(for: .seconds(Self.pace))
                guard !Task.isCancelled else { return }
                current += 1
            }
        }
    }

    private func line(_ title: String, isDone: Bool, isNow: Bool) -> some View {
        HStack(spacing: SharpitSpacing.sm) {
            ZStack {
                if isDone {
                    // The ink button's pair: it turns with the appearance, a fixed lime did not.
                    Circle().fill(SharpitColor.primary)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(SharpitColor.primaryForeground)
                } else if isNow {
                    ProgressView().controlSize(.small)
                } else {
                    Circle().strokeBorder(SharpitColor.outline, lineWidth: 2)
                }
            }
            .frame(width: 26, height: 26)
            Text(title)
                .font(isDone ? SharpitTypography.bodyEmphasis : SharpitTypography.body)
                .foregroundStyle(isDone || isNow ? SharpitColor.foreground : SharpitColor.slate)
        }
        .frame(minHeight: SharpitSpacing.minimumTouchTarget)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isDone ? Text("Fait") : isNow ? Text("En cours") : Text("À venir"))
    }
}

/// One session of the first week: its sport's tile, its name, « Mardi · 40 min ».
private struct OnboardingWeekRow: View {
    let session: V1GeneratedSession

    private var detail: String {
        let day = TrainingDayId.date(session.date)?.sharpitFormatted(.dateTime.weekday(.wide)).capitalizedFirst ?? session.date
        return session.durationMin > 0 ? "\(day) · \(GeneratedWeekReadout.duration(session.durationMin))" : day
    }

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            CliniqueSportTile(symbol: session.type.symbolName, size: 44, sport: session.type)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: SharpitSpacing.xs) {
                    Text(session.title)
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.foreground)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if session.isKey {
                        SharpitInlineTag(String(localized: "Séance clé"))
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                Text(detail)
                    .font(SharpitTypography.meta)
                    .foregroundStyle(SharpitColor.slate)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SharpitColor.slate)
        }
        .frame(minHeight: 68)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(session.type.label), \(session.title), \(detail)")
    }
}

// MARK: - Sources

/// Where the readings come from: Apple Health, Strava, Garmin, Withings, Google Calendar, Apple Calendar.
/// Connecting nothing is a valid path: Finaliser is never held back by this step.
struct OnboardingSourcesStep: View {
    let appleHealth: AppleHealthSource
    var appleCalendar: AppleCalendarSource = AppleCalendarSource(client: SharpitClient())
    let tokenProvider: () async throws -> String
    var hasAccount: Bool = true
    /// Before sign-up, with a guest athlete to link to: every source but the Apple calendar.
    var hasGuest: Bool = false
    var onAccountNeeded: (() -> Void)? = nil
    /// A source was linked: the wizard pulls its history before the week is written.
    var onLinked: (() -> Void)? = nil
    var oauthHandoffClient: any ProviderOAuthHandoffServing = SharpitClient()
    var syncClient: any SyncServing = SharpitClient()
    var sourcePrefsClient: any SourcePrefsServing = SharpitClient()
    var disconnectClient: any SourceDisconnecting = SourceDisconnectClient()

    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var status: V1SyncStatus?
    @State private var connectingOAuth: DisconnectableSource?
    @State private var errorMessage: String?
    @Environment(SharpitToastCenter.self) private var toasts: SharpitToastCenter?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OnboardingSourceCard(
                provider: .appleHealth,
                title: String(localized: "Apple Santé"),
                detail: appleHealthDetail,
                isOn: appleHealth.isAvailable ? appleHealthBinding : nil
            ) {
                Toggle("Apple Santé", isOn: appleHealthBinding)
                    .labelsHidden()
                    .disabled(!appleHealth.isAvailable)
            }

            OnboardingSourceCard(
                provider: .strava,
                title: String(localized: "Strava"),
                detail: String(localized: "Toutes tes sorties GPS, même sans montre."),
                isOn: oauthRowBinding(for: .strava)
            ) {
                oauthControl(for: .strava)
            }

            OnboardingSourceCard(
                provider: .garmin,
                title: String(localized: "Garmin"),
                detail: String(localized: "Séances, sommeil et VFC de ta montre, et tes séances prévues envoyées dessus."),
                isOn: oauthRowBinding(for: .garmin)
            ) {
                oauthControl(for: .garmin)
            }

            OnboardingSourceCard(
                provider: .withings,
                title: String(localized: "Withings"),
                detail: String(localized: "Poids et composition corporelle de ta balance."),
                isOn: oauthRowBinding(for: .withings)
            ) {
                oauthControl(for: .withings)
            }

            OnboardingSourceCard(
                provider: .google,
                title: String(localized: "Google Agenda"),
                detail: String(localized: "Créneaux libres et occupés pour tes séances."),
                isOn: oauthRowBinding(for: .google)
            ) {
                oauthControl(for: .google)
            }

            OnboardingSourceCard(
                provider: .appleCalendar,
                title: String(localized: "Calendrier Apple"),
                detail: String(localized: "Séances dans ton agenda et créneaux occupés."),
                isOn: appleCalendarBinding
            ) {
                Toggle("Calendrier Apple", isOn: appleCalendarBinding)
                    .labelsHidden()
            }

            Text(hasAccount
                ? String(localized: "Tout est optionnel et se règle plus tard dans Paramètres › Sources.")
                : String(localized: "Tout est optionnel. Le Calendrier Apple demande un compte."))
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .padding(.horizontal, SharpitSpacing.xxs)
                .padding(.top, SharpitSpacing.xxs)
        }
        .task { if hasAccount || hasGuest { await loadStatus() } }
        // A failure is a toast, never a line added to the page (the athlete's call, 2026-12-14).
        .onChange(of: errorMessage ?? calendarFailure) { _, message in
            guard let message else { return }
            toasts?.show(message, symbol: "exclamationmark.triangle", tone: .error, autoDismissAfter: 4)
        }
    }

    private func isOAuthConnected(_ source: DisconnectableSource) -> Bool {
        status?.providers.contains(where: { $0.key == source.statusKey }) ?? false
    }

    /// Linked by its switch like Apple's two: on opens the provider's sign-in, off unlinks.
    @ViewBuilder
    private func oauthControl(for source: DisconnectableSource) -> some View {
        if connectingOAuth == source {
            ProgressView()
                .frame(width: 51, height: 31)
        } else {
            Toggle(source.name, isOn: oauthBinding(for: source))
                .labelsHidden()
        }
    }

    private func oauthBinding(for source: DisconnectableSource) -> Binding<Bool> {
        Binding(
            get: { isOAuthConnected(source) },
            set: { on in
                if !hasAccount, !hasGuest {
                    onAccountNeeded?()
                } else {
                    Task { on ? await connectOAuth(source) : await disconnectOAuth(source) }
                }
            }
        )
    }

    /// The line's tap, held while its sign-in is open.
    private func oauthRowBinding(for source: DisconnectableSource) -> Binding<Bool>? {
        connectingOAuth == source ? nil : oauthBinding(for: source)
    }

    private func disconnectOAuth(_ source: DisconnectableSource) async {
        guard connectingOAuth == nil else { return }
        connectingOAuth = source
        errorMessage = nil
        defer { connectingOAuth = nil }
        do {
            try await disconnectClient.disconnect(source, token: try await tokenProvider())
            await loadStatus()
        } catch {
            errorMessage = SharpitErrorGuidance.message(for: error, subject: source.name)
        }
    }

    private func connectOAuth(_ source: DisconnectableSource) async {
        guard connectingOAuth == nil else { return }
        connectingOAuth = source
        errorMessage = nil
        defer { connectingOAuth = nil }
        let outcome = await ProviderOAuthConnect.run(
            source: source,
            client: oauthHandoffClient,
            tokenProvider: tokenProvider,
            authenticate: webAuthenticationSession.providerOAuthConnect
        )
        if outcome.isLinked {
            onLinked?()
            await loadStatus()
        } else if outcome != .cancelled {
            errorMessage = outcome.message(for: source)
        }
    }

    private func loadStatus() async {
        guard let token = try? await tokenProvider() else { return }
        status = try? await syncClient.syncStatus(token: token)
        // A guest has no preferences to read, and no Apple calendar to link yet.
        if hasAccount, let prefs = try? await sourcePrefsClient.sourcePrefs(token: token) {
            appleCalendar.syncLinkedFromServer(prefs.connected.contains(AppleCalendarSync.providerId))
        }
    }

    private var appleHealthDetail: String {
        let line = ConnectionsReadout.appleHealthSubtitle(isAvailable: appleHealth.isAvailable, state: appleHealth.state)
        return appleHealth.isAvailable && !line.isProblem ? String(localized: "Séances, sommeil, VFC et poids, ceux de ta montre aussi.") : line.text
    }

    private var appleHealthBinding: Binding<Bool> {
        Binding(
            get: { appleHealth.isEnabled },
            set: { on in
                if !hasAccount, !hasGuest {
                    onAccountNeeded?()
                    return
                }
                if on {
                    // A guest sends six weeks, enough for the week; the account sends the year.
                    let days = hasAccount ? AppleHealthSource.historyDays : AppleHealthSource.firstRunHistoryDays
                    Task { await appleHealth.enable(token: tokenProvider, historyDays: days) }
                } else {
                    Task { await appleHealth.disable(token: tokenProvider) }
                }
            }
        )
    }

    /// A refused or failed calendar link says why — the switch alone just stayed off.
    private var calendarFailure: String? {
        if case .failed(let message) = appleCalendar.state { return message }
        return nil
    }

    private var appleCalendarBinding: Binding<Bool> {
        Binding(
            get: { appleCalendar.isLinked },
            set: { on in
                if !hasAccount {
                    onAccountNeeded?()
                    return
                }
                if on {
                    Task { await appleCalendar.enable(token: tokenProvider) }
                } else {
                    Task { await appleCalendar.disable(token: tokenProvider) }
                }
            }
        )
    }
}

/// One source in the sources step: its logo, what it brings, and its control — the control
/// says whether it is linked, on a plain surface so a switch stays legible in both themes.
private struct OnboardingSourceCard<Control: View>: View {
    let provider: ProviderLogo.Provider
    let title: String
    let detail: String
    /// The line's switch, when it has one to turn by a tap anywhere on the line.
    var isOn: Binding<Bool>? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: SharpitSpacing.sm) {
            HStack(spacing: SharpitSpacing.sm) {
                ProviderLogo(provider: provider)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.foreground)
                    Text(detail)
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: SharpitSpacing.xs)
            }
            .sharpitSwitchLabel(isOn)
            control
        }
        // A line of the sheet, as Connexions draws its sources: no card, a hairline under it.
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { CliniqueDivider() }
        .accessibilityElement(children: .contain)
    }
}
