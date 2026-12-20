import PhotosUI
import SwiftUI
import UIKit

/// Whether the athlete agreed that a photo leaves the iPhone to be read by SharpIt's AI provider
/// (App Review 5.1.2(i), `docs/adr/0079`). Asked once, before the first photo — the coach's or a
/// meal's — kept on this iPhone and wiped with the account. « Pas maintenant » keeps nothing: the
/// notice comes back at the next photo.
nonisolated enum PhotoSendingPreference {
    static let storageKey = "sharpit.photoSendingAccepted"

    static func isAccepted(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: storageKey)
    }

    static func accept(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: storageKey)
    }
}

/// Where a photo is taken from.
enum PhotoSource: Hashable {
    case camera
    case library
    /// One of the library's newest pictures, touched in the coach's photo strip.
    case recent(String)
}

extension View {
    /// Opens the camera or the library for one picture when `request` is set — after the one-time
    /// notice, so neither opens until the athlete agreed. Shared by the coach's « + » and the
    /// meal photo. `onPicked` runs the moment a picture is chosen, before it is loaded (a library
    /// original may still be in iCloud): `onImage` follows, nil when it could not be read.
    func photoPicking(
        _ request: Binding<PhotoSource?>, onPicked: @escaping () -> Void = {}, onImage: @escaping (UIImage?) -> Void
    ) -> some View {
        modifier(PhotoPicking(request: request, onPicked: onPicked, onImage: onImage))
    }
}

private struct PhotoPicking: ViewModifier {
    @Binding var request: PhotoSource?
    let onPicked: () -> Void
    let onImage: (UIImage?) -> Void

    @State private var showsNotice = false
    @State private var showsCamera = false
    @State private var showsLibrary = false
    @State private var picked: PhotosPickerItem?

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, source in
                guard source != nil else { return }
                if PhotoSendingPreference.isAccepted() { open() } else { showsNotice = true }
            }
            // The source opens once the notice is gone: presented over it, it would not show.
            .sheet(isPresented: $showsNotice, onDismiss: {
                if PhotoSendingPreference.isAccepted() { open() } else { request = nil }
            }) {
                PhotoSendingNoticeSheet()
            }
            .photosPicker(isPresented: $showsLibrary, selection: $picked, matching: .images)
            .onChange(of: picked) { _, item in
                guard let item else { return }
                picked = nil
                onPicked()
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    onImage(data.flatMap(UIImage.init(data:)))
                }
            }
            .fullScreenCover(isPresented: $showsCamera) {
                CoachCamera { image in
                    showsCamera = false
                    if image != nil { onPicked() }
                    onImage(image)
                }
                .ignoresSafeArea()
            }
    }

    private func open() {
        switch request {
        case .camera: showsCamera = true
        case .library: showsLibrary = true
        case .recent(let id):
            onPicked()
            Task { onImage(await CoachRecentPhotos.image(id, side: CoachPhoto.longEdge)) }
        case nil: break
        }
        request = nil
    }
}

/// The notice before the first photo leaves the iPhone: who reads it, that it is not kept, and
/// the athlete's explicit yes.
struct PhotoSendingNoticeSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                CliniqueSheetTitle(String(localized: "Envoyer une photo"))
                VStack(alignment: .leading, spacing: 14) {
                    line("arrow.up.circle", String(localized: "Ta photo est envoyée à SharpIt et lue par son fournisseur d'IA pour te répondre."))
                    line("clock.badge.xmark", String(localized: "Elle n'est pas conservée."))
                    line("location.slash", String(localized: "Ses données de localisation sont retirées avant l'envoi."))
                }
                Link(destination: LegalDocument.privacy.url) {
                    Text(LegalDocument.privacy.title).underline()
                }
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 36)
            .padding(.bottom, SharpitSpacing.lg)
            .sharpitSheetPart()
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(SharpitColor.card)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            SharpitActionDock {
                Button {
                    PhotoSendingPreference.accept()
                    dismiss()
                } label: {
                    Text("Envoyer mes photos").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(isLarge: true))
                Button {
                    dismiss()
                } label: {
                    Text("Pas maintenant").frame(maxWidth: .infinity)
                }
                .buttonStyle(CliniqueButtonStyle(kind: .plain))
            }
            .sharpitSheetPart()
        }
        .sharpitFittedDetents()
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(SharpitColor.slate)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(text)
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
