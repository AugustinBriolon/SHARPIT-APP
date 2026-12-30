import SwiftUI

/// One turn. The athlete's words lie in a shallow of the steel, on the right; the coach's are the page itself.
struct SteelTurn: View, Equatable {
    let store: SteelCoachStore
    let food: SteelFoodStore
    let message: CoachMessage
    let answersPhoto: Bool
    /// Sends a question as the athlete's own; nil unless this is the last answer, settled.
    let ask: ((String) -> Void)?
    /// Given, not read: read from the thread, every turn was laid out again at each word of the last one.
    let isLast: Bool
    let open: SteelOpener
    let follow: (NotificationDestination) -> Void

    private var talk: CoachStore { store.talk }
    private var isStreaming: Bool { talk.isReplying && isLast && message.role == .assistant }

    var body: some View {
        if message.role == .user { said } else { answered }
    }

    nonisolated static func == (left: Self, right: Self) -> Bool {
        left.message == right.message && left.isLast == right.isLast && left.answersPhoto == right.answersPhoto && (left.ask == nil) == (right.ask == nil)
    }

    // MARK: - The athlete

    private var said: some View {
        VStack(alignment: .trailing, spacing: 8) {
            if let image = message.photo.flatMap(UIImage.init(data:)) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 220, height: 184).clipShape(.rect(cornerRadius: SharpitRadius.large, style: .continuous)).accessibilityLabel("Ta photo")
            } else if message.hadPhoto {
                carried("photo", String(localized: "Une photo"))
            }
            if let context = message.context { carried(context.tagSymbol, SteelCoachReading.plain(context.label)) }
            Text(message.text).font(SteelType.label).lineSpacing(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(SharpitColor.foreground.opacity(0.09), in: .rect(cornerRadius: SharpitRadius.panel, style: .continuous))
                .contentShape(.contextMenuPreview, .rect(cornerRadius: SharpitRadius.panel, style: .continuous))
                .contextMenu { Button("Copier", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.text } }
        }
        .padding(.leading, 48)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func carried(_ symbol: String, _ name: String) -> some View {
        SteelTag(symbol: symbol, name: name).accessibilityElement(children: .combine)
    }

    // MARK: - The coach

    private var answered: some View {
        let segments = CoachSegment.segments(of: message)
        return VStack(alignment: .leading, spacing: 18) {
            ForEach(segments) { segment in
                view(of: segment, isFirst: segment.id == segments.first?.id).sharpitStreamArrival(isStreaming: isStreaming && !segment.isWords)
            }
            if let action = CoachInboxAction(message: message) { SteelSoftButton(action.label) { follow(action.destination) } }
            if let activity { SteelThinking(activity: activity).transition(.opacity) }
            if !isStreaming, activity == nil { after }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeOut(duration: 0.25), value: activity == nil)
    }

    /// What the coach is doing while nothing of its answer shows.
    private var activity: CoachActivity? {
        if talk.isRecovering, isLast { return .finishing }
        guard isStreaming else { return nil }
        if let doing = CoachActivity.current(parts: message.parts ?? [], afterPhoto: answersPhoto) { return doing }
        // The first sentence is being written, and held until its size is known.
        let segments = CoachSegment.segments(of: message)
        if case .text(_, let text)? = segments.first, segments.count == 1, SteelCoachReading.lead(of: text, isStreaming: true) == .waiting { return .thinking }
        return nil
    }

