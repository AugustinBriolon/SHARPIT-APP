import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

/// The « + »'s state, shared by the composer and the card that grows out of it.
@Observable
final class CoachAttachPanelModel {
    var isOpen = false
    var page = CoachPanelPage.actions
    /// A starting point's picker opened from a line over the box: back closes the card.
    var opensFromLines = false
    /// The « + » on screen, where the card grows from.
    var anchor = CGRect.zero
    /// The picture the card closes onto as it lands in the box.
    var landing: UIImage?
    /// The picture held at the card's size has started to shrink onto the thumbnail.
    var landingShrinks = false
    /// The picture came from the shutter: a short flash says it was taken.
    var landingFlashes = false
    /// The keyboard was up when the card opened: an empty keyboard of its height stands in its
    /// place under the card (`CoachKeyboardHold`), so the box does not move.
    var holdsKeyboard = false
    /// The card hands over to the box's thumbnail: it goes at once, never fading over it.
    var closesInstantly = false
}

/// The shutter's flash over the picture just taken: white, gone in 0.22 s, once.
private struct CoachShutterFlash: View {
    @State private var isLit = true

    var body: some View {
        Color.white
            .opacity(isLit ? 0.85 : 0)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(SharpitMotion.gated(.easeOut(duration: 0.22))) { isLit = false }
            }
    }
}

/// Where the card stands, from ChatGPT's own (measured on a recording, 2026-12-20): the menu
/// grows around the « + », the camera and the photos take the keyboard's place from 128 pt
/// over the box down to 12 pt off the screen's edge, 11 pt from its sides.
nonisolated enum CoachAttachLayout {
    /// ChatGPT's menu lines: 46 pt keep nine of them over the keys.
    static let rowHeight: CGFloat = 46
    static let menuWidth: CGFloat = 290
    static let menuPadding: CGFloat = 8
    static let dividerHeight: CGFloat = 9
    static let sideGap: CGFloat = 11
    static let bottomGap: CGFloat = 12
    static let corner: CGFloat = 28
    static let minimumCardHeight: CGFloat = 440
    static let landingSide: CGFloat = 64

    static func menuHeight(rows: Int, dividers: Int) -> CGFloat {
        CGFloat(rows) * rowHeight + CGFloat(dividers) * dividerHeight + menuPadding * 2
    }

    /// Around the « + », a little under its centre, kept on screen.
    static func menuFrame(height: CGFloat, anchor: CGRect, screen: CGSize, topInset: CGFloat) -> CGRect {
        // The lowest action's line sits on the « + »: the menu grows upward from the finger (the
        // athlete's call, 2026-12-20), as ChatGPT's does.
        // Too tall for the room over the « + », it keeps that line and scrolls, rather than being
        // pushed down over the keys (the athlete's remark, same day: nine lines mid-conversation).
        let bottom = min(anchor.midY + menuPadding + rowHeight / 2, screen.height - bottomGap)
        let top = max(bottom - height, topInset + 8)
        return CGRect(x: 15, y: top, width: min(menuWidth, screen.width - 30), height: bottom - top)
    }

    /// The camera's and the photos' card: over the box and the keyboard under it.
    static func cardFrame(anchor: CGRect, screen: CGSize, topInset: CGFloat) -> CGRect {
        let lowest = screen.height - bottomGap - minimumCardHeight
        let top = max(min(anchor.minY - 128, lowest), topInset + 8)
        return CGRect(x: sideGap, y: top, width: screen.width - sideGap * 2, height: screen.height - bottomGap - top)
    }

    /// The line of words between the box's thumbnail and its « + », once a photo opens the box.
    static let fieldLine: CGFloat = 44

    /// Where a picture lands: the thumbnail's place in the box once it opens — over the line of
    /// words, over the « + » (measured on the simulator, 2026-12-20).
    static func landingFrame(anchor: CGRect) -> CGRect {
        CGRect(x: anchor.minX + 8, y: anchor.minY - fieldLine - landingSide, width: landingSide, height: landingSide)
    }
}

