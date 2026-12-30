import SwiftUI

/// Today's change of plan, to be settled where it is read: the session drawn at the length the finger gives
/// it, the effort it leads to, and one button. The same card in the coach's sheet over Jour and in its thread.
struct SteelDecisionCard: View {
    let offer: SteelDayOffer
    /// The length the coach has just set, in words the athlete reads above.
    var suggested: Int?
    let settle: (MorningAnswer) -> Void

    @State private var picked: Int?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var proposal: V1TodayMorningProposal { offer.proposal }

    var body: some View {
        let choice = SteelMorningChoice(proposal)
        VStack(alignment: .leading, spacing: 0) {
            if let choice {
                let option = choice.option(near: Double(minutes(of: choice)))
                SteelLengthRule(choice: choice, minutes: Binding(get: { option.minutes }, set: { picked = $0 }))
                VStack(spacing: 10) {
                    if let work = option.work { change(work) }
                    if let strain = option.strain { effort(strain) }
                }
                .padding(.top, SharpitSpacing.md)
                buttons(for: option.minutes, of: choice).padding(.top, SharpitSpacing.md)
            } else {
                unmeasured
                buttons.padding(.top, SharpitSpacing.md)
            }
        }
        .onChange(of: suggested, initial: true) { _, minutes in
            guard let minutes else { return }
            withAnimation(SharpitMotion.gated(.smooth(duration: 0.5))) { picked = minutes }
        }
        .onChange(of: proposal.decisionId) { picked = nil }
    }

    /// Where the grip stands: under the finger, else on what was decided, else on the advice.
    private func minutes(of choice: SteelMorningChoice) -> Int {
        picked ?? (proposal.isAccepted == false ? choice.planned : proposal.to.durationMin ?? choice.advised)
    }

    /// What the length does to the session: « 2 × 6 min tempo » for « 2 × 10 min tempo ».
    private func change(_ work: SteelMorningChoice.Work) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Ce qui change").foregroundStyle(SharpitColor.slate)
                Spacer(minLength: 8)
                Text(work.from).strikethrough().foregroundStyle(SharpitColor.slate)
                Text(work.to).font(SteelType.row)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Ce qui change").foregroundStyle(SharpitColor.slate)
                Text(work.from).strikethrough().foregroundStyle(SharpitColor.slate)
                Text(work.to).font(SteelType.row)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(SteelType.label)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ce qui change")
        .accessibilityValue(String(localized: "\(work.to) au lieu de \(work.from)"))
    }

    private func effort(_ strain: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Effort du jour").foregroundStyle(SharpitColor.slate)
            Spacer(minLength: 8)
            Text(SteelBodyWords.number(strain, digits: 1)).font(SteelType.row).monospacedDigit().contentTransition(.numericText(value: strain))
            if let zone = offer.zone { Text(SteelMorningChoice.word(for: strain, in: zone)).foregroundStyle(SharpitColor.slate) }
        }
        .font(SteelType.label)
        .animation(SharpitMotion.gated(.snappy(duration: 0.25)), value: strain)
        .accessibilityElement(children: .combine)
    }

    /// A change without a choice of length: drawn when it has steps in time, else told figure by figure.
    @ViewBuilder
    private var unmeasured: some View {
        if let shapes = proposal.shapes {
            SteelProposalDrawing(shapes: shapes, height: 96)
            SteelEnds(from: proposal.changeSummary, to: "").accessibilityHidden(false).padding(.top, SharpitSpacing.xs)
        } else if let changes = proposal.changes, !changes.isEmpty {
            VStack(spacing: 10) {
                ForEach(changes, id: \.label) { change in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(change.label).foregroundStyle(SharpitColor.slate)
                        Spacer(minLength: 8)
                        Text(change.from).strikethrough().foregroundStyle(SharpitColor.slate)
                        Text(change.to).font(SteelType.row)
                    }
                    .font(SteelType.label)
                    .accessibilityElement(children: .combine)
                }
            }
        } else {
            Text(proposal.changeSummary).font(SteelType.label).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Settling

    private func buttons(for minutes: Int, of choice: SteelMorningChoice) -> some View {
        side {
            if minutes == choice.planned {
                Button("Garder \(SteelWords.duration(minutes))") { settle(.keep) }.buttonStyle(.steelTempered)
            } else {
                Button("Faire \(SteelWords.duration(minutes))") { settle(.accept(minutes: minutes)) }.buttonStyle(.steelTempered)
                Button("Garder \(SteelWords.duration(choice.planned))") { settle(.keep) }.buttonStyle(.steelCold)
            }
        }
    }

    private var buttons: some View {
        side {
            Button(offer.isEasier ? String(localized: "Alléger") : String(localized: "On pousse")) { settle(.accept(minutes: nil)) }.buttonStyle(.steelTempered)
            Button("Garder le plan") { settle(.keep) }.buttonStyle(.steelCold)
        }
    }

    private func side(@ViewBuilder _ buttons: () -> some View) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout { buttons() }
    }
}

