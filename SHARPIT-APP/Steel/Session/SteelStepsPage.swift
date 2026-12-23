import SwiftUI

/// The steps of a session, each one a sentence once touched. A step is put elsewhere by its handle.
struct SteelStepsPage: View {
    let edit: SteelSessionEdit
    let small: String
    let keep: (EnduranceStepsDraft) -> Void

    @State private var steps: EnduranceStepsDraft
    @State private var picked: UUID?
    @State private var asking: Asking?
    @State private var held: UUID?
    @State private var pull: CGFloat = 0
    @Environment(\.dismiss) private var dismiss

    private struct Asking: Equatable {
        enum Word { case kind, length }
        var step: UUID
        var word: Word
    }

    private static let rowHeight: CGFloat = 48

    init(edit: SteelSessionEdit, small: String, keep: @escaping (EnduranceStepsDraft) -> Void) {
        self.edit = edit
        self.small = small
        self.keep = keep
        let steps = edit.draft.steps ?? EnduranceStepsDraft(sport: "RUN", blocks: [])
        _steps = State(initialValue: steps)
        _picked = State(initialValue: edit.mainLeg?.block)
    }

    var body: some View {
        let legs = SteelLegReading.legs(of: edit.item, steps: steps)
        SteelLeaf(small: small, back: edit.name) {
            SteelSentence(title(of: legs), size: 26).padding(.top, 8).contentTransition(.numericText())
            if SteelLegReading.shape(of: legs) != nil {
                SteelEffortLine(legs: legs, picked: legs.first { $0.block == picked }?.id, span: legs.reduce(0) { $0 + $1.width }, height: 110)
                    .padding(.top, 18)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(steps.blocks) { block in
                    row(block, name: legs.first { $0.block == block.id }?.name ?? "")
                        .zIndex(held == block.id || picked == block.id ? 1 : 0)
                }
            }
            .padding(.top, 18)
            .zIndex(1)
            SteelSoftButton(String(localized: "Ajouter une étape"), symbol: "plus", action: add)
                .disabled(steps.blocks.count >= EnduranceStepsDraft.maxBlocks)
                .padding(.top, 14)
        } action: {
            Button("Garder") {
                keep(steps)
                dismiss()
            }
            .buttonStyle(.steelTempered)
            .disabled(steps == edit.original.steps || steps.isEmpty)
        }
    }

    private func title(of legs: [SteelLeg]) -> String {
        let minutes = Int((legs.reduce(0) { $0 + $1.seconds } / 60).rounded())
        let count = String(localized: "\(legs.count) étapes")
        return minutes > 0 ? "\(count), \(SteelWords.longDuration(minutes))" : count
    }

    // MARK: - Rows

