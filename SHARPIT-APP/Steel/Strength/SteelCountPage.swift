import SwiftUI

/// A time that runs, on the day's own ring: a rest going by, or a hold to keep.
struct SteelCountPage: View {
    let workout: SteelWorkout
    let openCoach: (() -> Void)?
    let close: () -> Void

    var body: some View {
        if let hold = workout.hold {
            SteelHoldCount(workout: workout, hold: hold, openCoach: openCoach, close: close)
        } else if let rest = workout.rest {
            restPage(rest)
        }
    }

    /// The way back leads to the sets: the rest runs on.
    private func restPage(_ rest: SteelWorkout.Rest) -> some View {
        SteelLeaf(
            small: rest.held == nil ? String(localized: "Repos") : String(localized: "Repos, en pause"), back: String(localized: "Les séries"),
            close: { withAnimation(.smooth) { workout.isLookingAway = true } }, openCoach: openCoach
        ) {
            SteelCountRing(isStill: rest.held != nil) { date in
                let left = rest.remaining(at: date)
                return .init(
                    share: 1 - left / Double(max(1, rest.total)), big: PlannedSessionFormat.restClock(Int(left.rounded(.up))),
                    under: String(localized: "sur \(PlannedSessionFormat.restClock(rest.total))")
                )
            }
            .padding(.top, 26)
            HStack(spacing: 10) {
                SteelSoftButton(String(localized: "− 15 s")) { withAnimation(.snappy) { workout.stretchRest(by: -15) } }
                    .accessibilityLabel("Quinze secondes de moins")
                SteelSoftButton(String(localized: "+ 30 s")) { withAnimation(.snappy) { workout.stretchRest(by: 30) } }
                    .accessibilityLabel("Trente secondes de plus")
            }
            .frame(maxWidth: .infinity)
            .padding(.top, -34)
            if let next = workout.session.current {
                SteelCountFigure(name: next.exerciseName, catalogId: next.exerciseCatalogId, isStill: true)
                Text("Puis \(SteelLiftWords.name(next.exerciseName).lowercasedFirst), \(Self.said(next))")
                    .font(SteelType.row).tracking(-0.4).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        } action: {
            Button("Passer") { withAnimation(.smooth) { workout.endRest() } }.buttonStyle(.steelCold)
        }
    }

    /// « 12 fois à 22,5 kg », « 1 min ».
    private static func said(_ set: GuidedStrengthSetTarget) -> String {
        if set.isHold { return PlannedSessionFormat.durationSeconds(set.loggedDurationSec ?? set.targetDurationSec ?? 0) }
        guard let kilograms = set.loggedWeightKg, kilograms > 0 else { return String(localized: "\(set.loggedReps) fois") }
        return String(localized: "\(set.loggedReps) fois à \(GuidedStrengthSetTarget.kilograms(kilograms))")
    }
}

/// The count-in, the hold, the other side. The iPhone lies on the floor: it must not lock meanwhile.
private struct SteelHoldCount: View {
    let workout: SteelWorkout
    let hold: SteelWorkout.Hold
    let openCoach: (() -> Void)?
    let close: () -> Void

