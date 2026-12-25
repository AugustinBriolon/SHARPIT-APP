import SwiftUI
import UIKit

/// Between the coach and the other tabs, one page melts into the other: a tab bar only cuts. What was on
/// screen stays as a picture over the new page and leaves, so nothing is seen of a page being laid out.
struct SteelVeil: ViewModifier {
    let tab: ShellTab

    @State private var picture: Picture?
    @State private var isLeaving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Picture: Identifiable {
        let id = UUID()
        let view: UIView
        /// Going to the coach the page steps back; coming home it only clears.
        let stepsBack: Bool
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                if let picture {
                    SteelStill(view: picture.view)
                        .scaleEffect(isLeaving && picture.stepsBack && !reduceMotion ? 0.94 : 1)
                        .opacity(isLeaving ? 0 : 1)
                        // Never over the bar as it folds. Coming home it covers it: the system draws its own one picture late.
                        .mask {
                            VStack(spacing: 0) {
                                Color.black
                                LinearGradient(colors: [.black, picture.stepsBack ? .clear : .black], startPoint: .top, endPoint: .bottom).frame(height: 40)
                                (picture.stepsBack ? Color.clear : .black).frame(height: 96)
                            }
                        }
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                        .id(picture.id)
                }
            }
            .onChange(of: tab) { old, new in
                guard old == .coach || new == .coach, let view = Self.still() else { return }
                let next = Picture(view: view, stepsBack: new == .coach)
                (picture, isLeaving) = (next, false)
                Task {
                    // One frame where the new page stands whole under the old one.
                    try? await Task.sleep(for: .milliseconds(20))
                    // Gone before the coach speaks, or two pages are read at once.
                    withAnimation(.easeOut(duration: next.stepsBack ? 0.24 : 0.16)) { isLeaving = true } completion: {
                        if picture?.id == next.id { picture = nil }
                    }
                }
            }
    }

    /// The screen as it is now, before the change is drawn.
    private static func still() -> UIView? {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return window?.rootViewController?.view.snapshotView(afterScreenUpdates: false)
    }
}

private struct SteelStill: UIViewRepresentable {
    let view: UIView

    func makeUIView(context _: Context) -> UIView { view }
    func updateUIView(_: UIView, context _: Context) {}
}
