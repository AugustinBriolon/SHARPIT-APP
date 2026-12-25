import SwiftUI

/// A piece of a page evaluated on its own: what is read inside redraws it alone, not what holds it.
struct SteelDeferred<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View { content() }
}

/// A value under the finger, read only where it is drawn: held as a page's own state, each move of the
/// finger rebuilt the page.
@Observable
final class SteelHeld<Value> {
    var value: Value?
}
