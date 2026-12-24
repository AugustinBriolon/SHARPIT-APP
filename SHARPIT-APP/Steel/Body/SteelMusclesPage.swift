import SwiftUI

/// Which muscles still have to recover: warm on the figure, named beside it, then all of them.
struct SteelMusclesPage: View {
    let store: SteelBodyStore

    @State private var isTurned = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let tired = store.tired
        SteelLeaf(small: String(localized: "Tes muscles")) {
            sentence(tired).padding(.top, 8)
            VStack(spacing: 0) {
                SteelBodyFigure(heat: .levels(SteelMuscles.heat(of: tired)), turned: { if !isTurned { withAnimation(.easeOut(duration: 0.25)) { isTurned = true } } })
                    .overlay { if !typeSize.isAccessibilitySize { callouts(tired).opacity(isTurned ? 0 : 1) } }
                    .frame(height: 440)
                Text("Tourne-le du doigt").font(SteelType.note).foregroundStyle(SharpitColor.slate)
            }
            .padding(.top, 6)
            list.padding(.top, 22)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                SteelDayTitle(day: store.muscles.trainingDayId, name: { $0 == TrainingDayId.today() ? String(localized: "Tes muscles") : TrainingDayId.displayName($0) }) { day in
                    Task { await store.muscles.show(day: day) }
                }
            }
        }
        .task { await store.muscles.load() }
        // Corps and the coach speak of the muscles as they are now.
        .onDisappear { Task { await store.muscles.show(day: TrainingDayId.today()) } }
    }

    @ViewBuilder
    private func sentence(_ tired: [V1MuscleFreshnessEntry]) -> some View {
        if let first = tired.first, let muscle = Muscle(rawValue: first.muscle) {
            SteelWordFlow {
                SteelSentence(String(localized: "Ménage"), size: 26)
                GlassMenu(SteelMuscles.said(muscle) + ".", choices: feelings(first))
            }
        } else if store.hasMuscles {
            SteelSentence(String(localized: "Tous tes muscles sont frais."), size: 26)
        } else if case .failed(let message) = store.muscles.phase {
            SteelWordFlow {
                SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 26)
                GlassWord(String(localized: "réessayer ?")) { Task { await store.muscles.load() } }
            }
            Text(message).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, 10)
        } else {
            SteelSentence(String(localized: "Après ta prochaine séance, chaque muscle aura son état ici."), size: 26)
        }
    }

    // MARK: - Beside the figure

    private struct Callout: Identifiable {
        let id: SteelMuscles.Part
        let name: String
        let percent: Int
    }

    /// The most tired muscle of each part, three parts at most.
    private static func callouts(_ tired: [V1MuscleFreshnessEntry]) -> [Callout] {
        tired.reduce(into: [Callout]()) { said, entry in
            guard said.count < 3, let muscle = Muscle(rawValue: entry.muscle), let part = SteelMuscles.parts(of: muscle).last, !said.contains(where: { $0.id == part }) else { return }
            said.append(Callout(id: part, name: MuscleFreshnessReadout.name(entry), percent: entry.freshnessPct))
        }
    }

    /// One a side, each on a line that ends on its muscle.
    private func callouts(_ tired: [V1MuscleFreshnessEntry]) -> some View {
        GeometryReader { proxy in
            let size = proxy.size, lens = SteelBodyFigure.lens(size)
            let seats: [(callout: Callout, place: CGPoint, isRight: Bool)] = Self.callouts(tired).map { callout in
                let places = ["LEFT", "RIGHT"].map { side in lens.place(Self.seat(callout.id, side: side), turned: 0, in: size) }.sorted { $0.x < $1.x }
                let isRight = callout.id != .thigh
                return (callout, isRight ? places[1] : places[0], isRight)
            }
            ForEach(seats, id: \.callout.id) { seat in
                let edge = seat.isRight ? size.width - 92 : 92
                Path { path in
                    path.move(to: seat.place)
                    path.addLine(to: CGPoint(x: edge, y: seat.place.y))
                }
                .stroke(SharpitColor.foreground.opacity(0.45), lineWidth: 1)
                VStack(alignment: seat.isRight ? .leading : .trailing, spacing: 0) {
                    Text("\(seat.callout.percent) %").font(SteelType.font(22, weight: .medium)).tracking(-0.6)
                    Text(seat.callout.name).font(SteelType.caption).foregroundStyle(SharpitColor.slate).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(width: 84, alignment: seat.isRight ? .leading : .trailing)
                .position(x: seat.isRight ? size.width - 42 : 42, y: seat.place.y + 8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func seat(_ part: SteelMuscles.Part, side: String) -> SIMD3<Float> {
        let name = switch part {
        case .torso: "Pectoraux"
        case .hips: "Hanche"
        case .thigh: "Cuisse"
        case .shin: "Tibia"
        case .upperArm: "Bras"
        case .forearm: "Poignet"
        }
        return SteelBodySpot(part: name, side: side).position(on: SteelExerciseFigure.standing)
    }

    // MARK: - All of them

    @ViewBuilder
    private var list: some View {
        let known = MuscleFreshnessReadout.ranked(store.muscles.reading?.muscles ?? []).filter { $0.state != .calibrating }
        if !known.isEmpty {
            Text("Touche un muscle pour dire comment tu le sens").font(SteelType.note).foregroundStyle(SharpitColor.slate).padding(.bottom, 4)
            ForEach(known) { entry in
                SteelMenu(choices: feelings(entry)) {
                    SteelItem(MuscleFreshnessReadout.name(entry), "\(entry.freshnessPct) %", note: entry.overriddenAt == nil ? nil : String(localized: "selon toi"))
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
