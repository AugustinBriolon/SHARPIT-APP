import SwiftUI

/// Who comes first for each kind of data: a list to put in order for each kind two linked sources feed
/// (`docs/adr/0106`). Saved as a row is dropped.
struct SteelSourceOrderPage: View {
    let store: SourcePrefsStore

    var body: some View {
        SteelLeaf(small: String(localized: "Ordre des sources")) {
            SteelSentence(String(localized: "La première fait foi, les suivantes comblent ses trous."), size: 26).padding(.top, SharpitSpacing.xs)
            ForEach(store.orderable) { sourceClass in
                SteelHead(title: sourceClass.label).padding(.top, SharpitSpacing.xl).padding(.bottom, 2)
                SteelSourceRanking(sourceClass: sourceClass, saved: store.ranking(in: sourceClass)) { order in
                    Task { await store.setOrder(order, in: sourceClass.id) }
                }
            }
        }
    }
}

private struct SteelSourceRanking: View {
    let sourceClass: V1SourceClass
    let saved: SourceRanking
    let keep: ([String]) -> Void

    private struct Line: Identifiable { let id: String }

    @State private var rows: [String]
    @State private var isHolding = false
    @Environment(\.dynamicTypeSize) private var typeSize

    init(sourceClass: V1SourceClass, saved: SourceRanking, keep: @escaping ([String]) -> Void) {
        (self.sourceClass, self.saved, self.keep) = (sourceClass, saved, keep)
        _rows = State(initialValue: saved.rows)
    }

    private var rowHeight: CGFloat { typeSize.isAccessibilitySize ? 132 : 64 }
    private var ranking: SourceRanking { SourceRanking(rows: rows) }

    var body: some View {
        SteelDragColumn(
            items: rows.map(Line.init), rowHeight: rowHeight, name: { $0.id == SourceRanking.cut ? nil : name($0.id) },
            move: { from, to in rows.insert(rows.remove(at: from), at: to) },
            lifted: { isHolding = true },
            dropped: {
                isHolding = false
                keep(ranking.read)
            }
        ) { line in
            if line.id == SourceRanking.cut { cut } else { source(line.id) }
        } below: { _ in EmptyView() }
        // The server's word, or the order put back when it was refused; never under the finger.
        .onChange(of: saved) { _, saved in if !isHolding { withAnimation(.smooth) { rows = saved.rows } } }
    }

    private func source(_ id: String) -> some View {
        let place = ranking.read.firstIndex(of: id)
        return HStack(spacing: 14) {
            Text(place.map { "\($0 + 1)" } ?? "").font(SteelType.row).monospacedDigit().frame(minWidth: 16)
            Group {
                if let logo = ProviderLogo.Provider(integrationId: id) { ProviderLogo(provider: logo) } else { SteelEngraving(mark: .symbol("link"), size: 28) }
            }
            .frame(minWidth: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(name(id)).font(SteelType.row).tracking(-0.4)
                Text(SourceRankReadout.effect(of: id, at: place, in: sourceClass.id)).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
            }
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .opacity(place == nil ? 0.55 : 1)
        .frame(height: rowHeight)
        // On to the edge, under the handle.
        .overlay(alignment: .bottom) { CliniqueDivider().padding(.trailing, -42) }
        .accessibilityElement(children: .combine)
    }

    /// Shown while a row is held, or when something stands under it.
    private var cut: some View {
        let isShown = isHolding || !ranking.unread.isEmpty
        return Text(ranking.unread.isEmpty ? String(localized: "Glisse sous cette ligne pour ne plus la lire") : String(localized: "Non lues"))
            .font(SteelType.note).foregroundStyle(SharpitColor.slate).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 0, alignment: .bottomLeading)
            .padding(.bottom, isShown ? 8 : 0)
            .frame(height: isShown ? rowHeight : 0, alignment: .bottom)
            .clipped()
            .overlay(alignment: .bottom) { if isShown { CliniqueDivider() } }
            .opacity(isShown ? 1 : 0)
            .accessibilityHidden(!isShown)
    }

    private func name(_ id: String) -> String { sourceClass.providers.first { $0.id == id }?.name ?? id }
}
