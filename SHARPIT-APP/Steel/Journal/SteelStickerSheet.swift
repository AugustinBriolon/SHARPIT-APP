import SwiftUI

// What the day can be told with (`docs/adr/0127`): the stickers still on their sheet, the amounts, and what the watch counted.

/// The stickers of one family.
struct SteelStickerFamily: Identifiable {
    enum Kind: CaseIterable { case night, supplements, table, body, own }

    let kind: Kind
    let stickers: [SteelSticker]

    var id: Kind { kind }

    var title: String {
        switch kind {
        case .night: String(localized: "La nuit dernière")
        case .supplements: String(localized: "Tes compléments")
        case .table: String(localized: "À table")
        case .body: String(localized: "Ton corps")
        case .own: String(localized: "À toi")
        }
    }

    /// All that is followed, each thing once, families in the order of the page.
    static func all(night: [JournalTrackable], day: [JournalTrackable], own: [JournalCustomItem]) -> [SteelStickerFamily] {
        func stickers(_ kind: Kind) -> [SteelSticker] {
            switch kind {
            case .night: night.map(SteelSticker.init)
            case .own: own.map(SteelSticker.init)
            case .supplements, .table, .body: day.filter { family(of: $0) == kind }.map(SteelSticker.init)
            }
        }
        return Kind.allCases.map { SteelStickerFamily(kind: $0, stickers: stickers($0)) }
        .filter { !$0.stickers.isEmpty }
    }

    private static func family(of trackable: JournalTrackable) -> Kind {
        // Filed elsewhere by the catalogue, which follows the web's.
        if ["hydration_quality", "intermittent_fasting"].contains(trackable.id) { return .table }
        return switch trackable.category {
        case .complement: .supplements
        case .nutrition: .table
        default: .body
        }
    }

    /// The largest set taken on the same days, in the order given: one touch sticks it whole. Nil until the days kept show it.
    static func together(_ ids: [String], in days: [[String: JournalFactorState]]) -> [String]? {
        let taken = ids.map { id in Set(days.indices.filter { days[$0][id] == .yes }) }
        func isAlike(_ one: Set<Int>, _ other: Set<Int>) -> Bool { Double(one.intersection(other).count) >= 0.85 * Double(one.union(other).count) }
        let sets = taken.indices.filter { taken[$0].count >= 5 }.map { first in ids.indices.filter { taken[$0].count >= 5 && isAlike(taken[first], taken[$0]) } }
        return sets.max { $0.count < $1.count }.flatMap { $0.count > 1 ? $0.map { ids[$0] } : nil }
    }
}

/// A family's stickers, as many a line as fit.
struct SteelStickerSheet: View {
    let family: SteelStickerFamily
    /// Taken on the same days, and not answered yet.
    let together: [SteelSticker]
    let state: (String) -> JournalFactorState
    let set: (String, JournalFactorState) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: SharpitSpacing.xs) {
                SteelHead(title: family.title).frame(maxWidth: .infinity, alignment: .leading)
                if !together.isEmpty {
                    Button { for sticker in together { set(sticker.id, .yes) } } label: {
                        HStack(spacing: 6) {
                            ForEach(together.prefix(4)) { sticker in if case .picture(let emoji) = sticker.face { Text(emoji) } }
                            Text("les \(together.count)").fontWeight(.semibold)
                        }
                        .font(SteelType.note).padding(.horizontal, 14).frame(minHeight: 44).contentShape(.capsule)
                    }
                    .buttonStyle(.plain).steelGlass().transition(.opacity)
                    .accessibilityLabel("Coller \(together.map(\.name).formatted(.list(type: .and)))")
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 130 : 78), spacing: SharpitSpacing.xs, alignment: .top)], spacing: SharpitSpacing.md) {
                ForEach(family.stickers) { sticker in
                    SteelStickerCell(sticker: sticker, state: state(sticker.id)) { set(sticker.id, $0) }
                }
            }
            .padding(.top, SharpitSpacing.sm)
        }
        .padding(.top, SharpitSpacing.xl)
        .animation(SharpitMotion.gated(.smooth(duration: 0.25)), value: together)
    }
}

/// A sticker in its sheet: there to take, gone and leaving its hollow, or struck out. Not answered is not « no ».
private struct SteelStickerCell: View {
    let sticker: SteelSticker
    let state: JournalFactorState
    let set: (JournalFactorState) -> Void
    /// The way off the sheet, from 0 to 1; nil once gone.
    @State private var departure: Double?

    private static let side: CGFloat = 60

