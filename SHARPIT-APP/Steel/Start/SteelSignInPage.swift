import SwiftUI

/// The account: Apple, Google, or an e-mail and the code it receives, in six milled slots.
struct SteelSignInPage: View {
    /// Why an account is asked for, when the first questions ask for it; nil when the athlete already has one.
    var reason: String?
    @State var flow = SteelSignInFlow()

    @FocusState private var isWriting: Bool
    @State private var showsPassword = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SteelKnot(size: 76, isStill: true).padding(.leading, -8)
                SteelSentence(title, size: 34).padding(.top, 14).accessibilityAddTraits(.isHeader)
                Text(small).font(SteelType.label).opacity(0.82).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                Group {
                    switch flow.step {
                    case .start: ways
                    case .code: proof
                    case .password: secret
                    }
                }
                .padding(.top, 28)
                if let said = flow.error ?? flow.note { Text(said).font(SteelType.label).fixedSize(horizontal: false, vertical: true).padding(.top, 18).transition(.opacity) }
            }
            .steelColumn()
            .padding(.top, 34)
            .padding(.bottom, 24)
            .animation(.smooth(duration: 0.3), value: flow.step)
            .animation(.smooth(duration: 0.2), value: flow.error)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle) }
                .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Fermer")
                .padding(.trailing, 24).padding(.top, 24)
        }
        .steelPage()
        .presentationDetents([.fraction(0.72), .large])
        .onChange(of: flow.isDone) { _, isDone in if isDone { dismiss() } }
    }

    private var title: String {
        switch flow.step {
        case .start: reason == nil ? String(localized: "Te revoilà.") : String(localized: "Garde ta semaine.")
        case .code: String(localized: "Le code reçu")
        case .password: String(localized: "Ton mot de passe")
        }
    }

    private var small: String {
        switch flow.step {
        case .start: reason ?? String(localized: "Ton plan t’attend.")
        case .code(let email): String(localized: "Envoyé à \(email)")
        case .password(let email): String(localized: "Pour \(email)")
        }
    }

    private var ways: some View {
        VStack(spacing: 12) {
            // Drawn by their owners, as Apple and Google ask.
            SharpitAppleSignInButton { Task { await flow.apple() } }
            SharpitGoogleSignInButton { Task { await flow.google() } }
            HStack(spacing: 12) {
                Image(systemName: "envelope").font(.system(size: 18)).accessibilityHidden(true)
                TextField("E-mail", text: $flow.email, prompt: Text("Ou ton e-mail").foregroundStyle(SteelColor.prompt))
                    .font(SteelType.row)
                    .keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.continue)
                    .onSubmit { Task { await flow.sendEmail() } }
                Button { Task { await flow.sendEmail() } } label: { arrow }
                    .buttonStyle(.plain).disabled(flow.email.isEmpty).accessibilityLabel("Recevoir un code")
            }
            .padding(.leading, 20).padding(.trailing, 6)
            .frame(minHeight: 60)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .disabled(flow.isBusy)
    }

    @ViewBuilder
    private var arrow: some View {
        ZStack {
            if flow.isBusy { ProgressView() } else { Image(systemName: "arrow.right").font(.system(size: 18, weight: .semibold)).opacity(flow.email.isEmpty ? 0.4 : 1) }
        }
        .frame(width: 48, height: 48).contentShape(.circle)
    }

    private var proof: some View {
        VStack(alignment: .leading, spacing: 24) {
            SteelCodeSlots(code: $flow.code, refusals: flow.refusals, isProven: flow.isProven) { Task { await flow.checkCode() } }
                .disabled(flow.isBusy)
            SteelButtonFlow {
                SteelSoftButton(String(localized: "Renvoyer")) { Task { await flow.sendAgain() } }
                if flow.canUsePassword { SteelSoftButton(String(localized: "Mot de passe")) { flow.usePassword() } }
                SteelSoftButton(String(localized: "Changer d’e-mail")) { flow.changeEmail() }
            }
            .disabled(flow.isBusy)
        }
    }

    private var secret: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 4) {
                Group {
                    if showsPassword {
                        TextField("Mot de passe", text: $flow.password, prompt: Text("Mot de passe").foregroundStyle(SteelColor.prompt))
                    } else {
                        SecureField("Mot de passe", text: $flow.password, prompt: Text("Mot de passe").foregroundStyle(SteelColor.prompt))
                    }
                }
                .font(SteelType.row).textContentType(.password).textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($isWriting).submitLabel(.go)
                .onSubmit { Task { await flow.checkPassword() } }
                Button {
                    showsPassword.toggle()
                    isWriting = true // the field changed, and its focus with it
                } label: {
                    Image(systemName: showsPassword ? "eye.slash" : "eye").font(.system(size: 17)).frame(width: 48, height: 48).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showsPassword ? "Masquer le mot de passe" : "Afficher le mot de passe")
            }
            .padding(.leading, 20).padding(.trailing, 6)
            .frame(minHeight: 60)
            .glassEffect(.regular.interactive(), in: .capsule)
            .onAppear { isWriting = true }
            Button { Task { await flow.checkPassword() } } label: { if flow.isBusy { ProgressView() } else { Text("Se connecter") } }
                .buttonStyle(.steelTempered).disabled(flow.password.isEmpty || flow.isBusy)
            SteelButtonFlow {
                SteelSoftButton(String(localized: "Recevoir un code")) { Task { await flow.useCode() } }
                SteelSoftButton(String(localized: "Changer d’e-mail")) { flow.changeEmail() }
            }
            .disabled(flow.isBusy)
        }
    }
}

