import SwiftUI

extension View {
    /// Something to write or to choose: the system's sheet, over the tab, with its own way out.
    func steelSheet<Item: Identifiable, Page: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder page: @escaping (Item) -> Page) -> some View {
        sheet(item: item, onDismiss: onDismiss) { item in SteelSheetRoot { page(item) } }
    }

    func steelSheet<Page: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder page: @escaping () -> Page) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) { SteelSheetRoot(page: page) }
    }

    /// Something to read: pushed in the tab, or in the sheet it was asked from.
    func steelPush<Item: Hashable, Page: View>(item: Binding<Item?>, @ViewBuilder page: @escaping (Item) -> Page) -> some View {
        modifier(SteelPush(item: item, page: page))
    }

    /// The head of a page that is not a `SteelLeaf`: its name, whether it is a key session, what else can be
    /// done with it, and what it hands the coach.
    func steelBar(_ title: String, isKey: Bool = false, choices: [SteelChoice] = [], openCoach: (() -> Void)? = nil) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isKey {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 6) {
                            Text(title).font(SteelType.font(16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            Image(systemName: "key.fill").font(.system(size: 11, weight: .semibold)).rotationEffect(.degrees(-45)).foregroundStyle(SharpitColor.slate)
                                .accessibilityLabel("séance clé")
                        }
                    }
                }
                if !choices.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { SteelMore(choices: choices) }
                }
            }
            .modifier(SteelTalksOf(openCoach: openCoach))
    }
}

/// What the page on screen is about: the coach's button in the bar takes it along, so no page needs a
/// second one.
final class SteelSubjects {
    fileprivate var pages: [SteelSubject] = []

    /// Opens the coach on the page on screen; nil where the page is about nothing in particular.
    var open: (() -> Void)? { pages.last?.open }
}

private final class SteelSubject {
    var open: (() -> Void)?
}

private struct SteelTalksOf: ViewModifier {
    let openCoach: (() -> Void)?
    @State private var subject = SteelSubject()
    @Environment(\.steelSubjects) private var subjects

    func body(content: Content) -> some View {
        // Kept fresh as the page turns to another day.
        let _ = (subject.open = openCoach)
        content
            .onAppear {
                guard let subjects, openCoach != nil else { return }
                subjects.pages.removeAll { $0 === subject }
                subjects.pages.append(subject)
            }
            .onDisappear { subjects?.pages.removeAll { $0 === subject } }
            .toolbar {
                // In a sheet the bar is out of reach.
                if subjects == nil, let openCoach {
                    ToolbarItem(placement: .topBarTrailing) { Button("En parler au coach", systemImage: SteelKnot.symbol, action: openCoach).tint(Color(red: 0.05, green: 0.70, blue: 0.36)) }
                }
            }
    }
}

/// Pushes a page in a tab. A tab has one path, which holds its pages whoever asked for them: mixed with
/// the system's own `navigationDestination(item:)`, the way back skipped a page.
final class SteelPusher {
    struct Page: Hashable {
        let id: AnyHashable
        let view: AnyView

        static func == (left: Page, right: Page) -> Bool { left.id == right.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    var push: (Page) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Nil in a sheet, which keeps its own pages.
    @Entry var steelPusher: SteelPusher?
    /// Nil in a sheet too, over the bar.
    @Entry var steelSubjects: SteelSubjects?
}

private struct SteelPush<Item: Hashable, Page: View>: ViewModifier {
    @Binding var item: Item?
    @ViewBuilder let page: (Item) -> Page
    @Environment(\.steelPusher) private var pusher

    func body(content: Content) -> some View {
        if let pusher {
            content.onChange(of: item, initial: true) { _, asked in
                guard let asked else { return }
                pusher.push(.init(id: AnyHashable(asked), view: AnyView(page(asked))))
                item = nil
            }
        } else {
            content.navigationDestination(item: $item, destination: page)
        }
    }
}

struct SteelSheetRoot<Page: View>: View {
    var detents: Set<PresentationDetent> = [.large]
    @ViewBuilder let page: () -> Page
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            page().toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer", systemImage: "xmark") { dismiss() } }
            }
        }
        .environment(\.steelPusher, nil)
        .environment(\.steelSubjects, nil)
        .tint(SharpitColor.foreground)
        .presentationDetents(detents)
    }
}

extension Binding {
    /// The pages of one list that open one way, the others left alone.
    func only<Item>(_ isOne: @escaping (Item) -> Bool) -> Binding<Item?> where Value == Item? {
        Binding<Item?>(
            get: { wrappedValue.flatMap { isOne($0) ? $0 : nil } },
            set: { next in if next != nil || wrappedValue.map(isOne) == true { wrappedValue = next } }
        )
    }
}