    @ViewBuilder
    private func row(_ block: EnduranceStepsDraft.Block, name: String) -> some View {
        let isPicked = picked == block.id
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button { withAnimation(.snappy(duration: 0.32)) { picked = isPicked ? nil : block.id; asking = nil } } label: {
                    SteelItem(name, dose(of: block), isStrong: isPicked)
                }
                .buttonStyle(.plain)
                Image(systemName: "line.3.horizontal").opacity(0.45).frame(width: 44, height: Self.rowHeight).contentShape(.rect)
                    .gesture(grip(on: block.id))
                    .accessibilityLabel("Déplacer \(name)")
                    .accessibilityAdjustableAction { move(block.id, by: $0 == .increment ? 1 : -1) }
                    .padding(.trailing, -10)
            }
            if isPicked { opened(block, name: name).padding(.vertical, 12).transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top))) }
        }
        .offset(y: held == block.id ? pull : 0)
        .scaleEffect(held == block.id ? 1.03 : 1)
    }

    private func dose(of block: EnduranceStepsDraft.Block) -> String {
        switch block {
        case .step(let step): step.lengthText
        case .repeated(_, let count, let steps): "\(count) × \(steps.map(\.lengthText).joined(separator: " + "))"
        }
    }

    @ViewBuilder
    private func opened(_ block: EnduranceStepsDraft.Block, name: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            switch block {
            case .step(let step):
                sentence(of: step, name: name)
                HStack(spacing: 10) {
                    SteelSoftButton(String(localized: "Répéter"), symbol: "repeat") { repeatStep(step, at: block.id) }
                    SteelSoftButton(String(localized: "Retirer"), symbol: "minus") { change { $0.remove(stepId: step.id) } }
                }
            case .repeated(let id, let count, let inner):
                SteelStepper(name: String(localized: "Répétitions"), value: String(localized: "\(count) fois")) { direction in
                    change { $0.setIterations(count + direction, ofBlock: id) }
                }
                ForEach(inner) { sentence(of: $0) }
                SteelSoftButton(String(localized: "Retirer"), symbol: "minus") { change { $0.blocks.removeAll { $0.id == id } } }
            }
        }
    }

    /// « Tempo pendant 22 min entre 5:20 et 5:38. »
    private func sentence(of step: EnduranceStepDraft, name: String? = nil) -> some View {
        SteelWordFlow {
            GlassWord(name ?? step.displayName, size: 24) { ask(step, .kind) }
            SteelSentence(String(localized: "pendant"), size: 24)
            GlassWord(step.lengthText, size: 24) { ask(step, .length) }
            if let target = step.targetText.map(Self.said) { SteelSentence(target, size: 24) }
        }
        .steelChoices(kinds(for: step), isOpen: isAsking(step, .kind), width: 250, from: 0.2)
        .steelPanel(isOpen: isAsking(step, .length), width: 300, from: 0.5) { lengths(for: step) }
    }

    /// « entre 5:20 et 5:38 ».
    private static func said(_ target: String) -> String {
        let ends = SteelLegReading.aim(target).components(separatedBy: String(localized: " à "))
        return ends.count == 2 ? String(localized: "entre \(ends[0]) et \(ends[1])") : String(localized: "à \(target)")
    }

    private func ask(_ step: EnduranceStepDraft, _ word: Asking.Word) {
        let wanted = Asking(step: step.id, word: word)
        withAnimation(.snappy) { asking = asking == wanted ? nil : wanted }
    }

    private func isAsking(_ step: EnduranceStepDraft, _ word: Asking.Word) -> Binding<Bool> {
        let wanted = Asking(step: step.id, word: word)
        return Binding(get: { asking == wanted }, set: { asking = $0 ? wanted : nil })
    }

    private func kinds(for step: EnduranceStepDraft) -> [SteelChoice] {
        EnduranceStepDraft.Kind.allCases.map { kind in
            SteelChoice(title: kind.label, isChosen: step.kind == kind) {
                var next = step
                if next.kind != kind { next.name = nil }
                next.kind = kind
                change { $0.update(next) }
                withAnimation(.snappy) { asking = nil }
            }
        }
    }

    private func lengths(for step: EnduranceStepDraft) -> some View {
        func set(_ length: EnduranceStepDraft.Length) {
            var next = step
            next.length = length
            change { $0.update(next) }
        }
        return SteelPanel(width: 300) {
            if step.length != .lap {
                SteelStepper(name: step.displayName, value: step.lengthText) { set(EnduranceStepFormat.stepped(step.length, by: $0)) }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            ending(String(localized: "Au temps"), isChosen: step.length.isTime) { set(.time(seconds: 300)) }
            ending(String(localized: "À la distance"), isChosen: step.length.isDistance) { set(.distance(meters: 1000)) }
            ending(String(localized: "Quand tu appuies sur Tour"), isChosen: step.length == .lap) { set(.lap) }
        }
    }

    private func ending(_ title: String, isChosen: Bool, choose: @escaping () -> Void) -> some View {
        Button { if !isChosen { choose() } } label: {
            HStack {
                Text(title).font(SteelType.label)
                Spacer(minLength: 8)
                if isChosen { Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)) }
            }
            .padding(.horizontal, 22)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    // MARK: - Changing

    private func change(_ edit: (inout EnduranceStepsDraft) -> Void) {
        withAnimation(.smooth(duration: 0.35)) { edit(&steps) }
    }

    private func add() {
        let step = EnduranceStepDraft(kind: .interval, length: .time(seconds: 300))
        change { steps in
            // Before the way down when there is one: nobody adds work after it.
            if case .step(let last)? = steps.blocks.last, last.kind == .cooldown {
                steps.blocks.insert(.step(step), at: steps.blocks.count - 1)
            } else {
                steps.append(step)
            }
        }
        withAnimation(.snappy) { picked = step.id }
    }

    private func repeatStep(_ step: EnduranceStepDraft, at id: UUID) {
        guard let index = steps.blocks.firstIndex(where: { $0.id == id }) else { return }
        let block = UUID()
        change { $0.blocks[index] = .repeated(id: block, iterations: 2, steps: [step, EnduranceStepDraft(kind: .recovery, length: .time(seconds: 60))]) }
        picked = block
    }

    private func move(_ id: UUID, by direction: Int) {
        guard let index = steps.blocks.firstIndex(where: { $0.id == id }), steps.blocks.indices.contains(index + direction) else { return }
        change { $0.blocks.swapAt(index, index + direction) }
    }

    private func grip(on id: UUID) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { touch in
                if held == nil {
                    SharpitHaptics.prepare()
                    withAnimation(.snappy(duration: 0.2)) { held = id; picked = nil; asking = nil }
                }
                guard let index = steps.blocks.firstIndex(where: { $0.id == id }), let start = startIndex(touch, now: index) else { return }
                let wanted = min(steps.blocks.count - 1, max(0, start + Int((touch.translation.height / Self.rowHeight).rounded())))
                if wanted != index {
                    SharpitHaptics.play(.notch(major: false))
                    withAnimation(.snappy(duration: 0.24)) { steps.blocks.insert(steps.blocks.remove(at: index), at: wanted) }
                }
                pull = touch.translation.height - CGFloat(wanted - start) * Self.rowHeight
            }
            .onEnded { _ in
                withAnimation(.spring(duration: 0.4, bounce: 0.2)) { held = nil; pull = 0 }
                grabbed = nil
            }
    }

    /// Where the step stood when the finger took it.
    @State private var grabbed: Int?

    private func startIndex(_: DragGesture.Value, now index: Int) -> Int? {
        if grabbed == nil { grabbed = index }
        return grabbed
    }
}

private extension EnduranceStepDraft.Length {
    var isTime: Bool { if case .time = self { true } else { false } }
    var isDistance: Bool { if case .distance = self { true } else { false } }
}