/// The card « + » opens, as ChatGPT's: it grows out of the « + » over the keyboard, which
/// stays where it is; « Appareil photo » and « Photos » turn the same card into a live camera
/// or the library's grid, and a picture taken or chosen closes it onto its thumbnail in the box.
struct CoachAttachCard: View {
    @Bindable var model: CoachAttachPanelModel
    let subjects: CoachSubjectsStore
    /// The starting points, listed here only once a conversation runs.
    let asks: [CoachQuickAction]
    let hasCamera: Bool
    let onAttachment: (CoachAttachment) -> Void
    let onAsk: (CoachQuickAction) -> Void
    let onContext: (CoachDiscussContext) -> Void
    let onPhoto: (UIImage) -> Void
    let onAllPhotos: () -> Void
    let onBack: () -> Void
    let onClose: () -> Void

    @State private var isShown = false
    @State private var backSwipe: CGFloat = 0

    /// One spring for the card growing, turning and closing: quick, no bounce.
    private static var morph: Animation { SharpitMotion.gated(.spring(response: 0.34, dampingFraction: 0.88)) }
    /// The picture shrinking onto the thumbnail: critically damped, it settles on the spot.
    static var landingSpring: Animation { SharpitMotion.gated(.spring(response: 0.38, dampingFraction: 1)) }

    var body: some View {
        GeometryReader { proxy in
            let frame = frame(in: proxy)
            ZStack(alignment: .topLeading) {
                // A touch outside closes the card and goes no further, as a menu's does.
                Color.black.opacity(0.001).onTapGesture(perform: onClose)
                if isShown {
                    card
                        .frame(width: frame.width, height: frame.height)
                        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                        .sharpitShadow(.control)
                        .offset(x: frame.minX, y: frame.minY)
                        .transition(.asymmetric(
                            insertion: CoachCardGrow.from(anchor: growAnchor(in: frame), progress: 0),
                            removal: model.closesInstantly ? .identity : CoachCardGrow.from(anchor: growAnchor(in: frame), progress: 0.55)
                        ))
                }
            }
            .animation(Self.morph, value: model.page)
            .animation(Self.landingSpring, value: model.landingShrinks)
        }
        .ignoresSafeArea()
        .onChange(of: model.isOpen, initial: true) { _, isOpen in
            if !isOpen, model.closesInstantly {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { isShown = false }
                return
            }
            withAnimation(isOpen ? Self.morph : SharpitMotion.gated(.easeOut(duration: 0.17))) { isShown = isOpen }
        }
    }

    private var corner: CGFloat {
        model.landingShrinks ? CoachAttachLayout.landingSide * 0.22 : CoachAttachLayout.corner
    }

    private func frame(in proxy: GeometryProxy) -> CGRect {
        if model.landingShrinks { return CoachAttachLayout.landingFrame(anchor: model.anchor) }
        switch model.page {
        case .actions:
            return CoachAttachLayout.menuFrame(
                height: CoachAttachLayout.menuHeight(rows: attachments.count + asks.count, dividers: asks.isEmpty ? 0 : 1),
                anchor: model.anchor, screen: proxy.size, topInset: proxy.safeAreaInsets.top
            )
        case .camera, .photos, .subjects:
            return CoachAttachLayout.cardFrame(anchor: model.anchor, screen: proxy.size, topInset: proxy.safeAreaInsets.top)
        }
    }

    /// The « + » as a point of the card, so it grows out of the button.
    private func growAnchor(in frame: CGRect) -> UnitPoint {
        guard frame.width > 0, frame.height > 0 else { return .bottomLeading }
        return UnitPoint(
            x: min(max((model.anchor.midX - frame.minX) / frame.width, 0), 1),
            y: min(max((model.anchor.midY - frame.minY) / frame.height, 0), 1)
        )
    }