    @ViewBuilder
    private func view(of segment: CoachSegment, isFirst: Bool) -> some View {
        switch segment {
        case .text(_, let text): words(text, isFirst: isFirst)
        case .proposal(let proposal):
            SteelProposed(proposal: proposal, part: part(proposal.id), planned: store.planned, answer: answer(proposal.status), open: open)
        case .foodLog(let proposal):
            SteelFoodProposed(proposal: proposal, answer: answering(proposal), retry: retrying(proposal), open: open).id(proposal.id)
        case .workout(_, let workout):
            SteelDrawnSession(workout: workout, add: ask.map { ask in { ask(String(localized: "Ajoute « \(workout.title) » à mon plan.")) } })
        case .dataCard(_, let card): SteelCard(card: card, open: open)
        case .meal(let id, let meal):
            let key = "\(message.id)-\(id)"
            SteelSeenMeal(meal: meal, food: food, addedTo: store.addedMeals[key]) { store.addedMeals[key] = $0 }.id(key)
        case .questions(_, let questions): SteelQuestions(questions: questions, reply: ask)
        case .followUps(_, let suggestions):
            if let ask {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button { ask(suggestion) } label: { SteelItem(suggestion, mark: SteelEngraving(mark: .symbol("arrow.turn.down.right"), size: 22)) }
                            .buttonStyle(.plain).accessibilityHint("Envoie cette question au coach")
                    }
                }
            }
        }
    }

    /// The first sentence large when it is short, as every page opens; the rest at reading size.
    @ViewBuilder
    private func words(_ text: String, isFirst: Bool) -> some View {
        switch isFirst ? SteelCoachReading.lead(of: text, isStreaming: isStreaming) : .none {
        case .waiting: EmptyView()
        case .none: SteelProse(markdown: text, isStreaming: isStreaming)
        case .said(let lead, let rest):
            VStack(alignment: .leading, spacing: 10) {
                SteelSentence(lead, size: 26).textSelection(.enabled).sharpitStreamArrival(isStreaming: isStreaming)
                if !rest.isEmpty { SteelProse(markdown: rest, isStreaming: isStreaming) }
            }
        }
    }

    private func part(_ id: String) -> JSONValue? { message.parts?.first { $0["toolCallId"]?.string == id || $0["approval"]?["id"]?.string == id } }

    private func answer(_ status: CoachProposal.Status) -> ((Bool, String?) -> Void)? {
        guard case .awaiting(let approval) = status else { return nil }
        let talk = talk
        return { isAccepted, reason in Task { await talk.respond(to: approval, approved: isAccepted, reasonOverride: reason) } }
    }

    private func answering(_ proposal: CoachFoodLogProposal) -> ((Bool, JSONValue?) -> Void)? {
        guard case .awaiting = proposal.status else { return nil }
        let talk = talk
        return { isAccepted, input in Task { await talk.respond(to: proposal.approvalId, approved: isAccepted, replacingInput: input) } }
    }

    private func retrying(_ proposal: CoachFoodLogProposal) -> (() -> Void)? {
        guard case .failed = proposal.status, isLast else { return nil }
        let talk = talk
        return { Task { await talk.retry(approvalId: proposal.approvalId) } }
    }

    // MARK: - After an answer

    @ViewBuilder
    private var after: some View {
        let text = CoachMessageCopy.plainText(of: message)
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HStack(spacing: 0) {
                SteelCopy(text: text)
                if talk.canRate(message) { rating }
            }
            .padding(.leading, -12)
            .padding(.top, -8)
        }
    }

    private var rating: some View {
        let given = talk.answerFeedback[message.id], talk = talk
        return SteelMenu(choices: CoachAnswerFeedbackReason.allCases.map { reason in
            SteelChoice(title: reason.label, isChosen: given == reason) { Task { await talk.markNotHelpful(messageId: message.id, reason: reason) } }
        }) {
            Image(systemName: given == nil ? "hand.thumbsdown" : "hand.thumbsdown.fill").font(.system(size: 15)).opacity(given == nil ? 0.7 : 1).frame(width: 44, height: 44).contentShape(.rect)
        }
        .accessibilityLabel("Pas utile")
        .accessibilityValue(given?.label ?? "")
    }
}

private extension CoachSegment {
    /// Prose fades in by itself, line after line.
    var isWords: Bool { if case .text = self { true } else { false } }
}

/// Copies a whole answer, and says it did where it was touched.
private struct SteelCopy: View {
    let text: String
    @State private var isDone = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            withAnimation(.snappy(duration: 0.2)) { isDone = true }
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.snappy(duration: 0.3)) { isDone = false }
            }
        } label: {
            Image(systemName: isDone ? "checkmark" : "doc.on.doc").font(.system(size: 15)).contentTransition(.symbolEffect(.replace)).opacity(isDone ? 1 : 0.7)
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isDone ? String(localized: "Copié") : String(localized: "Copier la réponse"))
    }
}

/// What the coach is doing, read from its own answer: the words, and a light that crosses them.
struct SteelThinking: View {
    let activity: CoachActivity
    @State private var shown: String?
    @State private var shownAt = ContinuousClock.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let label = shown ?? activity.label
        Text(label).font(SteelType.label).opacity(0.5)
            .overlay {
                if !reduceMotion, !SharpitPower.shared.isLow {
                    TimelineView(.animation) { timeline in
                        let place = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.9) / 1.9 * 1.6 - 0.3
                        Text(label).font(SteelType.label).mask {
                            LinearGradient(stops: [.init(color: .clear, location: place - 0.28), .init(color: .black, location: place), .init(color: .clear, location: place + 0.28)], startPoint: .leading, endPoint: .trailing)
                        }
                    }
                }
            }
            .contentTransition(.opacity)
            .frame(minHeight: 28)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Le coach répond : \(label)")
            .accessibilityAddTraits(.updatesFrequently)
            .task(id: activity.label) {
                // Steps a few milliseconds apart would only flicker.
                if shown != nil {
                    let left = .milliseconds(650) - (ContinuousClock.now - shownAt)
                    if left > .zero { try? await Task.sleep(for: left) }
                    guard !Task.isCancelled else { return }
                }
                withAnimation(.easeOut(duration: 0.2)) { shown = activity.label }
                shownAt = .now
            }
    }
}

