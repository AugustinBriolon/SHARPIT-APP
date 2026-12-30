import SwiftUI

/// How the athlete is — active, on a break, injured, sick — answered in one touch: set as it is touched, with
/// no length asked and no button (the athlete's call, 2026-11-21).
struct SteelStatePage: View {
    let store: ActivityStatusStore
    /// A past day set after the fact; nil sets the current state.
    var day: String?
    /// The plan read again after a stop: the page of changes, with what the coach is told.
    let onAdapt: (String) -> Void

    @State private var chosen: ActivityStatusId
    /// Back to « Actif » just now, and the server knows: the week written before the stop is offered again.
    @State private var isBack = false

    init(store: ActivityStatusStore, day: String?, onAdapt: @escaping (String) -> Void = { _ in }) {
        (self.store, self.day, self.onAdapt) = (store, day, onAdapt)
        _chosen = State(initialValue: store.status(on: day) ?? .active)
    }

    var body: some View {
        SteelLeaf(small: day.map { ActivityStatusDate.label(for: $0) } ?? String(localized: "Ton état")) {
            SteelSentence(day == nil ? String(localized: "En ce moment, tu es \(chosen.label.lowercasedFirst).") : String(localized: "Ce jour-là, tu étais \(chosen.label.lowercasedFirst)."), size: 26)
                .contentTransition(.opacity)
                .padding(.top, SharpitSpacing.xs)
            HStack(alignment: .top, spacing: 0) {
                ForEach(ActivityStatusId.allCases, id: \.self, content: ball)
            }
            .padding(.top, SharpitSpacing.lg)
            if isBack {
                SteelSoftButton(String(localized: "Adapter ma semaine"), symbol: "calendar") { onAdapt(String(localized: "Je reprends l’entraînement")) }
                    .padding(.top, SharpitSpacing.lg)
                    .transition(.opacity)
            }
            if case .failed(let message) = store.phase {
                Text(message).font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.md)
            }
        }
        // Read late, or put back by a refused write.
        .onChange(of: store.status(on: day)) { _, status in if let status { withAnimation(.snappy) { chosen = status } } }
        .task { if let day { await store.loadDay(day) } else { await store.loadIfNeeded() } }
    }

    private func ball(_ state: ActivityStatusId) -> some View {
        let isOn = state == chosen
        return Button { set(state) } label: {
            VStack(spacing: 8) {
                Image(systemName: state.symbolName)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(isOn ? .white : SharpitColor.foreground)
                    .frame(width: 66, height: 66)
                    .sharpitGlassControl(in: Circle(), tint: isOn ? state.steelInk.color : nil, fallback: SharpitColor.tile)
                Text(state.label).font(SteelType.font(14, weight: isOn ? .medium : .regular, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func set(_ state: ActivityStatusId) {
        guard state != chosen else { return }
        let isReturn = day == nil && state == .active
        withAnimation(.snappy) { (chosen, isBack) = (state, false) }
        Task {
            if let day { await store.apply(status: state, on: day) } else {
                await store.apply(status: state, retention: .untilModified)
                // Not on a refused write: the week would be written for an athlete still ill.
                if isReturn, store.phase == .ready, chosen == .active { withAnimation(.snappy) { isBack = true } }
            }
        }
    }
}

extension ActivityStatusId {
    var steelInk: SteelInk {
        switch self {
        case .active: .moss
        case .paused: .indigo
        case .injured: .rose
        case .sick: .flame
        }
    }
}
