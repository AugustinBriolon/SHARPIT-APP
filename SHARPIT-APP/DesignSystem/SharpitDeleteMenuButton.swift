import SwiftUI

/// A destructive action inside a menu or context menu, its glyph as red as its title. The system
/// draws a destructive title in its own red and a menu's icons as templates in the app's tint,
/// ignoring any SwiftUI colour: the glyph goes in already tinted (`alwaysOriginal`), in the
/// system's red — the house red beside the system's read as two reds (the athlete's remark,
/// 2026-11-28). Every destructive menu line goes through here, so none drifts.
struct SharpitDeleteMenuButton: View {
    var title: String = String(localized: "Supprimer")
    var symbol: String = "trash"
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            Label {
                Text(title)
            } icon: {
                Image(uiImage: Self.glyph(symbol))
            }
        }
    }

    static func glyph(_ symbol: String) -> UIImage {
        (UIImage(systemName: symbol) ?? UIImage()).withTintColor(.systemRed, renderingMode: .alwaysOriginal)
    }
}

/// The words of a destructive button laid in a page, their glyph in the same red. Drawn by hand: in a
/// list, a `Label` gives its icon the row's tint and leaves only the title red.
struct SharpitDeleteLabel: View {
    var title: String = String(localized: "Supprimer")
    var symbol: String = "trash"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).imageScale(.medium).accessibilityHidden(true)
            Text(title)
        }
        .foregroundStyle(SharpitColor.destructive)
    }
}

/// Destructive list swipe. Same RootView tint leak paints the trash green on a non-red chip;
/// pinning `.tint(destructive)` restores white glyph on red background.
struct SharpitSwipeDeleteButton: View {
    var title: String = String(localized: "Supprimer")
    var systemImage: String = "trash"
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            Label(title, systemImage: systemImage)
        }
        .tint(SharpitColor.destructive)
    }
}