/// What the coach writes. Only the reading of the marks is shared with the shipped page.
struct SteelProse: View {
    let markdown: String
    var isStreaming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(SharpitMarkdown.blocks(from: markdown).enumerated()), id: \.offset) { _, block in
                // A paragraph already written is not read again at each word that arrives.
                SteelProseBlock(block: block, isStreaming: isStreaming).equatable()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
    }
}

private struct SteelProseBlock: View, Equatable {
    let block: SharpitMarkdownBlock
    let isStreaming: Bool

    nonisolated static func == (one: Self, other: Self) -> Bool { one.block == other.block && one.isStreaming == other.isStreaming }

    var body: some View {
        switch block {
        case .heading(let level, let text): prose(text).font(SteelType.font(level < 3 ? 21 : 18, weight: .medium, relativeTo: .title3)).tracking(-0.5).padding(.top, SharpitSpacing.xs)
        case .paragraph(let text): prose(text).font(SteelType.label).lineSpacing(4)
        case .bulleted(let items): list(items) { _ in "•" }
        case .numbered(let items): list(items) { "\($0 + 1)." }
        case .quote(let text): prose(text).font(SteelType.label).lineSpacing(4).foregroundStyle(SharpitColor.slate).padding(.leading, 16)
        case .code(let text): Text(text).font(.system(.callout, design: .monospaced)).fixedSize(horizontal: false, vertical: true).sharpitStreamArrival(isStreaming: isStreaming)
        case .table(let header, let rows): table(header, rows).sharpitStreamArrival(isStreaming: isStreaming)
        case .rule: Color.clear.frame(height: 4)
        }
    }

    private func prose(_ text: String) -> some View {
        let words = SharpitMarkdown.inline(text)
        return Text(words).sharpitStreamFade(count: words.characters.count, isStreaming: isStreaming).fixedSize(horizontal: false, vertical: true)
    }

    private func list(_ items: [String], mark: @escaping (Int) -> String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: mark(index)).foregroundStyle(SharpitColor.slate).frame(minWidth: 16, alignment: .leading).sharpitStreamArrival(isStreaming: isStreaming)
                    prose(item).lineSpacing(4)
                }
                .font(SteelType.label)
            }
        }
    }

    /// Row by row, its name then each figure on its own line: nothing here scrolls sideways.
    private func table(_ header: [String], _ rows: [[String]]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: 2) {
                    if let name = row.first { Text(SharpitMarkdown.inline(name)).font(SteelType.font(16, weight: .medium)) }
                    ForEach(Array(row.enumerated().dropFirst()), id: \.offset) { index, value in
                        HStack(alignment: .firstTextBaseline) {
                            Text(header.indices.contains(index) ? header[index] : "").foregroundStyle(SharpitColor.slate)
                            Spacer(minLength: 12)
                            Text(SharpitMarkdown.inline(value)).monospacedDigit().multilineTextAlignment(.trailing)
                        }
                        .font(SteelType.note)
                    }
                }
            }
        }
    }
}

/// One or two questions the coach needs answered first, each with its answers.
struct SteelQuestions: View {
    let questions: CoachQuestions
    /// Nil once the thread has moved on.
    let reply: ((String) -> Void)?
    @State private var answers: [Int: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(questions.questions.enumerated()), id: \.offset) { index, item in
                VStack(alignment: .leading, spacing: 2) {
                    SteelSentence(item.question, size: 22)
                    ForEach(item.choices, id: \.self) { choice in
                        let isChosen = answers[index] == choice
                        Button {
                            withAnimation(.snappy(duration: 0.2)) { answers[index] = choice }
                            if let said = questions.reply(answers) { reply?(said) }
                        } label: {
                            SteelItem(choice, mark: SteelEngraving(mark: .symbol(isChosen ? "checkmark.circle.fill" : "circle"), ink: .moss, isLit: isChosen, size: 24), isStrong: isChosen)
                        }
                        .buttonStyle(.plain)
                        .disabled(reply == nil)
                        .accessibilityAddTraits(isChosen ? .isSelected : [])
                    }
                }
            }
        }
    }
}
