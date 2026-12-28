import SwiftUI

// What the app gives back when the athlete does something (the athlete's call, 2026-11-29): a seal
// when an answer is saved and a felt double tap with it. Figures show at once: counting them up
// read as a gimmick (2026-11-29).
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
            withAnimation(SharpitMotion.gated(.spring(duration: 0.35, bounce: 0))) { landed = true }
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
