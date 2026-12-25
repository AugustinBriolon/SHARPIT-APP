import SwiftUI

/// Where the folded bar leads: the tab the coach was opened from.
struct SteelWayBack {
    let tab: ShellTab
    /// All the bar held, drawn on the glass as it folds.
    let tabs: [ShellTab]
    let go: () -> Void
}

/// What the athlete says, at the foot of the coach: the bar folded into one button, beside one piece of
/// glass that holds what can be joined, the words, what they carry, the microphone and the way to send them.
struct SteelCoachBar: View {
    let store: SteelCoachStore
    let dictation: CoachDictation
    var isWriting: FocusState<Bool>.Binding
    let send: () -> Void
    let askPro: () -> Void
    var wayBack: SteelWayBack?
    /// False until the page is come to: the two pieces of glass stand as the bar did, then the long one closes
    /// into the way back while the coach's own opens into the field.
    var isHere = true
    var takesTouches = true

    @Environment(\.features) private var features
    @Environment(\.colorScheme) private var colorScheme
    @State private var photo: PhotoSource?
    /// Joined once a photo is asked for: it opens the whole photo library, which held the page back as it came.
    @State private var picksPhotos = false
    @State private var problem: String?
    @State private var fieldWidth: CGFloat = 291
    @State private var fieldHeight: CGFloat = 62
    /// The microphone held down: dictating until it is let go, dropped when the finger slides left.
    @State private var isHolding = false
    @State private var drops = false
    @State private var holdStarts: Task<Void, Never>?
    /// A hold has just ended: the touch that follows it is not a new one.
    @State private var swallowsTap = false

    /// A plain colour: on glass, `.primary` turns to a pale grey.
    private static let metal = SharpitColor.foreground
    private static let joinWidth: CGFloat = 52
    /// As high as the system's bar, whose place the pieces take.
    private static let height: CGFloat = 62

