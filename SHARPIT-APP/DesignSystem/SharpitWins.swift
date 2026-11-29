import SwiftUI

// What the app gives back when the athlete does something (the athlete's call, 2026-11-29): a seal
// when an answer is saved, a figure that counts up when a page opens, a felt double tap with both.
// Motion stays short and settles without a bounce; Reduce Motion keeps the seal, drops the travel.

/// A check in an ink disc, arriving in the middle of the sheet once an answer is saved: it grows
/// from 0.6 on a spring, the success haptic plays with it, then the sheet goes.
struct SharpitDoneSeal: View {
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(SharpitColor.foreground)
            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(SharpitColor.primaryForeground)
                .scaleEffect(landed ? 1 : 0.4)
        }
        .frame(width: 84, height: 84)
        .scaleEffect(landed || reduceMotion ? 1 : 0.6)
        .opacity(landed ? 1 : 0)
        .accessibilityLabel(String(localized: "Enregistré"))
        .onAppear {
            SharpitHaptics.play(.success)
            withAnimation(.spring(duration: 0.35, bounce: 0)) { landed = true }
        }
    }
}

extension View {
    /// Lays the seal over the view while `isShown`, the content dimmed behind it.
    func sharpitDoneSeal(_ isShown: Bool) -> some View {
        overlay {
            if isShown {
                ZStack {
                    SharpitColor.card.opacity(0.7).ignoresSafeArea()
                    SharpitDoneSeal()
                }
                .transition(.opacity)
            }
        }
        .animation(SharpitMotion.fade, value: isShown)
    }
}

/// How long the seal stays before the sheet closes: long enough to be seen, short enough not to wait.
enum SharpitWinTiming {
    static let seal: Duration = .milliseconds(650)
}

/// A figure read as it arrives: its leading number counts up from zero the first time it shows
/// (« 5 150 kg », « 154 »), the rest of the text as written. A figure with no number to count
/// (« 4'41" », « 58 min ») shows at once.
struct SharpitCountUpText: View {
    let text: String
    @State private var progress: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let number = SharpitCountUp.number(in: text) {
                CountingText(target: number, progress: progress)
            } else {
                Text(text)
            }
        }
        .onAppear {
            guard !reduceMotion else { progress = 1; return }
            withAnimation(.easeOut(duration: 0.7)) { progress = 1 }
        }
        .accessibilityLabel(text)
    }
}

private struct CountingText: View, Animatable {
    let target: Int
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Text(SharpitCountUp.format(Int((Double(target) * progress).rounded())))
    }
}

nonisolated enum SharpitCountUp {
    /// The whole number a figure is, « 5 150 » or « 154 »; nil when it is anything else (a clock,
    /// a decimal, a word).
    static func number(in text: String) -> Int? {
        let digits = text.filter { !$0.isWhitespace && $0 != "\u{202F}" && $0 != "\u{00A0}" }
        guard !digits.isEmpty, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber) else { return nil }
        return Int(digits)
    }

    /// « 5 150 », grouped as the app groups thousands.
    static func format(_ value: Int) -> String {
        value.formatted(.number.locale(AppLanguage.locale))
    }
}
