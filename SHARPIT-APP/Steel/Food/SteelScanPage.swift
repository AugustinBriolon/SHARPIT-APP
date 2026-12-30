import AVFoundation
import SwiftUI

/// The barcode read in a window cut in the steel; what it names comes under it, one touch from the meal.
struct SteelScanPage: View {
    let store: SteelFoodStore
    let meal: FoodLogMeal
    var onAdded: (String) -> Void = { _ in }

    @State private var found: V1FoodProduct?
    @State private var said: String?
    @State private var isLooking = false
    @State private var isLit = false
    @State private var isTyping = false
    @State private var code = ""
    /// Asked before the camera is made: refused, it would be a black window.
    @State private var isAllowed: Bool?
    @State private var leaf: Leaf?
    @Environment(\.openURL) private var openURL

    private enum Leaf: Identifiable, Hashable {
        case portion(V1FoodProduct), create

        var id: Self { self }
    }

    var body: some View {
        SteelLeaf(small: SteelFoodWords.meal(meal)) {
            SteelSentence(String(localized: "Vise le code-barres."), size: 26).padding(.top, SharpitSpacing.xs)
            window.padding(.top, SharpitSpacing.md)
            result.padding(.top, SharpitSpacing.md)
            HStack(spacing: 10) {
                if isAllowed == true {
                    SteelSoftButton(isLit ? String(localized: "Éteindre") : String(localized: "Lampe"), symbol: isLit ? "flashlight.off.fill" : "flashlight.on.fill") { if BarcodeScannerView.setTorch(!isLit) { isLit.toggle() } }
                }
                SteelSoftButton(String(localized: "Taper le code"), symbol: "keyboard") { isTyping = true }
            }
            .padding(.top, SharpitSpacing.lg)
        }
        .steelPush(item: $leaf) { leaf in
            Group {
                switch leaf {
                case .portion(let product): SteelPortionPage(store: store, subject: .product(product), meal: meal, onAdded: onAdded)
                case .create: SteelOwnFoodPage(store: store, food: nil, name: "", meal: meal, onAdded: onAdded)
                }
            }
        }
        // A sheet stands on the keyboard: a popover from the foot of the page was hidden under it.
        .sheet(isPresented: $isTyping) {
            SteelCodeEntry(code: $code) {
                isTyping = false
                if let typed = FoodBarcode.normalized(code) { Task { await look(typed) } } else { said = String(localized: "Ce code n’a pas le bon nombre de chiffres.") }
            }
            .presentationDetents([.height(210)]).presentationDragIndicator(.visible).presentationBackground(SharpitColor.card)
        }
        .task { isAllowed = BarcodeScannerView.isSupported ? await AVCaptureDevice.requestAccess(for: .video) : false }
    }

    private var window: some View {
        ZStack {
            RoundedRectangle(cornerRadius: SharpitRadius.panel, style: .continuous).fill(Color.black)
            // Out of sight under a page opened from here, the camera rests.
            if isAllowed == true, leaf == nil {
                GeometryReader { proxy in
                    BarcodeScannerView(aim: CGRect(origin: .zero, size: proxy.size).insetBy(dx: 24, dy: proxy.size.height * 0.22)) { code in Task { await look(code) } }
                }
                .clipShape(.rect(cornerRadius: SharpitRadius.panel))
            } else if isAllowed == false {
                VStack(spacing: 14) {
                    Text("L’appareil photo n’est pas autorisé.").font(SteelType.label).foregroundStyle(.white)
                    if BarcodeScannerView.isSupported {
                        SteelSoftButton(String(localized: "Ouvrir Réglages")) { if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) } }
                    }
                }
                .padding(20)
            }
        }
        .frame(height: 380)
    }

    @ViewBuilder
    private var result: some View {
        if let found {
            let grams = store.usualGrams(of: found), part = FoodPortion.nutrients(of: found, grams: grams)
            let conflict = SteelFoodWords.conflict(found.health)
            let portion = "\(SteelFoodWords.grams(grams)), \(SteelFoodWords.kcal(part.kcal)) kcal, \(SteelFoodWords.whole(part.protein)) " + SteelMacros.Kind.protein.of
            SteelFoodRow(name: found.name, note: [portion, conflict].compactMap(\.self).joined(separator: ", ")) {
                SteelPlus(name: found.name, adds: conflict == nil) {
                    guard conflict == nil else {
                        leaf = .portion(found)
                        return
                    }
                    store.add(found, grams: grams, to: meal)
                    onAdded(found.name)
                }
            }
            .onTapGesture { leaf = .portion(found) }
            .accessibilityAction(named: "Choisir la portion") { leaf = .portion(found) }
        } else if isLooking {
            SteelFoodWait(count: 1)
        } else if let said {
            VStack(alignment: .leading, spacing: 10) {
                Text(said).font(SteelType.label).foregroundStyle(SharpitColor.slate)
                SteelSoftButton(String(localized: "Créer cet aliment"), symbol: "plus") { leaf = .create }
            }
        }
    }

    private func look(_ code: String) async {
        guard !isLooking else { return }
        isLooking = true
        defer { isLooking = false }
        let outcome = await store.search.lookUp(barcode: code)
        withAnimation(.smooth) {
            switch outcome {
            case .found(let product): (found, said) = (product, nil)
            case .unknown: (found, said) = (nil, String(localized: "Je ne connais pas ce produit."))
            case .failed(let message): (found, said) = (nil, message)
            }
        }
    }
}

/// The digits under the bars, large over the keyboard. A view of its own: the page's focus does not
/// reach into a sheet.
private struct SteelCodeEntry: View {
    @Binding var code: String
    let search: () -> Void
    @FocusState private var isWriting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("Le code", text: $code, prompt: Text(verbatim: "3017620422003").foregroundStyle(SharpitColor.slate.opacity(0.45)))
                .font(SteelType.fixed(32, weight: .semibold)).monospacedDigit().keyboardType(.numberPad).focused($isWriting).lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 18).frame(minHeight: 64).steelTile(in: .rect(cornerRadius: SharpitRadius.inset))
            Button("Chercher", action: search).buttonStyle(.steelTempered).disabled(code.isEmpty)
        }
        .padding(.horizontal, 24).padding(.top, SharpitSpacing.xl)
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear { isWriting = true }
    }
}
