import SwiftUI

/// What goes around a session: a few minutes before, a few after, and whether they were done.
struct SteelRoutinePage: View {
    let routines: V1SessionRoutines
    let small: String
    let back: String
    let sport: V1ActivityType
    /// Nil before the session's day: it cannot have been done yet.
    let record: ((V1RoutinePart, V1RoutineStatus?) -> Void)?

    @State private var said: [V1RoutinePart: V1RoutineStatus]
    @State private var asking: V1RoutinePart?

    init(
        routines: V1SessionRoutines, small: String, back: String, sport: V1ActivityType,
        record: ((V1RoutinePart, V1RoutineStatus?) -> Void)?
    ) {
        self.routines = routines
        self.small = small
        self.back = back
        self.sport = sport
        self.record = record
        _said = State(initialValue: [.warmup: routines.warmup.routineStatus, .cooldown: routines.cooldown.routineStatus].compactMapValues(\.self))
    }

    var body: some View {
        SteelLeaf(small: small, back: back) {
            part(.warmup, routines.warmup, lead: before).padding(.top, 8)
            part(.cooldown, routines.cooldown, lead: String(localized: "Après,")).padding(.top, 28)
        }
    }

    private var before: String {
        switch sport {
        case .run: String(localized: "Avant de courir,")
        case .bike: String(localized: "Avant de rouler,")
        case .swim: String(localized: "Avant de nager,")
        default: String(localized: "Avant,")
        }
    }

    @ViewBuilder
    private func part(_ part: V1RoutinePart, _ routine: V1SessionRoutine, lead: String) -> some View {
        if !routine.moves.isEmpty {
            let length = SteelWords.longDuration(routine.minutes)
            VStack(alignment: .leading, spacing: 0) {
                if record == nil {
                    SteelSentence("\(lead) \(length).", size: 26)
                } else {
                    SteelAsk(
                        lead: lead, word: said[part].map { $0.said + "." } ?? length + ".", choices: answers(part, length: length),
                        isOpen: Binding(get: { asking == part }, set: { asking = $0 ? part : nil }), width: 250, opensUp: part == .cooldown
                    )
                }
                ForEach(routine.moves, id: \.self) { move in
                    HStack(spacing: 14) {
                        SteelExercisePicture(name: move.name)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(move.name).font(SteelType.row).tracking(-0.4)
                            if let cue = move.cue { Text(cue).font(SteelType.font(14, relativeTo: .subheadline)).opacity(0.78) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Text(move.dose).font(SteelType.row).tracking(-0.4).multilineTextAlignment(.trailing)
                    }
                    .frame(minHeight: 78)
                    .accessibilityElement(children: .combine)
                }
            }
            .zIndex(asking == part ? 1 : 0)
        }
    }

    private func answers(_ part: V1RoutinePart, length: String) -> [SteelChoice] {
        V1RoutineStatus.allCases.map { status in
            SteelChoice(title: status.said.capitalizedStart, effect: status == .done ? length : nil, isChosen: said[part] == status) {
                let next = said[part] == status ? nil : status
                withAnimation(.snappy) {
                    said[part] = next
                    asking = nil
                }
                record?(part, next)
            }
        }
    }
}

private extension V1RoutineStatus {
    var said: String {
        switch self {
        case .done: String(localized: "c’est fait")
        case .shortened: String(localized: "en plus court")
        case .skipped: String(localized: "sauté")
        }
    }
}

/// An exercise's own drawing, laid on the steel without a tile.
struct SteelExercisePicture: View {
    let name: String
    var size: CGFloat = 72
    @State private var image: UIImage?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let key = ExerciseMotionLibrary.key(name: name)
        Group {
            if let shown = image ?? key.flatMap({ ExerciseThumbCache.shared.ready($0, dark: isDark) }) {
                // shortcut: the shipped pictures, their tile lost in the steel and their lime greyed; the strength lot renders them in steel.
                Image(uiImage: shown).resizable().scaledToFit().saturation(0).brightness(isDark ? -0.12 : 0.06).blendMode(isDark ? .screen : .multiply)
            } else {
                SteelEngraving(mark: .symbol("figure.flexibility"), size: size * 0.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task(id: "\(key ?? "")-\(isDark)") {
            if let key { image = await ExerciseThumbCache.shared.image(key, dark: isDark) }
        }
    }
}
