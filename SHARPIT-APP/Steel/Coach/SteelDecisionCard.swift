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
                if let strain = option.strain { effort(strain).padding(.top, 14) }
                buttons(for: option.minutes, of: choice).padding(.top, 18)
            } else {
                unmeasured
                buttons.padding(.top, 18)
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
            SteelEnds(from: proposal.changeSummary, to: "").accessibilityHidden(false).padding(.top, 8)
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
                .gesture(SteelReadingPan { x in if let x { set(x / wide) } })
                .onTapGesture { point in set(point.x / wide) }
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
        guard next != minutes else { return }
        minutes = next
        SharpitHaptics.play(.notch(major: next == choice.advised || next == choice.planned))
    }
}

/// Why the coach proposes it: its first sentence, the rest under it, and the figures it stands on, each of
/// them a word that opens them all.
struct SteelMorningReason: View {
    let proposal: V1TodayMorningProposal
    var size: CGFloat = 22
    @State private var showsEvidence = false

    var body: some View {
        let first = SteelDayReading.firstSentence(proposal.why)
        let rest = proposal.why.dropFirst(first.count).trimmingCharacters(in: .whitespaces)
        VStack(alignment: .leading, spacing: 0) {
            SteelSentence(first, size: size)
            if !rest.isEmpty { Text(rest).font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
            if let evidence = proposal.evidence, !evidence.isEmpty {
                SteelWordFlow {
                    ForEach(BodySignalReadout.ordered(evidence).prefix(3), id: \.label) { signal in
                        GlassWord("\(signal.label) \(signal.value)", size: 16) { withAnimation(SharpitMotion.gated(.smooth(duration: 0.3))) { showsEvidence.toggle() } }
                            .accessibilityHint("Montre ce que dit ton corps")
                    }
                }
                .padding(.top, 10)
                if showsEvidence { SteelProposalEvidence(evidence: evidence).padding(.top, 18).transition(.opacity) }
            }
        }
    }
}

/// What the athlete may say of it with one touch.
struct SteelMorningWords: View {
    let isEasier: Bool
    let ask: (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(words, id: \.self) { word in GlassWord(word, size: 16) { ask(word) }.accessibilityHint("Envoie cette question au coach") }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var words: [String] {
        [isEasier ? String(localized: "Je suis en forme") : String(localized: "Je suis fatigué"), String(localized: "Plutôt demain"), String(localized: "J’ai mal quelque part")]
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

/// What the body said, each figure against the athlete's own range.
struct SteelProposalEvidence: View {
    let evidence: [V1BodySignal]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 26, alignment: .topLeading)], alignment: .leading, spacing: 26) {
            ForEach(BodySignalReadout.ordered(evidence).prefix(4), id: \.label, content: rule)
        }
    }

    private func rule(_ signal: V1BodySignal) -> some View {
        let band = BodySignalReadout.band(signal)
        let now = signal.days?.last?.value
        let place = band.flatMap { band in now.map { SteelGauge.place($0, in: band) } }
        return SteelWideRule(
            name: signal.label, value: signal.value, note: String(localized: "\(signal.reference) d’habitude"),
            place: place ?? (signal.status == .low ? 0.14 : signal.status == .high ? 0.86 : 0.5), usual: SteelGauge.band, ink: .azure
        )
    }
}