    @ViewBuilder
    private var card: some View {
        // The picture replaces the card's page at once: only the frame travels, so nothing
        // of the grid or the camera is seen shrinking with it.
        if let landing = model.landing {
            Image(uiImage: landing).resizable().scaledToFill()
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .clipped()
                .overlay { if model.landingFlashes { CoachShutterFlash() } }
                .transition(.identity)
        } else {
            ZStack {
                switch model.page {
                case .actions: menu.transition(.blurReplace)
                case .camera:
                    CoachCameraPage(onBack: onBack, onShot: onPhoto).transition(.blurReplace)
                case .photos:
                    CoachPhotosPage(onBack: onBack, onAll: onAllPhotos, onAdd: onPhoto).transition(.blurReplace)
                case .subjects(let pick): subjectsPage(for: pick).transition(.blurReplace)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .sharpitGlassControl(in: RoundedRectangle(cornerRadius: CoachAttachLayout.corner, style: .continuous), fallback: SharpitColor.card)
            .transition(.identity)
        }
    }

    private var attachments: [CoachAttachment] { CoachAttachment.menuRows(hasCamera: hasCamera) }

    private var menu: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(attachments) { attachment in
                    row(symbol: attachment.symbol, label: attachment.menuLabel) { onAttachment(attachment) }
                }
                if !asks.isEmpty {
                    CliniqueDivider().frame(height: CoachAttachLayout.dividerHeight)
                    ForEach(asks, id: \.self) { ask in
                        row(symbol: ask.symbol, label: ask.label) { onAsk(ask) }
                    }
                }
            }
            .padding(.vertical, CoachAttachLayout.menuPadding)
        }
        // A menu cut by the room shows its lowest lines, the ones on the « + ».
        .defaultScrollAnchor(.bottom)
        .scrollBounceBehavior(.basedOnSize)
    }

    private func row(symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: SharpitSpacing.md) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .regular))
                    .frame(width: 26)
                    .accessibilityHidden(true)
                Text(label).font(SharpitTypography.body).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(SharpitColor.foreground)
            .padding(.horizontal, 20)
            .frame(height: CoachAttachLayout.rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
    }

    private func subjectsPage(for pick: CoachSubjectPick) -> some View {
        var none: (() -> Void)?
        if case .quickAction(let action) = pick {
            none = { onContext(action.context(trainingDayId: TrainingDayId.today())) }
        }
        return CoachSubjectPicker(
            title: pick.title,
            sections: subjects.sections(for: pick),
            onBack: back,
            onPick: { onContext(pick.context(for: $0)) },
            onNone: none,
            fillsHeight: true
        )
        .padding(.top, SharpitSpacing.xxs)
        // Swiped back as a navigation step is: 1:1 under the finger, a flick projected past a
        // third of the width goes back; short of it, a critically damped spring takes it home.
        .offset(x: backSwipe)
        .opacity(1 - min(Double(backSwipe) / 320, 1) * 0.4)
        .simultaneousGesture(backSwipeGesture)
    }

    private func back() {
        backSwipe = 0
        onBack()
    }

    private var backSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { drag in
                let horizontal = drag.translation.width > 0 && abs(drag.translation.width) > abs(drag.translation.height) * 1.5
                guard backSwipe != 0 || horizontal else { return }
                backSwipe = CoachSwipe.offset(for: drag.translation.width)
            }
            .onEnded { drag in
                guard backSwipe != 0 else { return }
                if CoachSwipe.commits(offset: backSwipe, velocity: drag.velocity.width, width: 340) {
                    back()
                } else {
                    withAnimation(SharpitMotion.gated(.interpolatingSpring(
                        mass: 1, stiffness: 300, damping: 34.6, initialVelocity: CoachSwipe.relativeVelocity(drag.velocity.width, from: backSwipe)
                    ))) { backSwipe = 0 }
                }
            }
    }
}

/// A round control laid over a picture: the way back, the camera's turn.
private struct CoachCardRoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(.black.opacity(0.55), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel(label)
    }
}

/// The library's grid in the card — Apple's own picker, embedded: it runs outside the app, so
/// no access to the library is asked. One picture chosen turns « Toutes les photos » into
/// « Ajouter 1 photo ».
struct CoachPhotosPage: View {
    let onBack: () -> Void
    let onAll: () -> Void
    let onAdd: (UIImage) -> Void

    @State private var picked: [PhotosPickerItem] = []
    @State private var isReading = false

