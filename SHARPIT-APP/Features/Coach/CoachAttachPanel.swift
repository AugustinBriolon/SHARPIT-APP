import Photos
import SwiftUI
import UIKit

/// The « + »'s state, shared by the composer and the panel that takes the keyboard's place.
@Observable
final class CoachAttachPanelModel {
    /// The panel stands where the keyboard is (the athlete's call, 2026-12-20, from ChatGPT's).
    var isOpen = false
    var page = CoachPanelPage.actions
    /// A starting point's picker opened from a line over the box: back closes the panel.
    var opensFromLines = false
}

/// The library's newest pictures, for the strip the « + » opens on. Read only once the athlete
/// let the app see the library (all of it, or the pictures they chose).
@Observable
final class CoachRecentPhotos {
    enum Access { case unknown, granted, refused }

    static let count = 24
    private(set) var access: Access = CoachRecentPhotos.access(of: PHPhotoLibrary.authorizationStatus(for: .readWrite))
    private(set) var assetIds: [String] = []

    nonisolated static func access(of status: PHAuthorizationStatus) -> Access {
        switch status {
        case .authorized, .limited: .granted
        case .notDetermined: .unknown
        default: .refused
        }
    }

    /// The system's question, asked only from the strip's own tile.
    func ask() async {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        refresh()
    }

    func refresh() {
        access = Self.access(of: PHPhotoLibrary.authorizationStatus(for: .readWrite))
        assetIds = access == .granted ? Self.newestIds(limit: Self.count) : []
    }

    nonisolated static func newestIds(limit: Int) -> [String] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = limit
        let assets = PHAsset.fetchAssets(with: .image, options: options)
        return (0..<assets.count).map { assets.object(at: $0).localIdentifier }
    }

    /// One picture at `side` pixels on its long edge (square-cropped for a tile), from iCloud if
    /// need be. Built here, nonisolated: PhotoKit calls back on its own queue.
    nonisolated static func image(_ id: String, side: CGFloat, fills: Bool = false) async -> UIImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let options = PHImageRequestOptions()
        // One answer only: the opportunistic mode calls twice, and a continuation resumes once.
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: side, height: side),
                contentMode: fills ? .aspectFill : .aspectFit,
                options: options
            ) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }
}

/// What stands in the keyboard's place once « + » is touched: the camera and the newest
/// photos in one strip, then « Toutes les photos » and the sessions to join; mid-conversation,
/// the starting points too, since the lines over the box are gone by then. A session to pick
/// is a second page, pushed from the trailing edge and swiped back.
struct CoachAttachPanel: View {
    @Bindable var model: CoachAttachPanelModel
    let recents: CoachRecentPhotos
    let subjects: CoachSubjectsStore
    /// The starting points, offered here only once a conversation runs.
    let asks: [CoachQuickAction]
    let hasCamera: Bool
    let onCamera: () -> Void
    let onRecent: (String) -> Void
    let onAttachment: (CoachAttachment) -> Void
    let onAsk: (CoachQuickAction) -> Void
    let onContext: (CoachDiscussContext) -> Void
    let onBack: () -> Void

    @State private var backSwipe: CGFloat = 0
    private static let tileSide: CGFloat = 84

    var body: some View {
        ZStack(alignment: .top) {
            switch model.page {
            case .actions: actionsPage.transition(.move(edge: .leading).combined(with: .opacity))
            case .subjects(let pick): subjectsPage(for: pick).transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .onAppear { recents.refresh() }
    }

    private var actionsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if showsStrip { photoStrip.padding(.vertical, SharpitSpacing.sm) }
                CoachAttachmentList(attachments: CoachAttachment.panelRows, onPick: onAttachment)
                if !asks.isEmpty {
                    SharpitEyebrow(String(localized: "Demander"))
                        .padding(.horizontal, SharpitSpacing.md)
                        .padding(.top, SharpitSpacing.md)
                        .padding(.bottom, SharpitSpacing.xxs)
                    CoachQuickActionList(actions: asks, onPick: onAsk)
                }
            }
            .padding(.bottom, SharpitSpacing.sm)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var showsStrip: Bool { hasCamera || recents.access != .refused }

    private var photoStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: SharpitSpacing.xs) {
                if hasCamera {
                    stripButton(symbol: "camera", label: String(localized: "Appareil photo"), action: onCamera)
                }
                switch recents.access {
                case .granted:
                    ForEach(recents.assetIds, id: \.self) { id in
                        Button { onRecent(id) } label: { CoachRecentPhotoTile(assetId: id, side: Self.tileSide) }
                            .buttonStyle(.sharpitPressable)
                            .accessibilityLabel("Joindre cette photo")
                    }
                case .unknown:
                    stripButton(symbol: "photo.on.rectangle", label: String(localized: "Voir mes photos ici"), wide: true) {
                        Task { await recents.ask() }
                    }
                case .refused:
                    EmptyView()
                }
            }
            .padding(.horizontal, SharpitSpacing.md)
        }
        .frame(height: Self.tileSide)
    }

    private func stripButton(symbol: String, label: String, wide: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: SharpitSpacing.xxs) {
                Image(systemName: symbol).font(.system(size: 20, weight: .regular))
                if wide { Text(label).font(SharpitTypography.meta).multilineTextAlignment(.center) }
            }
            .foregroundStyle(SharpitColor.foreground)
            .padding(.horizontal, SharpitSpacing.xs)
            .frame(width: wide ? Self.tileSide * 1.6 : Self.tileSide, height: Self.tileSide)
            .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel(label)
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