/// Small buttons one after the other, on as many lines as they need.
struct SteelButtonFlow<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { SteelWordFlow { content }.frame(maxWidth: .infinity, alignment: .leading) }
}

/// Six slots milled in the plate, one digit in each. One hidden field takes the keyboard, a paste, and the
/// code the keyboard offers.
struct SteelCodeSlots: View {
    @Binding var code: String
    let refusals: Int
    let isProven: Bool
    let complete: () -> Void

    @FocusState private var isWriting: Bool
    @State private var shake = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            TextField("", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode).focused($isWriting)
                .foregroundStyle(.clear).tint(.clear).frame(width: 1, height: 1).opacity(0.02).accessibilityHidden(true)
            HStack(spacing: 9) { ForEach(0..<SharpitOTPReadout.defaultLength, id: \.self, content: slot) }
        }
        .contentShape(.rect)
        .onTapGesture { isWriting = true }
        .modifier(SteelShake(travel: shake))
        .onAppear { isWriting = true }
        .onChange(of: code) { old, new in
            let clean = SharpitOTPReadout.sanitized(new)
            if clean != new { return code = clean }
            if SharpitOTPReadout.isComplete(clean), !SharpitOTPReadout.isComplete(old) { complete() }
        }
        .onChange(of: refusals) { if !reduceMotion { withAnimation(.linear(duration: 0.4)) { shake += 1 } } }
        .accessibilityElement()
        .accessibilityLabel("Code de vérification")
        .accessibilityValue("\(code.count) chiffres sur \(SharpitOTPReadout.defaultLength)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isWriting = true }
    }

    private func slot(_ index: Int) -> some View {
        let digits = Array(code)
        return ZStack {
            SteelSlot(isNext: isWriting && index == digits.count, heat: isProven ? 0.98 : nil)
            if index < digits.count {
                Text(verbatim: String(digits[index])).font(.custom(SteelType.family, fixedSize: 30).weight(.medium))
                    .foregroundStyle(isProven ? .white : .primary)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 66)
        .animation(.snappy(duration: 0.18), value: code)
        .animation(.easeOut(duration: 0.4).delay(Double(index) * 0.03), value: isProven)
    }
}

/// A place milled in the plate.
struct SteelSlot: View {
    var isNext = false
    var heat: Double?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        shape
            .fill(LinearGradient(colors: isDark ? [Color(steel: 0x16191D), Color(steel: 0x2A2F35)] : [Color(steel: 0xB9BFC5), Color(steel: 0xDFE3E6)], startPoint: .top, endPoint: .bottom))
            .overlay { if let heat { shape.fill(SteelColor.heat(heat)) } }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [.black.opacity(isNext ? 0.85 : 0.45), .white.opacity(isDark ? 0.3 : 0.8)], startPoint: .top, endPoint: .bottom),
                    lineWidth: isNext ? 2 : 1.2
                )
            }
    }
}

private struct SteelShake: GeometryEffect {
    var travel: Double
    var animatableData: Double {
        get { travel }
        set { travel = newValue }
    }

    func effectValue(size _: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(travel * .pi * 6), y: 0))
    }
}