/// The session drawn over the plan's own, its end held by the finger.
private struct SteelLengthRule: View {
    let choice: SteelMorningChoice
    @Binding var minutes: Int

    @State private var labelWidth: CGFloat = 72
    /// The length last felt. `minutes` is only read again once the page is drawn: asked of it, the same notch
    /// played at every move of the finger, all the harder as the page was long to draw.
    @State private var felt: Int?
    @Environment(\.colorScheme) private var colorScheme

    private static let height: CGFloat = 104
    private static let grip = CGSize(width: 26, height: 42)

    var body: some View {
        let option = choice.option(near: Double(minutes)), steps = choice.options.flatMap(\.steps)
        let most = steps.map(\.cost).max() ?? 1, share = Double(option.minutes) / Double(choice.planned)
        VStack(spacing: 8) {
            GeometryReader { proxy in
                let wide = proxy.size.width, end = wide * share
                ZStack(alignment: .bottomLeading) {
                    if let whole = choice.options.last {
                        SteelBlocks(stretches: SteelProposalDrawing.stretches(whole.steps, most: most).map { ($0.seconds, $0.effort, 0.1) }, isDark: false, ink: SharpitColor.foreground)
                    }
                    SteelBlocks(stretches: SteelProposalDrawing.stretches(option.steps, most: most).map { ($0.seconds, $0.effort, 1) }, isDark: colorScheme == .dark)
                        .frame(width: end)
                    Capsule().fill(SharpitColor.foreground).frame(width: 2, height: Self.height + 12).offset(x: end - 2)
                    Capsule().fill(SharpitColor.primary).frame(width: Self.grip.width, height: Self.grip.height)
                        .overlay { Image(systemName: "line.3.horizontal").rotationEffect(.degrees(90)).font(.system(size: 11, weight: .semibold)).foregroundStyle(SharpitColor.primaryForeground.opacity(0.45)) }
                        .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
                        .offset(x: min(end - Self.grip.width / 2 - 1, wide - Self.grip.width + 4), y: -(Self.height - Self.grip.height) / 2)
                }
                .overlay(alignment: .topLeading) {
                    Text(SteelWords.duration(option.minutes)).font(SteelType.row).monospacedDigit().contentTransition(.numericText(value: Double(option.minutes)))
                        .foregroundStyle(SharpitColor.primaryForeground).padding(.horizontal, 12).padding(.vertical, 5).background(SharpitColor.primary, in: .capsule)
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { labelWidth = $0 }
                        .offset(x: min(max(0, end - labelWidth / 2), max(0, wide - labelWidth)), y: -40)
                }
                .contentShape(.rect.inset(by: -12))
                .gesture(SteelReadingPan { x in if let x { set(x / wide) } else { felt = nil } })
                .onTapGesture { point in
                    set(point.x / wide)
                    felt = nil
                }
            }
            .frame(height: Self.height)
            .padding(.top, 44)
            ends
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .animation(SharpitMotion.gated(.snappy(duration: 0.28)), value: option.minutes)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Durée de la séance")
        .accessibilityValue(SteelWords.longDuration(option.minutes))
        .accessibilityAdjustableAction { way in
            guard way == .increment || way == .decrement else { return }
            minutes = choice.next(to: option.minutes, isLonger: way == .increment)
        }
    }

    /// The advice under its own length, the plan at the end.
    private var ends: some View {
        GeometryReader { proxy in
            let at = proxy.size.width * Double(choice.advised) / Double(choice.planned)
            Text("\(choice.advised) conseillé").fixedSize().position(x: min(max(44, at), proxy.size.width - 100), y: 9)
            Text("\(choice.planned) prévu").foregroundStyle(SharpitColor.slate).fixedSize().position(x: proxy.size.width - 26, y: 9)
        }
        .font(SteelType.caption)
        // Two words side by side under a drawing: larger, they ran over one another.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .frame(height: 18)
        .padding(.top, 2)
    }

    private func set(_ share: Double) {
        let next = choice.option(near: share * Double(choice.planned)).minutes
        guard next != felt ?? minutes else { return }
        (felt, minutes) = (next, next)
        SharpitHaptics.play(.tick(isMarked: next == choice.advised || next == choice.planned))
    }
}

/// Why the coach proposes it, in plain words: what it saw, the figure behind it, what it does about it.
struct SteelMorningReason: View {
    let offer: SteelDayOffer
    var size: CGFloat = 22