/// A library picture in the strip, read at the tile's size; a quiet tile until it comes.
struct CoachRecentPhotoTile: View {
    let assetId: String
    let side: CGFloat
    @State private var image: UIImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        SharpitColor.tile
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .task(id: assetId) {
                let read = await CoachRecentPhotos.image(assetId, side: side * displayScale, fills: true)
                withAnimation(SharpitMotion.fade) { image = read }
            }
    }
}

/// The panel as the keyboard itself, as Messages and ChatGPT do: an unseen field whose input
/// view is the panel. Touching « + » hands it the focus, and the system swaps the keyboard for
/// the panel on its own animation — the box above never moves — and a touch in the box swaps
/// them back. The thread's drag takes it down as it takes the keyboard.
struct CoachPanelKeyboard<Panel: View>: UIViewRepresentable {
    @Binding var isOpen: Bool
    let panel: Panel

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField(frame: .zero)
        field.tintColor = .clear
        field.textColor = .clear
        field.isAccessibilityElement = false
        field.inputAssistantItem.leadingBarButtonGroups = []
        field.inputAssistantItem.trailingBarButtonGroups = []
        field.delegate = context.coordinator
        field.inputView = context.coordinator.keyboard
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        let coordinator = context.coordinator
        coordinator.onClose = { isOpen = false }
        coordinator.host.rootView = AnyView(panel)
        if isOpen, !field.isFirstResponder {
            coordinator.matchAppearance(of: field)
            coordinator.keyboard.fitHeight()
            // After this update: a responder change inside SwiftUI's update is dropped.
            Task { @MainActor in
                guard isOpen, !field.isFirstResponder else { return }
                CoachKeyboardHeight.panelIsUp = true
                if !field.becomeFirstResponder() { CoachKeyboardHeight.panelIsUp = false }
            }
        } else if !isOpen, field.isFirstResponder {
            field.resignFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        let keyboard: CoachPanelInputView
        var onClose: () -> Void = {}

        override init() {
            keyboard = CoachPanelInputView()
            super.init()
            host.view.backgroundColor = .clear
            host.sizingOptions = []
            keyboard.embed(host.view)
            CoachKeyboardHeight.startObserving()
        }

        func matchAppearance(of field: UITextField) {
            keyboard.overrideUserInterfaceStyle = field.window?.overrideUserInterfaceStyle ?? .unspecified
        }

        // The panel leaves when the field lets go: the box took the hand, or a drag took it down.
        func textFieldDidEndEditing(_: UITextField) {
            CoachKeyboardHeight.panelIsUp = false
            onClose()
        }

        func textField(_: UITextField, shouldChangeCharactersIn _: NSRange, replacementString _: String) -> Bool { false }
    }
}

/// The keyboard's own backdrop, sized as the keyboard last was.
final class CoachPanelInputView: UIInputView {
    private var height: NSLayoutConstraint?

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 390, height: CoachKeyboardHeight.last), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { nil }

    func embed(_ content: UIView) {
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        let height = heightAnchor.constraint(equalToConstant: CoachKeyboardHeight.last)
        height.priority = .defaultHigh
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor),
            height,
        ])
        self.height = height
    }

    /// The keyboard's whole height, the home indicator's strip included: the content stops
    /// above that strip, as the keys do.
    func fitHeight() {
        height?.constant = CoachKeyboardHeight.last
    }
}

/// The height the system keyboard last rose to, so the panel takes exactly its place.
enum CoachKeyboardHeight {
    /// An iPhone 17's French keyboard with its suggestions, until one is seen.
    static var last: CGFloat = 336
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

    /// Only a real keyboard counts: the panel's own rise must not teach the next one its height.
    static func record(_ height: CGFloat) {
        guard height > 200 else { return }
        if !panelIsUp { last = height }
    }

    static var panelIsUp = false
}