    var body: some View {
        Button {
            let next = state.next
            if next == .yes { leave() }
            withAnimation(SharpitMotion.gated(.smooth(duration: 0.25))) { set(next) }
        } label: {
            VStack(spacing: 4) {
                picture.overlay { if let departure { leaving(departure) } }
                .frame(width: Self.side, height: Self.side)
                Text(sticker.name).font(SteelType.font(12, weight: state == .yes ? .semibold : .regular)).foregroundStyle(state == .yes ? Color.primary : SharpitColor.slate)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if state != .yes { Button("Oui", systemImage: "checkmark") { set(.yes) } }
            if state != .no { Button("Non", systemImage: "xmark") { set(.no) } }
            if state != .unset { Button("Retirer ma réponse", systemImage: "arrow.uturn.backward") { set(.unset) } }
        }
        .zIndex(departure == nil ? 0 : 1)
        .accessibilityLabel(sticker.name)
        .accessibilityValue(state == .yes ? String(localized: "Oui") : state == .no ? String(localized: "Non") : String(localized: "pas de réponse"))
        .accessibilityAction(named: "Retirer ma réponse") { set(.unset) }
    }

    @ViewBuilder
    private var picture: some View {
        switch state {
        case .yes: SteelStickerHollow(face: sticker.face, side: Self.side)
        case .no:
            SteelStickerView(face: sticker.face, side: Self.side).saturation(0).opacity(0.3).overlay {
                Path { path in
                    path.move(to: CGPoint(x: 12, y: 48))
                    path.addLine(to: CGPoint(x: 48, y: 12))
                }
                .stroke(SharpitColor.slate, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
        case .unset: SteelStickerView(face: sticker.face, side: Self.side)
        }
    }

    /// Peeled off its sheet, on its way to the page.
    private func leaving(_ far: Double) -> some View {
        SteelStickerView(face: sticker.face, side: Self.side, peel: 0.45 * far, lift: far)
            .scaleEffect(1 + 0.25 * far).offset(x: -6 * far, y: -34 * far).opacity(1 - max(0, far - 0.55) / 0.45)
    }

    private func leave() {
        departure = 0
        withAnimation(SharpitMotion.gated(.easeOut(duration: 0.5))) { departure = 1 } completion: { departure = nil }
    }
}

/// An amount in a round of glass: a drink fills it, the others show their picture.
struct SteelAmountRound: View {
    let name: String
    let emoji: String
    /// The morning's own face, in place of a picture.
    var face: SteelMorningAnswers?
    /// Nil while nothing was said.
    let value: String?
    /// How full it stands, from 0 to 1.
    var level = 0.0
    var drink: [Color] = []
    let action: () -> Void

    private static let side: CGFloat = 62

    var body: some View {
        Button(action: action) {
            VStack(spacing: SharpitSpacing.xs) {
                ZStack {
                    if level > 0, !drink.isEmpty {
                        SteelWave(level: min(0.94, level)).fill(LinearGradient(colors: drink, startPoint: .top, endPoint: .bottom))
                            .overlay { SteelWave(level: min(0.94, level), isLine: true).stroke(.white.opacity(0.55), lineWidth: 1.5) }
                            .clipShape(.circle).transition(.opacity)
                    } else if let face {
                        SteelMorningFace(face).frame(width: 46, height: 46)
                    } else {
                        Text(emoji).font(.system(size: 26))
                    }
                }
                .frame(width: Self.side, height: Self.side).contentShape(.circle).steelGlass(in: .circle)
                VStack(spacing: 0) {
                    if let value {
                        Text(value).font(SteelType.font(16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText())
                    } else {
                        Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(SharpitColor.slate).frame(height: 20)
                    }
                    Text(name).font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .animation(SharpitMotion.gated(.spring(duration: 0.6, bounce: 0.18)), value: level)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(name)
        .accessibilityValue(value ?? String(localized: "pas de réponse"))
        .accessibilityAction(.default, action)
    }
}

/// A drink in its glass, its surface barely moved.
private nonisolated struct SteelWave: Shape {
    var level: Double
    var isLine = false

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let top = rect.maxY - rect.height * level, half = rect.width / 2
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: top))
            path.addQuadCurve(to: CGPoint(x: rect.minX + half, y: top), control: CGPoint(x: rect.minX + half / 2, y: top - 5))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: top), control: CGPoint(x: rect.maxX - half / 2, y: top + 5))
            guard !isLine else { return }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// What the watch counted, stamped rather than stuck: no finger put it there.
struct SteelSeal: View {
    let line: V1JournalAutoChecklistItem

    var body: some View {
        let isDone = line.status == .done, color = isDone ? SteelInk.moss.color : SharpitColor.slate, known = JournalCatalogue.trackable(id: line.id)
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(color.opacity(isDone ? 0.16 : 0.1))
                Circle().strokeBorder(color.opacity(isDone ? 1 : 0.5), lineWidth: 2.4)
                Circle().inset(by: 6).stroke(color.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [1.5, 2.5]))
                // The footprints of the catalogue are black on black at night.
                Text(line.id == "steps_10k" ? "👟" : known?.emoji ?? "✓").font(.system(size: 22)).opacity(isDone ? 1 : 0.5)
            }
            .frame(width: 58, height: 58)
            VStack(spacing: 0) {
                if let value = Self.value(line.detail) { Text(value).font(SteelType.font(14, weight: .semibold)).foregroundStyle(isDone ? Color.primary : SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.7) }
                Text(Self.name(line)).font(SteelType.caption).foregroundStyle(SharpitColor.slate).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.name(line))
        .accessibilityValue([line.detail, isDone ? String(localized: "atteint") : String(localized: "pas atteint")].compactMap(\.self).joined(separator: ", "))
    }

    /// The lines worth a seal: what the watch did not say, or a session that was not done, has nothing to show.
    nonisolated static func holds(_ line: V1JournalAutoChecklistItem) -> Bool {
        line.status == .done || (line.status == .missed && value(line.detail)?.contains(/[1-9]/) == true)
    }

    /// Without the aim the server writes after it: « Pas (objectif) », « Stress sous cible ».
    nonisolated static func name(_ line: V1JournalAutoChecklistItem) -> String {
        switch line.id {
        case "steps_10k": String(localized: "Pas")
        case "stress_ok": String(localized: "Stress")
        case "sleep_target": String(localized: "Sommeil")
        default: line.label.components(separatedBy: " (").first ?? line.label
        }
    }

    /// « 12 207 / 10 000 » : what was done, without what was aimed at.
    nonisolated static func value(_ detail: String?) -> String? {
        detail?.components(separatedBy: " / ").first.flatMap { $0.isEmpty ? nil : $0 }
    }
}