    var body: some View {
        PhotosPicker(selection: $picked, maxSelectionCount: 1, selectionBehavior: .continuous, matching: .images, preferredItemEncoding: .compatible) {
            EmptyView()
        }
        .photosPickerStyle(.inline)
        .photosPickerAccessoryVisibility(.hidden, edges: .all)
        .photosPickerDisabledCapabilities([.search, .collectionNavigation, .stagingArea, .selectionActions])
        // One photo: the tap is the choice, and the picture leaves for the box at once — no
        // check to tick and confirm, nothing that reads as a multiple selection.
        .onChange(of: picked) { _, picked in
            if !picked.isEmpty { add() }
        }
        .overlay(alignment: .bottom) {
            HStack {
                CoachCardRoundButton(symbol: "chevron.left", label: String(localized: "Retour"), action: onBack)
                Spacer(minLength: 0)
                Button(action: onAll) {
                    Text("Toutes les photos")
                        .font(SharpitTypography.label.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, SharpitSpacing.md)
                        .frame(height: 36)
                        .background(.black.opacity(0.55), in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.sharpitPressable)
                .disabled(isReading)
            }
            .padding(.horizontal, SharpitSpacing.xs)
            .padding(.bottom, SharpitSpacing.xs)
        }
    }

    private func add() {
        guard let item = picked.first, !isReading else { return }
        isReading = true
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            isReading = false
            if let image = data.flatMap(UIImage.init(data:)) { onAdd(image) } else { picked = [] }
        }
    }
}

/// The camera live in the card: the way back, the shutter, the other lens.
struct CoachCameraPage: View {
    let onBack: () -> Void
    let onShot: (UIImage) -> Void

    @State private var camera = CoachLiveCamera()
    @State private var start: CoachLiveCamera.Start?
    @State private var isShooting = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Color.black
            if start == .live {
                CoachCameraPreview(session: camera.session).transition(.opacity)
            } else if let start {
                unavailable(start)
            }
        }
        .overlay(alignment: .bottom) {
            HStack {
                CoachCardRoundButton(symbol: "chevron.left", label: String(localized: "Retour"), action: onBack)
                Spacer(minLength: 0)
                if start == .live {
                    CoachCardRoundButton(symbol: "arrow.triangle.2.circlepath", label: String(localized: "Changer d'objectif")) { camera.flip() }
                }
            }
            .overlay { if start == .live { shutter } }
            .padding(.horizontal, SharpitSpacing.xs)
            .padding(.bottom, SharpitSpacing.sm)
        }
        .task {
            let answer = await camera.start()
            withAnimation(SharpitMotion.fade) { start = answer }
        }
        .onDisappear { camera.stop() }
    }

    private var shutter: some View {
        Button {
            guard !isShooting else { return }
            isShooting = true
            Task {
                let image = await camera.capture()
                isShooting = false
                if let image { onShot(image) }
            }
        } label: {
            Circle().fill(.white)
                .frame(width: 58, height: 58)
                .overlay { Circle().strokeBorder(.black.opacity(0.15), lineWidth: 1) }
                .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel("Prendre la photo")
    }

    private func unavailable(_ start: CoachLiveCamera.Start) -> some View {
        VStack(spacing: SharpitSpacing.sm) {
            Image(systemName: "camera").font(.system(size: 26, weight: .regular))
            Text(start == .refused ? String(localized: "L'appareil photo n'est pas autorisé pour SharpIt.") : String(localized: "Pas d'appareil photo sur cet appareil."))
                .font(SharpitTypography.body)
                .multilineTextAlignment(.center)
            if start == .refused, let settings = URL(string: UIApplication.openSettingsURLString) {
                Button(String(localized: "Ouvrir Réglages")) { openURL(settings) }
                    .font(SharpitTypography.bodyEmphasis)
            }
        }
        .foregroundStyle(.white)
        .padding(SharpitSpacing.lg)
    }
}

private struct CoachCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context _: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer?.session = session
        view.previewLayer?.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_: PreviewView, context _: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
    }
}

