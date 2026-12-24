import SwiftUI

/// How fresh each muscle is: the body in colours, turned by a finger, then every muscle by its name.
struct SteelMusclesPage: View {
    let store: SteelBodyStore

    @State private var turntable = SteelTurntable(facing: 0.35)
    @AppStorage(SteelHumanShape.key) private var shape = SteelHumanShape.man
    /// The muscle touched on the body.
    @State private var chosen: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var muscles: [V1MuscleFreshnessEntry] { store.muscles.reading?.muscles ?? [] }

    var body: some View {
        SteelLeaf(small: String(localized: "Tes muscles")) {
            sentence.frame(minHeight: 44).padding(.top, 8)
            SteelHuman(muscles: muscles, shape: SteelHumanShape(store.sex, chosen: shape), turntable: turntable, chosen: chosen, canZoom: true) { muscle in
                withAnimation(.snappy) { chosen = muscle == chosen ? nil : muscle }
            }
            .frame(height: 480)
            .background(alignment: .bottom) { SteelFloor() }
            .overlay(alignment: .topTrailing) { turn }
            .padding(.horizontal, -24)
            .padding(.top, 10)
            scale.padding(.top, 18)
            VStack(alignment: .leading, spacing: 0) { list }.padding(.top, 26)
            // Asked by the licence, with what was changed.
            Text("Corps : BodyParts3D, © The Database Center for Life Science, licence CC Attribution 4.0 International, modifié.")
                .font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, 26)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                SteelDayTitle(day: store.muscles.trainingDayId, name: { $0 == TrainingDayId.today() ? String(localized: "Tes muscles") : TrainingDayId.displayName($0) }) { day in
                    Task { await store.muscles.show(day: day) }
                }
            }
        }
        .task { await store.muscles.load() }
        // Santé and the coach speak of the muscles as they are now.
        .onDisappear { Task { await store.muscles.show(day: TrainingDayId.today()) } }
    }

    private var turn: some View {
        Button {
            turntable.face(cos(turntable.angle) > 0 ? .pi - 0.35 : 0.35, atOnce: reduceMotion)
        } label: {
            Label("Retourner", systemImage: "arrow.triangle.2.circlepath").font(SteelType.font(14, weight: .semibold))
                .padding(.horizontal, 14).frame(minHeight: 40).steelGlass(in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 24)
    }

    /// What the colours say.
    private var scale: some View {
        HStack(spacing: 10) {
            Text("Fatigué")
            Capsule().fill(LinearGradient(colors: stride(from: 35, through: 100, by: 13).map { SteelColor.heat(SteelFreshness.heat($0)) }, startPoint: .leading, endPoint: .trailing)).frame(height: 6)
            Text("Frais")
        }
        .font(SteelType.caption).foregroundStyle(SharpitColor.slate)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var sentence: some View {
        if let entry = muscles.first(where: { $0.muscle == chosen }) {
            SteelWordFlow {
                SteelSentence(entry.state == .calibrating ? MuscleFreshnessReadout.name(entry) + "," : "\(MuscleFreshnessReadout.name(entry)), \(entry.freshnessPct) %.", size: 26)
                GlassMenu(entry.state == .calibrating ? String(localized: "pas encore lu") : String(localized: "D’accord ?"), choices: feelings(entry))
            }
        } else if let first = store.tired.first, let muscle = Muscle(rawValue: first.muscle) {
            SteelWordFlow {
                SteelSentence(String(localized: "Ménage"), size: 26)
                GlassMenu(SteelMuscles.said(muscle) + ".", choices: feelings(first))
            }
        } else if store.hasMuscles {
            SteelSentence(String(localized: "Tous tes muscles sont frais."), size: 26)
        } else if case .failed(let message) = store.muscles.phase {
            VStack(alignment: .leading, spacing: 10) {
                SteelWordFlow {
                    SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                    GlassWord(String(localized: "réessayer ?")) { Task { await store.muscles.load() } }
                }
                Text(message).font(SteelType.label).foregroundStyle(SharpitColor.slate)
            }
        } else {
            SteelSentence(String(localized: "Après ta prochaine séance, chaque muscle aura son état ici."), size: 26)
        }
    }

    // MARK: - All of them

    @ViewBuilder
    private var list: some View {
        let known = MuscleFreshnessReadout.ranked(muscles).filter { $0.state != .calibrating }
        if !known.isEmpty {
            Text("Touche un muscle pour dire comment tu le sens").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.bottom, 4)
            ForEach(known) { entry in
                SteelMenu(choices: feelings(entry)) {
                    HStack(spacing: 12) {
                        SteelMuscleSign(entry: entry)
                        SteelItem(name: MuscleFreshnessReadout.name(entry), note: entry.overriddenAt == nil ? nil : String(localized: "selon toi")) {
                            HStack(spacing: 12) {
                                SteelFreshBar(percent: entry.freshnessPct).frame(width: 72)
                                SteelItemValue(text: "\(entry.freshnessPct) %").frame(minWidth: 52, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
    }

    private func feelings(_ entry: V1MuscleFreshnessEntry) -> [SteelChoice] {
        MuscleFreshnessReadout.feelings.map { feeling in
            SteelChoice(title: feeling.label, isChosen: entry.overriddenAt != nil && entry.freshnessPct == feeling.freshnessPct) { say(entry, feeling.freshnessPct) }
        } + (entry.overriddenAt == nil ? [] : [SteelChoice(title: String(localized: "Revenir au calcul"), symbol: "arrow.counterclockwise") { say(entry, nil) }])
    }

    private func say(_ entry: V1MuscleFreshnessEntry, _ percent: Int?) {
        Task { await store.muscles.adjust(muscle: entry.muscle, to: percent) }
    }
}

/// The muscle on its face of the body, framed close in a round tile, on the colour of its freshness: the
/// shipped page's own sign.
struct SteelMuscleSign: View {
    let entry: V1MuscleFreshnessEntry
    private static let side: CGFloat = 44

    var body: some View {
        if let muscle = Muscle(rawValue: entry.muscle) {
            let front = MuscleFreshnessReadout.showsFront(muscle), frame = MuscleFreshnessReadout.frame(of: muscle, front: front)
            let scale = Self.side / (max(frame.width, frame.height) * 1.6)
            MuscleFigure(front: front) { drawn, _ in drawn == muscle ? SteelColor.heat(SteelFreshness.heat(entry.freshnessPct)) : nil }
                .frame(width: 100 * scale, height: 200 * scale)
                .offset(x: Self.side / 2 - frame.midX * scale, y: Self.side / 2 - frame.midY * scale)
                .frame(width: Self.side, height: Self.side, alignment: .topLeading)
                .background(SharpitColor.tile.opacity(0.5))
                .clipShape(.circle)
                .overlay { Circle().strokeBorder(SharpitColor.divider, lineWidth: 1) }
                .accessibilityHidden(true)
        }
    }
}

/// A muscle's freshness as a length, on its colour.
struct SteelFreshBar: View {
    let percent: Int

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(SharpitColor.divider)
            Capsule().fill(SteelColor.heat(SteelFreshness.heat(percent))).frame(width: max(6, proxy.size.width * Double(percent) / 100))
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// The shadow the body stands on.
struct SteelFloor: View {
    var body: some View {
        Ellipse().fill(.black.opacity(0.16)).frame(width: 130, height: 14).blur(radius: 8).accessibilityHidden(true)
    }
}