    private var talk: CoachStore { store.talk }
    private var carries: Bool { talk.pendingContext != nil || talk.pendingPhoto != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let note { Text(note).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6) }
            HStack(alignment: .bottom, spacing: 8) {
                // Writing takes the whole line.
                if let wayBack, isFolded { back(wayBack).transition(.scale(scale: 0.4).combined(with: .opacity)) }
                Group { if talk.needsPro { locked } else { field } }
                    .allowsHitTesting(takesTouches)
                    .overlay(alignment: .bottomTrailing) {
                        if wayBack != nil {
                            Image(uiImage: SteelCoachSpin.frames(isDark: colorScheme == .dark)[0]).frame(width: Self.height, height: Self.height)
                                .modifier(SteelOnGlass(isShown: !isHere)).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                        fieldHeight = size.height
                        if isFolded { fieldWidth = size.width }
                    }
            }
        }
        .frame(maxWidth: 400)
        .padding(.horizontal, isFolded ? 20.5 : 16)
        // Where the bar stood, not above its empty place.
        .padding(.bottom, wayBack != nil && !isWriting.wrappedValue ? 21 : 8)
        .animation(.smooth(duration: 0.28), value: isFolded)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .background { if picksPhotos { Color.clear.photoPicking($photo) { image in Task { await join(image) } } } }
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
                .modifier(SteelOnGlass(isShown: isHere))
                .frame(maxWidth: .infinity, minHeight: Self.height).contentShape(.capsule)
        }
        .buttonStyle(.plain).background { glass }
    }

    /// How much longer the way back is, and how much shorter the field, while they stand as the bar did.
    /// Only the two pieces of glass move: the words, the field and the menu are laid out once.
    private var stretch: CGFloat { isHere || wayBack == nil ? 0 : max(0, fieldWidth - Self.height) }

    private var isFolded: Bool { wayBack != nil && !isWriting.wrappedValue && !dictation.isListening }

    private func back(_ way: SteelWayBack) -> some View {
        Button(action: way.go) {
            Image(systemName: way.tab.steelSymbol).symbolVariant(.fill).font(.system(size: 20, weight: .medium)).foregroundStyle(Self.metal).modifier(SteelOnGlass(isShown: isHere))
                .frame(width: Self.height, height: Self.height)
                .frame(width: Self.height + stretch, alignment: .leading)
                .overlay(alignment: .leading) { unfolded(way.tabs) }
                .clipShape(.capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        // Not interactive: that glass swells under the finger, and the bar it opens into stood beside the real one.
        .glassEffect(.regular, in: .capsule)
        // The glass runs over the field's place, which keeps its own from the first frame to the last.
        .padding(.trailing, -stretch)
        .accessibilityLabel("Revenir à \(way.tab.steelName)")
    }

    /// The bar as the system draws it, laid out once at its full width: the glass closes over it.
    private func unfolded(_ tabs: [ShellTab]) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                let isTarget = tab == wayBack?.tab
                VStack(spacing: 2) {
                    Image(systemName: tab.steelSymbol).symbolVariant(.fill).font(.system(size: 21, weight: .medium)).frame(height: 25)
                    Text(tab.steelName).font(.system(size: 10, weight: isTarget ? .semibold : .medium))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { if isTarget { Capsule().fill(.black.opacity(colorScheme == .dark ? 0.4 : 0.09)).padding(.vertical, 4).padding(.horizontal, -4) } }
            }
        }
        .foregroundStyle(Self.metal)
        .padding(.horizontal, 8)
        .frame(width: fieldWidth, height: Self.height)
        .modifier(SteelOnGlass(isShown: !isHere))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
                    .padding(.vertical, 19)
                    .padding(.leading, !dictation.isListening ? Self.joinWidth : isHolding ? 20 : 0)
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
        .modifier(SteelOnGlass(isShown: isHere))
        .frame(maxWidth: .infinity)
        // The glass alone does not take a touch between its words.
        .contentShape(.rect(cornerRadius: 30))
        .onTapGesture { isWriting.wrappedValue = true }
        .background { glass }
        // Laid over the glass, never in it: its menu took the whole field with it.
        .overlay(alignment: .bottomLeading) { if !dictation.isListening { joining.modifier(SteelOnGlass(isShown: isHere)).transition(.opacity) } }
        .animation(.smooth(duration: 0.28), value: carries)
        .animation(.smooth(duration: 0.28), value: dictation.isListening)
    }

    private var glass: some View {
        Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 31, style: .continuous)).padding(.leading, stretch)
            // Carrying a subject the field is twice as high; the bar's round button never is.
            .padding(.top, isHere || wayBack == nil ? 0 : max(0, fieldHeight - Self.height))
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
        Button(action: action) { Image(systemName: symbol).font(.system(size: 18, weight: .medium)).frame(width: 52, height: Self.height).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel(name)
    }

    // MARK: - Joining

    private var joining: some View {
        SteelMenu(choices: joinable) { Image(systemName: "plus").font(.system(size: 19, weight: .medium)).frame(width: Self.joinWidth, height: Self.height).contentShape(.rect) }
            .disabled(talk.isReplying)
            .accessibilityLabel("Joindre à ton message")
    }

    private var joinable: [SteelChoice] {
        var choices: [SteelChoice] = []
        if CoachCamera.isAvailable { choices.append(SteelChoice(title: String(localized: "Prendre une photo"), effect: String(localized: "Ton repas, ta montre, un plan"), symbol: "camera") { pick(.camera) }) }
        choices.append(SteelChoice(title: String(localized: "Choisir une photo"), symbol: "photo.on.rectangle") { pick(.library) })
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

    private func pick(_ source: PhotoSource) {
        picksPhotos = true
        // It answers a change: asked for in the same breath as it is joined, it would not see one.
        Task { photo = source }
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
                .frame(width: 46, height: 46).background(Self.metal, in: .circle).padding(8).contentShape(.circle)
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
                .padding(8).contentShape(.rect)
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

/// What lies on the glass while it folds: what goes is gone before what comes, or the two are read at once.
private struct SteelOnGlass: ViewModifier {
    let isShown: Bool

    func body(content: Content) -> some View {
        content.opacity(isShown ? 1 : 0)
            .animation(SharpitMotion.gated(isShown ? .easeOut(duration: 0.09).delay(0.04) : .easeOut(duration: 0.05)), value: isShown)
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