    var body: some View {
        let cause = SteelMorningCause(offer.proposal, recovery: offer.recovery)
        VStack(alignment: .leading, spacing: 8) {
            SteelSentence(cause.title, size: size)
            Text(([cause.proof].compactMap(\.self) + [cause.answer].compactMap(\.self)).joined(separator: " "))
                .font(SteelType.label).lineSpacing(3).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// What the athlete may say of it with one touch: three short words on one line, a whole sentence for the coach.
struct SteelMorningWords: View {
    let isEasier: Bool
    let ask: (String) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }
            VStack(alignment: .leading, spacing: 4) { buttons }
        }
    }

    private var buttons: some View {
        ForEach(words, id: \.short) { word in
            GlassWord(word.short, size: 16) { ask(word.said) }.accessibilityLabel(word.said).accessibilityHint("Envoie cette question au coach")
        }
    }

    private var words: [(short: String, said: String)] {
        [
            isEasier ? (String(localized: "En forme"), String(localized: "Je suis en forme")) : (String(localized: "Fatigué"), String(localized: "Je suis fatigué")),
            (String(localized: "Demain"), String(localized: "Plutôt demain")), (String(localized: "J’ai mal"), String(localized: "J’ai mal quelque part")),
        ]
    }
}

/// What was decided today: the way to the session, and to another answer.
struct SteelDecidedRow: View {
    let decided: SteelDayOffer
    let open: SteelOpener

    var body: some View {
        HStack(spacing: 12) {
            Button { open(.session("planned-\(decided.proposal.sessionId)")) } label: {
                SteelItem(decided.name, note: decided.said, mark: SteelEngraving(mark: .symbol("checkmark.circle.fill"), ink: .moss, isLit: true, size: 26))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Ouvre la séance")
            GlassWord(String(localized: "Modifier"), size: 16) { open(.decision) }
        }
    }
}

/// The session as planned in plain steel, the one offered over it, both on the longer one's time.
struct SteelProposalDrawing: View {
    let shapes: V1SessionShapes
    var height: CGFloat = 120

    var body: some View {
        let most = (shapes.from + shapes.to).map(\.cost).max() ?? 1
        func stretches(_ steps: [V1SessionShapes.Step]) -> [SteelSession.Stretch] { Self.stretches(steps, most: most) }
        let (was, now) = (shapes.from.reduce(0) { $0 + $1.seconds }, shapes.to.reduce(0) { $0 + $1.seconds })
        let whole = max(was, now, 1)
        return GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                SteelBlocks(stretches: stretches(shapes.from).map { ($0.seconds, $0.effort, 0.12) }, isDark: false, ink: SharpitColor.foreground)
                    .frame(width: proxy.size.width * was / whole)
                SteelLine(shape: stretches(shapes.to), height: height).frame(width: proxy.size.width * now / whole)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    /// The server gives what a minute costs, which grows as the square of the effort.
    static func stretches(_ steps: [V1SessionShapes.Step], most: Double) -> [SteelSession.Stretch] {
        steps.map { .init(seconds: $0.seconds, effort: max(0.3, 0.9 * ($0.cost / max(most, 0.01)).squareRoot())) }
    }
}