/// One capture session for the card's camera. Everything runs on its own queue, off the main
/// actor: AVFoundation calls back there, and starting a session blocks.
nonisolated final class CoachLiveCamera: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum Start { case live, refused, missing }

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "app.sharpit.coach.camera")
    private let output = AVCapturePhotoOutput()
    private var position = AVCaptureDevice.Position.back
    private var pending: CheckedContinuation<UIImage?, Never>?

    func start() async -> Start {
        // No camera (the simulator): nothing to ask for.
        guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) != nil else { return .missing }
        guard await AVCaptureDevice.requestAccess(for: .video) else { return .refused }
        return await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: self.configure() ? .live : .missing) }
        }
    }

    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    func flip() {
        queue.async {
            self.position = self.position == .back ? .front : .back
            if !self.configure() {
                self.position = self.position == .back ? .front : .back
                _ = self.configure()
            }
        }
    }

    func capture() async -> UIImage? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard self.pending == nil, self.session.isRunning else {
                    continuation.resume(returning: nil)
                    return
                }
                self.pending = continuation
                self.output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }

    func photoOutput(_: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error _: Error?) {
        let image = photo.fileDataRepresentation().flatMap(UIImage.init(data:))
        queue.async {
            self.pending?.resume(returning: image)
            self.pending = nil
        }
    }

    private func configure() -> Bool {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: device)
        else { return false }
        session.beginConfiguration()
        session.sessionPreset = .photo
        session.inputs.forEach(session.removeInput)
        let fits = session.canAddInput(input)
        if fits { session.addInput(input) }
        if !session.outputs.contains(output), session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        if fits, !session.isRunning { session.startRunning() }
        return fits
    }
}

/// The card arriving out of the « + » and leaving into it: scale, fade and a little blur
/// together, so it reads as one material growing rather than a box cross-fading.
struct CoachCardGrow: ViewModifier {
    let progress: Double
    let anchor: UnitPoint

    func body(content: Content) -> some View {
        content
            .scaleEffect(0.4 + 0.6 * progress, anchor: anchor)
            .opacity(progress)
            .blur(radius: (1 - progress) * 10)
    }

    static func from(anchor: UnitPoint, progress: Double) -> AnyTransition {
        .modifier(active: CoachCardGrow(progress: progress, anchor: anchor), identity: CoachCardGrow(progress: 1, anchor: anchor))
    }
}

/// The keyboard, held while the card is open. iOS 27 draws the keyboard outside the app, over
/// everything the app draws — the card was cut by the keys on an iPhone (2026-12-20). So the
/// keys give way, at once and in place, to an empty keyboard of the same height: an unseen field
/// takes the focus with that empty input view, the box above never moves, and the card stands
/// over it. Back to typing, the box's field takes the focus and the keys come back the same way.
struct CoachKeyboardHold: UIViewRepresentable {
    @Binding var isHolding: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField(frame: .zero)
        field.tintColor = .clear
        field.textColor = .clear
        field.isAccessibilityElement = false
        field.inputAssistantItem.leadingBarButtonGroups = []
        field.inputAssistantItem.trailingBarButtonGroups = []
        field.delegate = context.coordinator
        field.inputView = context.coordinator.emptyKeyboard
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.onLetGo = { isHolding = false }
        if isHolding, !field.isFirstResponder {
            context.coordinator.emptyKeyboard.fit()
            // After this update: a responder change inside SwiftUI's update is dropped.
            Task { @MainActor in
                guard isHolding, !field.isFirstResponder else { return }
                CoachKeyboardHeight.isHeld = true
                if !field.becomeFirstResponder() { CoachKeyboardHeight.isHeld = false }
            }
        } else if !isHolding, field.isFirstResponder {
            field.resignFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        let emptyKeyboard = CoachEmptyKeyboard()
        var onLetGo: () -> Void = {}

        override init() {
            super.init()
            CoachKeyboardHeight.startObserving()
        }

        func textFieldDidEndEditing(_: UITextField) {
            CoachKeyboardHeight.isHeld = false
            onLetGo()
        }

        func textField(_: UITextField, shouldChangeCharactersIn _: NSRange, replacementString _: String) -> Bool { false }
    }
}

/// The keyboard's backdrop without its keys, as tall as the keyboard last was.
final class CoachEmptyKeyboard: UIInputView {
    private var height: NSLayoutConstraint?

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 390, height: CoachKeyboardHeight.last), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        translatesAutoresizingMaskIntoConstraints = false
        let height = heightAnchor.constraint(equalToConstant: CoachKeyboardHeight.last)
        height.priority = .defaultHigh
        height.isActive = true
        self.height = height
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { nil }

    func fit() { height?.constant = CoachKeyboardHeight.last }

    /// The window the system put this input view in — `UIRemoteKeyboardWindow`, the app's own
    /// layer over the keyboard's place — told to the card as soon as it is there.
    static weak var hostWindow: UIWindow?
    static var onHosted: ((UIWindow) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window else { return }
        Self.hostWindow = window
        Self.onHosted?(window)
    }
}

