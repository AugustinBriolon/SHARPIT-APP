import SwiftUI

/// What the athlete says, at the foot of the coach: what can be joined, beside one piece of glass that
/// holds the words, what they carry, the microphone and the way to send them.
struct SteelCoachBar: View {
    let store: SteelCoachStore
    let dictation: CoachDictation
    var isWriting: FocusState<Bool>.Binding
    let send: () -> Void
    let askPro: () -> Void

    @Environment(\.features) private var features
    @State private var photo: PhotoSource?
    @State private var problem: String?
    /// The microphone held down: dictating until it is let go, dropped when the finger slides left.
    @State private var isHolding = false
    @State private var drops = false
    @State private var holdStarts: Task<Void, Never>?
    /// A hold has just ended: the touch that follows it is not a new one.
    @State private var swallowsTap = false

    /// A plain colour: on glass, `.primary` turns to a pale grey.
    private static let metal = SharpitColor.foreground

    private var talk: CoachStore { store.talk }
    private var carries: Bool { talk.pendingContext != nil || talk.pendingPhoto != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let note { Text(note).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6) }
            if talk.needsPro { locked } else {
                // « + » is a piece of glass of its own: in the field's, its menu took the whole field with it.
                HStack(alignment: .bottom, spacing: 8) {
                    if !dictation.isListening { joining.transition(.scale(scale: 0.4).combined(with: .opacity)) }
                    field
                }
            }
        }
        .frame(maxWidth: 400)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .photoPicking($photo) { image in Task { await join(image) } }
    }

    /// What keeps a question from leaving, said over the words.
    private var note: String? {
        if let problem = problem ?? dictation.failure { return problem }
        guard talk.isOutOfQuota, let quota = talk.quota else { return nil }
        return CoachQuotaReadout.note(quota)
    }

    private var locked: some View {
        Button(action: askPro) {
            Text("Me parler, c’est avec SharpIt Pro").font(SteelType.font(16, weight: .medium)).multilineTextAlignment(.center).padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 60).contentShape(.capsule)
        }
        .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .capsule)
    }

    // MARK: - Field

    private var field: some View {
        @Bindable var talk = talk
        return VStack(alignment: .leading, spacing: 0) {
            if carries { carried.padding(.top, 12).padding(.horizontal, 12) }
            HStack(alignment: .bottom, spacing: 0) {
                if dictation.isListening, !isHolding {
                    control("xmark", String(localized: "Annuler la dictée")) { talk.draft = dictation.cancel() ?? talk.draft }
                }
                TextField("", text: $talk.draft, prompt: Text(prompt).foregroundStyle(SteelColor.prompt), axis: .vertical)
                    .font(SteelType.label)
                    .lineLimit(1...6)
                    .focused(isWriting)
                    .submitLabel(.send)
                    .frame(minHeight: 24)
                    .padding(.vertical, 18)
                    .padding(.leading, dictation.isListening && !isHolding ? 0 : 20)
                    .accessibilityLabel("Ton message")
                    .onChange(of: talk.draft) { old, new in
                        problem = nil
                        guard new.contains("\n"), CoachComposerDraft.shouldSendOnNewline(old: old, new: new) else { return }
                        talk.draft = String(new.dropLast())
                        send()
                    }
                trailing
            }
            if dictation.isListening {
                DictationLevelDots(meter: dictation.meter).padding(.horizontal, 20).padding(.bottom, 14).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        // The glass alone does not take a touch between its words.
        .contentShape(.rect(cornerRadius: 30))
        .onTapGesture { isWriting.wrappedValue = true }
        .glassEffect(.regular, in: .rect(cornerRadius: 30, style: .continuous))
        .animation(.smooth(duration: 0.28), value: carries)
        .animation(.smooth(duration: 0.28), value: dictation.isListening)
    }

    private var prompt: String {
        if isHolding { return drops ? String(localized: "Relâche pour annuler") : String(localized: "Relâche pour envoyer") }
        if dictation.isListening { return String(localized: "Je t’écoute") }
        if talk.hasPendingApproval { return String(localized: "Ou dis-moi autre chose") }
        if let asked = talk.pendingContext?.prompt { return asked }
        return talk.pendingPhoto == nil ? String(localized: "Dis-moi") : String(localized: "Une question sur ta photo ?")
    }

    /// What leaves with the words: a session, a photo.
    private var carried: some View {
        HStack(alignment: .top, spacing: 12) {
            if let image = talk.pendingPhoto.flatMap(UIImage.init(data:)) {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 72, height: 72).clipShape(.rect(cornerRadius: 18, style: .continuous))
                    .accessibilityLabel("Photo jointe")
                    .overlay(alignment: .topTrailing) { drop(String(localized: "Retirer la photo")) { talk.pendingPhoto = nil }.offset(x: 14, y: -14) }
            }
            if let context = talk.pendingContext {
                SteelTag(symbol: context.tagSymbol, name: SteelCoachReading.plain(context.label)) {
                    withAnimation(.smooth(duration: 0.25)) { talk.dropContext() }
                }
                .transition(.scale(scale: 0.8, anchor: .leading).combined(with: .opacity))
            }
        }
    }

    private func drop(_ name: String, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.smooth(duration: 0.25)) { action() } } label: {
            Image(systemName: "xmark.circle.fill").symbolRenderingMode(.hierarchical).font(.system(size: 19)).frame(width: 44, height: 44).contentShape(.circle)
        }
        .buttonStyle(.plain).padding(.vertical, -6)
        .accessibilityLabel(name)
    }

    private func control(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 18, weight: .medium)).frame(width: 52, height: 60).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel(name)
    }

    // MARK: - Joining

    private var joining: some View {
        SteelMenu(choices: joinable) { Image(systemName: "plus").font(.system(size: 19, weight: .medium)).frame(width: 60, height: 60).contentShape(.circle).glassEffect(.regular.interactive(), in: .circle) }
            .disabled(talk.isReplying)
            .accessibilityLabel("Joindre à ton message")
    }

    private var joinable: [SteelChoice] {
        var choices: [SteelChoice] = []
        if CoachCamera.isAvailable { choices.append(SteelChoice(title: String(localized: "Prendre une photo"), effect: String(localized: "Ton repas, ta montre, un plan"), symbol: "camera") { photo = .camera }) }
        choices.append(SteelChoice(title: String(localized: "Choisir une photo"), symbol: "photo.on.rectangle") { photo = .library })
        for pick in [CoachSubjectPick.attachment(.plannedSession), .attachment(.doneSession)] {
            let subjects = store.subjects.sections(for: pick)?.flatMap(\.subjects) ?? []
            guard !subjects.isEmpty else { continue }
            choices.append(SteelChoice(
                title: pick.readsDone ? String(localized: "Parler d’une séance faite") : String(localized: "Parler d’une séance prévue"),
                symbol: pick.readsDone ? "checkmark.circle" : "calendar",
                children: subjects.prefix(8).map { subject in
                    SteelChoice(title: subject.title, effect: SteelCoachReading.plain(subject.detail)) { carry(pick.context(for: subject)) }
                }
            ))
        }
        // A session to adjust is picked above, by its own name.
        for action in CoachQuickAction.offered(nutritionIsOn: features.isOn(.nutrition)) where action != .adjustSession {
            choices.append(SteelChoice(title: action.label, symbol: action.symbol) { carry(action.context(trainingDayId: TrainingDayId.today())) })
        }
        choices.append(SteelChoice(title: String(localized: "Parler de ma nuit"), symbol: "moon") {
            carry(CoachDiscussContext(target: .today, label: String(localized: "Ma nuit"), symbol: "moon.fill", prompt: String(localized: "Ta question sur ta nuit")))
        })
        return choices
    }

    private func carry(_ context: CoachDiscussContext) {
        talk.attach(context)
        isWriting.wrappedValue = true
    }

    private func join(_ image: UIImage?) async {
        guard let image else { return }
        guard let small = await Task.detached(operation: { CoachPhoto.prepared(image) }).value else {
            problem = String(localized: "Cette photo n’a pas pu être jointe.")
            return
        }
        talk.pendingPhoto = small
        isWriting.wrappedValue = true
    }

    // MARK: - Sending

    @ViewBuilder
    private var trailing: some View {
        if talk.isReplying {
            button("stop.fill", String(localized: "Arrêter la réponse")) { talk.stopReply() }
        } else if talk.canSend, !isHolding {
            button("arrow.up", String(localized: "Envoyer"), action: send)
        } else if dictation.isListening, !isHolding {
            button("stop.fill", String(localized: "Arrêter la dictée")) { dictation.stop() }
        } else {
            microphone
        }
    }

    private func button(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).contentTransition(.symbolEffect(.replace)).foregroundStyle(SteelColor.plate)
                .frame(width: 46, height: 46).background(Self.metal, in: .circle).padding(7).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
    }

    private var microphone: some View {
        Button {
            if swallowsTap { swallowsTap = false } else { listen() }
        } label: {
            Image(systemName: isHolding && drops ? "xmark" : "mic").font(.system(size: 18, weight: .medium)).contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isHolding ? AnyShapeStyle(SteelColor.plate) : AnyShapeStyle(.primary))
                .frame(width: 46, height: 46)
                .background { Circle().fill(Self.metal).opacity(isHolding ? 1 : 0).scaleEffect(isHolding ? 1.15 : 0.6) }
                .padding(7).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(holding)
        .accessibilityLabel("Dicter un message")
        .accessibilityHint("Maintiens pour dicter et envoyer en relâchant")
    }

    private func listen() {
        problem = nil
        let talk = talk
        Task { await dictation.start(typed: talk.draft) { talk.draft = $0 } }
    }

    private var holding: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                if holdStarts == nil, !isHolding, !dictation.isListening {
                    swallowsTap = false
                    holdStarts = Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        guard !Task.isCancelled else { return }
                        swallowsTap = true
                        withAnimation(.snappy(duration: 0.2)) { isHolding = true }
                        listen()
                    }
                }
                if isHolding { drops = drag.translation.width < -CoachHoldToTalk.cancelDistance }
            }
            .onEnded { _ in
                holdStarts?.cancel()
                holdStarts = nil
                guard isHolding else { return }
                let isDropped = drops
                withAnimation(.snappy(duration: 0.2)) { (isHolding, drops) = (false, false) }
                if isDropped {
                    talk.draft = dictation.cancel() ?? talk.draft
                } else {
                    dictation.stop()
                    send()
                }
            }
    }
}

/// What a question is about, as a label tied to it.
struct SteelTag: View {
    let symbol: String
    let name: String
    /// Nil once it has left with its question.
    var drop: (() -> Void)?

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
            Text(name).font(SteelType.font(14, weight: .medium, relativeTo: .subheadline)).lineLimit(2)
            if let drop {
                Button(action: drop) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(SharpitColor.slate).frame(width: 22, height: 22)
                        .background(SharpitColor.tile, in: .circle).contentShape(.circle.inset(by: -11))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Retirer \(name)")
            }
        }
        .padding(.leading, 12).padding(.trailing, drop == nil ? 12 : 6)
        .frame(minHeight: 34)
        .background(SharpitColor.card, in: .capsule)
        .overlay { Capsule().strokeBorder(SharpitColor.outline, lineWidth: 1) }
    }
}
