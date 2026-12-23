import AVFoundation
import SwiftUI

/// The barcode read in a window cut in the steel; what it names comes under it, one touch from the meal.
struct SteelScanPage: View {
    let store: SteelFoodStore
    let meal: FoodLogMeal
    let back: String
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
    @Namespace private var doors
    @Environment(\.openURL) private var openURL

    private enum Leaf: Identifiable, Hashable {
        case portion(V1FoodProduct), create

        var id: Self { self }
    }

    var body: some View {
        SteelLeaf(small: SteelFoodWords.meal(meal), back: back) {
            SteelSentence(String(localized: "Vise le code-barres."), size: 26).padding(.top, 8)
            window.padding(.top, 16)
            result.padding(.top, 18)
            HStack(spacing: 10) {
                if isAllowed == true {
                    SteelSoftButton(isLit ? String(localized: "Éteindre") : String(localized: "Lampe"), symbol: isLit ? "flashlight.off.fill" : "flashlight.on.fill") { if BarcodeScannerView.setTorch(!isLit) { isLit.toggle() } }
                }
                SteelSoftButton(String(localized: "Taper le code")) { isTyping = true }
                    .steelPopover(isPresented: $isTyping) {
                        VStack(spacing: 0) {
                            SteelTextPanel(prompt: String(localized: "Les chiffres sous les barres"), text: $code, keyboard: .numberPad)
                            Button("Chercher") {
                                isTyping = false
                                if let typed = FoodBarcode.normalized(code) { Task { await look(typed) } } else { said = String(localized: "Ce code n’a pas le bon nombre de chiffres.") }
                            }
                            .buttonStyle(.steelCold).padding([.horizontal, .bottom], 16)
                        }
                    }
            }
            .padding(.top, 20)
        }
        .fullScreenCover(item: $leaf) { leaf in
            Group {
                switch leaf {
                case .portion(let product): SteelPortionPage(store: store, subject: .product(product), meal: meal, back: String(localized: "Scanner"), onAdded: onAdded)
                case .create: SteelOwnFoodPage(store: store, food: nil, name: "", meal: meal, back: String(localized: "Scanner"), onAdded: onAdded)
                }
            }
            .navigationTransition(.zoom(sourceID: leaf, in: doors))
        }
        .task { isAllowed = BarcodeScannerView.isSupported ? await AVCaptureDevice.requestAccess(for: .video) : false }
    }

    private var window: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 34, style: .continuous).fill(Color(steel: 0x15181C))
            // Out of sight under a page opened from here, the camera rests.
            if isAllowed == true, leaf == nil {
                GeometryReader { proxy in
                    BarcodeScannerView(aim: CGRect(origin: .zero, size: proxy.size).insetBy(dx: 24, dy: proxy.size.height * 0.22)) { code in Task { await look(code) } }
                }
                .clipShape(.rect(cornerRadius: 34))
            } else if isAllowed == false {
                VStack(spacing: 14) {
                    Text("L’appareil photo n’est pas autorisé.").font(SteelType.label).foregroundStyle(.white)
                    if BarcodeScannerView.isSupported {
                        SteelSoftButton(String(localized: "Ouvrir Réglages")) { if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) } }
                    }
                }
                .padding(20)
            }
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.black.opacity(0.7), .white.opacity(0.6)], startPoint: .top, endPoint: .bottom), lineWidth: 1.4).allowsHitTesting(false)
        }
        .frame(height: 380)
    }

    @ViewBuilder
    private var result: some View {
        if let found {
            let grams = store.usualGrams(of: found), part = FoodPortion.nutrients(of: found, grams: grams)
            SteelFoodRow(name: found.name, note: "\(SteelFoodWords.grams(grams)), \(SteelFoodWords.kcal(part.kcal)) kcal, \(SteelFoodWords.whole(part.protein)) " + SteelMacros.Kind.protein.of) {
                SteelPlus(name: found.name) {
                    store.add(found, grams: grams, to: meal)
                    onAdded(found.name)
                }
            }
            .onTapGesture { leaf = .portion(found) }
            .accessibilityAction(named: "Choisir la portion") { leaf = .portion(found) }
            .matchedTransitionSource(id: Leaf.portion(found), in: doors)
        } else if isLooking {
            Text("Je cherche").font(SteelType.label).opacity(0.82)
        } else if let said {
            VStack(alignment: .leading, spacing: 10) {
                Text(said).font(SteelType.label).opacity(0.86)
                SteelSoftButton(String(localized: "Créer cet aliment"), symbol: "plus") { leaf = .create }.matchedTransitionSource(id: Leaf.create, in: doors)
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
