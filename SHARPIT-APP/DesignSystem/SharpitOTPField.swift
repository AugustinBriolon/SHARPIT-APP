import SwiftUI

/// A one-time code typed into a row of boxes, one digit each, as the system's own sign-in sheets do.
///
/// One hidden field takes the keyboard, the paste and the code the keyboard offers from Mail or
/// Messages (`.oneTimeCode`); the boxes only draw what it holds. Full, it calls `onComplete` once.
/// `failures` counts the codes refused: each one shakes the row (the caller clears the code).
struct SharpitOTPField: View {
    @Binding var code: String
    var length = SharpitOTPReadout.defaultLength
    var failures = 0
    var onComplete: () -> Void = {}

    @FocusState private var isFocused: Bool
    @State private var shake: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .sharpitKeyboard(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($isFocused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(width: 1, height: 1)
                .opacity(0.02)
                .accessibilityHidden(true)
            boxes
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .modifier(ShakeEffect(travel: shake))
        .onAppear { isFocused = true }
        .onChange(of: code) { old, new in
            let clean = SharpitOTPReadout.sanitized(new, length: length)
            if clean != new { code = clean; return }
            if SharpitOTPReadout.isComplete(clean, length: length), !SharpitOTPReadout.isComplete(old, length: length) {
                onComplete()
            }
        }
        .onChange(of: failures) { _, _ in
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Code de vérification"))
        .accessibilityValue(String(localized: "\(code.count) chiffres sur \(length)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { isFocused = true }
    }

    private var boxes: some View {
        HStack(spacing: 8) {
            ForEach(0..<length, id: \.self) { index in
                let digits = Array(code)
                let isActive = isFocused && index == min(digits.count, length - 1)
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(isActive ? SharpitColor.foreground : SharpitColor.divider, lineWidth: isActive ? 1.5 : 1)
                    if index < digits.count {
                        Text(String(digits[index]))
                            .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title2, digits: true))
                            .foregroundStyle(SharpitColor.foreground)
                            .transition(.opacity.combined(with: .scale(scale: 0.8)))
                    } else if isActive {
                        OTPCaret(blinks: !reduceMotion)
                    }
                }
                .frame(maxWidth: 52)
                .frame(height: 60)
            }
        }
        .animation(SharpitMotion.selection, value: code)
        .frame(maxWidth: .infinity)
    }
}

/// What the field accepts and when it is full — kept apart from the view to be tested.
nonisolated enum SharpitOTPReadout {
    static let defaultLength = 6

    /// Digits only, the first `length` of them: a pasted « 123 456 » or « Code : 123456 » still fits.
    static func sanitized(_ text: String, length: Int = defaultLength) -> String {
        String(text.filter(\.isASCIIDigit).prefix(length))
    }

    static func isComplete(_ text: String, length: Int = defaultLength) -> Bool {
        text.count == length && text.allSatisfy(\.isASCIIDigit)
    }
}

nonisolated private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

private struct OTPCaret: View {
    let blinks: Bool
    @State private var isOn = true

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(SharpitColor.foreground)
            .frame(width: 2, height: 28)
            .opacity(isOn ? 1 : 0)
            .onAppear {
                guard blinks else { return }
                withAnimation(.easeInOut(duration: 0.5).repeatForever()) { isOn = false }
            }
    }
}

/// A short side-to-side shake, three swings, settling where it started.
private struct ShakeEffect: GeometryEffect {
    var travel: CGFloat
    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(travel * .pi * 6), y: 0))
    }
}