/// The height the system keyboard last rose to, so the empty one takes exactly its place.
enum CoachKeyboardHeight {
    /// An iPhone 17's French keyboard with its suggestions, until one is seen.
    static var last: CGFloat = 336
    /// The empty keyboard is up: its own rise must not teach the next one its height.
    static var isHeld = false
    private static var observer: NSObjectProtocol?

    static func startObserving() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main
        ) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            MainActor.assumeIsolated { record(frame.height) }
        }
    }

    static func record(_ height: CGFloat) {
        guard height > 200, !isHeld else { return }
        last = height
    }
}

/// Where the card is drawn. With the empty keyboard up (`CoachKeyboardHold`), in the window the
/// system put it in, over it — the one layer of the app over the keyboard's place (seen on the
/// simulator; an iPhone's own keys are drawn outside the app and covered every window of it).
/// Otherwise in the text-effects window, the app's top layer.
struct CoachAttachOverlay<Card: View>: UIViewRepresentable {
    let isOpen: Bool
    /// The empty keyboard stands in the keys' place.
    let overKeyboard: Bool
    let card: Card

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context _: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.update(isOpen: isOpen, overKeyboard: overKeyboard, card: AnyView(card), from: view)
    }

    static func dismantleUIView(_: UIView, coordinator: Coordinator) { coordinator.tearDown() }

    final class Coordinator {
        private let host = UIHostingController(rootView: AnyView(EmptyView()))
        /// Only where the system's window is not found: a window of the app's, under the keyboard.
        private var fallback: UIWindow?
        private var hiding: Task<Void, Never>?
        private weak var appWindow: UIWindow?
        private var isOpen = false
        private var overKeyboard = false

        init() {
            host.view.backgroundColor = .clear
            host.view.isHidden = true
            // The empty keyboard reaches its window after the card opened: the card moves there.
            CoachEmptyKeyboard.onHosted = { [weak self] window in
                guard let self, self.isOpen, self.overKeyboard else { return }
                self.lay(in: window)
            }
        }

        func update(isOpen: Bool, overKeyboard: Bool, card: AnyView, from view: UIView) {
            host.rootView = card
            self.isOpen = isOpen
            self.overKeyboard = overKeyboard
            appWindow = view.window ?? appWindow
            if isOpen {
                hiding?.cancel()
                hiding = nil
                show(from: view)
            } else if !host.view.isHidden, hiding == nil {
                // Hidden once the card has faded, so it stops taking the screen's touches.
                hiding = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(220))
                    guard !Task.isCancelled else { return }
                    self.hide()
                }
            }
        }

        func tearDown() {
            hiding?.cancel()
            hide()
            host.view.removeFromSuperview()
            fallback = nil
        }

        private func hide() {
            host.view.isHidden = true
            fallback?.isHidden = true
            hiding = nil
        }

        private func show(from view: UIView) {
            guard let appWindow = view.window, let scene = appWindow.windowScene else { return }
            let keyboardWindow = overKeyboard ? CoachEmptyKeyboard.hostWindow.flatMap { $0.isHidden ? nil : $0 } : nil
            let container = keyboardWindow
                ?? scene.windows.first { CoachAttachOverlayWindow.isTopLayer(String(describing: type(of: $0))) }
                ?? fallbackWindow(in: scene)
            lay(in: container)
        }

        private func lay(in container: UIWindow) {
            if host.view.superview !== container {
                host.view.removeFromSuperview()
                host.view.frame = container.bounds
                host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                container.addSubview(host.view)
            }
            container.bringSubviewToFront(host.view)
            // The app's own appearance, which those windows do not follow.
            host.view.overrideUserInterfaceStyle = appWindow?.traitCollection.userInterfaceStyle ?? .unspecified
            host.view.isHidden = false
            if container === fallback { container.isHidden = false }
        }

        private func fallbackWindow(in scene: UIWindowScene) -> UIWindow {
            if let fallback { return fallback }
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert
            window.backgroundColor = .clear
            fallback = window
            return window
        }
    }
}

nonisolated enum CoachAttachOverlayWindow {
    /// The system's text-effects window, the app's top layer, told by its class's name.
    static func isTopLayer(_ className: String) -> Bool {
        className == "UITextEffectsWindow"
    }
}