    var body: some View {
        let set = hold.set
        SteelLeaf(
            small: String(localized: "\(SteelLiftWords.name(set.exerciseName)), série \(set.setNumber) sur \(set.setCount)"), back: String(localized: "La séance"), close: close, openCoach: openCoach
        ) {
            SteelCountRing(isStill: false) { date in
                guard case .running(let step, let left) = hold.clock.phase(elapsed: date.timeIntervalSince(hold.startedAt)) else {
                    return .init(share: 1, big: "0:00", under: "")
                }
                return .init(share: share(of: step, at: date), big: PlannedSessionFormat.restClock(left), under: Self.said(step))
            }
            .padding(.top, 26)
            SteelCountFigure(name: set.exerciseName, catalogId: set.exerciseCatalogId, isStill: false)
            if let cue = workout.shown?.notes ?? ExerciseHowToLibrary.howTo(catalogId: set.exerciseCatalogId, name: set.exerciseName)?.steps.first {
                Text(cue).font(SteelType.row).tracking(-0.4).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            announcer
        } action: {
            TimelineView(.periodic(from: hold.startedAt, by: 0.5)) { context in
                let phase = hold.clock.phase(elapsed: context.date.timeIntervalSince(hold.startedAt))
                if isWaiting(phase) {
                    Button("J’y suis") { withAnimation(.smooth) { workout.skipAhead() } }.buttonStyle(.steelCold)
                } else {
                    Button("Arrêter") { withAnimation(.smooth) { workout.stopHold() } }.buttonStyle(.steelCold)
                }
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// VoiceOver hears each step begin; nobody looks at the iPhone in a plank.
    private var announcer: some View {
        TimelineView(.periodic(from: hold.startedAt, by: 1)) { context in
            let step: GuidedHoldClock.Step? = if case .running(let step, _) = hold.clock.phase(elapsed: context.date.timeIntervalSince(hold.startedAt)) { step } else { nil }
            Color.clear.frame(height: 1).onChange(of: step) { _, step in
                if let step { AccessibilityNotification.Announcement(Self.said(step)).post() }
            }
        }
        .accessibilityHidden(true)
    }

    private func isWaiting(_ phase: GuidedHoldClock.Phase) -> Bool {
        switch phase {
        case .running(.prepare, _), .running(.switchSides, _): true
        default: false
        }
    }

    /// How far into this step, by the instant.
    private func share(of step: GuidedHoldClock.Step, at date: Date) -> Double {
        var start = 0.0
        for segment in hold.clock.segments {
            if segment.step == step { return min(1, max(0, (date.timeIntervalSince(hold.startedAt) - start) / Double(segment.seconds))) }
            start += Double(segment.seconds)
        }
        return 1
    }

    private static func said(_ step: GuidedHoldClock.Step) -> String {
        switch step {
        case .prepare: String(localized: "mets-toi en place")
        case .hold(side: 0): String(localized: "côté gauche, tiens bon")
        case .hold(side: 1): String(localized: "côté droit, tiens bon")
        case .hold: String(localized: "tiens bon")
        case .switchSides: String(localized: "change de côté")
        }
    }
}

/// The ring, its bead moving with the time, the figure at its heart.
private struct SteelCountRing: View {
    struct Reading {
        var share: Double
        var big: String
        var under: String
    }

    let isStill: Bool
    let reading: (Date) -> Reading
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { context in
            let now = reading(context.date)
            GeometryReader { proxy in
                SteelTrackSurface(pose: .init(
                    fold: 0, crown: CGPoint(x: proxy.size.width / 2, y: 27), rail: .zero, railLength: 331,
                    filled: min(1, max(0, now.share)), bead: 1, isDark: colorScheme == .dark
                ))
                VStack(spacing: 0) {
                    Text(now.big).font(.custom(SteelType.family, fixedSize: 64)).tracking(-3).monospacedDigit().contentTransition(.numericText(countsDown: true))
                        .animation(.snappy(duration: 0.25), value: now.big)
                    Text(now.under).font(SteelType.note).opacity(0.8).contentTransition(.opacity)
                }
                .position(x: proxy.size.width / 2, y: 27 + SteelTrackGeometry.ringDiameter / 2 - 6)
            }
            .accessibilityElement()
            .accessibilityLabel(now.under)
            .accessibilityValue(now.big)
            .accessibilityAddTraits(.updatesFrequently)
        }
        .frame(height: 344)
        .padding(.horizontal, -24)
    }
}

private struct SteelCountFigure: View {
    let name: String
    let catalogId: String?
    let isStill: Bool

    var body: some View {
        if let key = ExerciseMotionLibrary.key(catalogId: catalogId, name: name) {
            SteelExerciseFigure(key: key, hold: isStill ? ExerciseMotionLibrary.file.motions[key]?.still ?? 0.5 : nil)
                .frame(height: 190).padding(.horizontal, -24).padding(.top, 10)
        }
    }
}
