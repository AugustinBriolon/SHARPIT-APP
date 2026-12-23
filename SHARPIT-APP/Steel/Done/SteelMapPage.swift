import SwiftUI

/// The engraved map opened whole, its route coloured by what is asked and run again on demand.
struct SteelMapPage: View {
    let recording: SteelRecording
    let small: String
    @State private var kind: SteelMeasure.Kind?
    @State private var before: SteelMeasure.Kind?
    @State private var blend = 1.0
    @State private var isAsking = false
    /// Where the replay, or the finger, stands; nil rests at the end.
    @State private var place: Double?
    @State private var run: Task<Void, Never>?

    init(recording: SteelRecording, small: String, kind: SteelMeasure.Kind?) {
        self.recording = recording
        self.small = small
        _kind = State(initialValue: kind)
    }

    private static let runLength = 12.0

    var body: some View {
        SteelLeaf(small: small, back: String(localized: "Séance")) {
            SteelAsk(lead: String(localized: "Colorée par"), word: Self.word(kind) + ".", choices: choices, isOpen: $isAsking).padding(.top, 8).zIndex(1)
            SteelRoutePlate(
                ground: SteelGrounds.shared.ground(of: recording.detail.id, for: .map),
                morph: SteelMorph(from: measure(before), to: measure(kind)), grown: 1, blend: blend, finger: place, size: SteelGround.mapSize,
                label: String(localized: "Ton parcours, \(recording.detail.distanceM.map(SteelMeasureWords.kilometres) ?? "")")
            )
            // The plate is read after its button, which lies on it.
            .accessibilitySortPriority(-1)
            .overlay(alignment: .bottomLeading) {
                Button(action: play) {
                    HStack(spacing: 10) {
                        Image(systemName: run == nil ? "play.fill" : "pause.fill").contentTransition(.symbolEffect(.replace))
                        Text(run == nil ? "Rejouer" : "Pause").font(SteelType.font(16, weight: .medium))
                    }
                    .padding(.horizontal, 18)
                    .frame(minHeight: 46)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .padding(12)
            }
            .padding(.top, 12)
            SteelFacts(facts: facts).padding(.top, 16)
        }
        .task { await SteelGrounds.shared.cut(recording.detail.id, route: recording.route, for: .map) }
        .onDisappear { run?.cancel() }
    }

    private func measure(_ kind: SteelMeasure.Kind?) -> SteelMeasure? { kind.flatMap { kind in recording.measures.first { $0.kind == kind } } }

    private var facts: [(value: String, name: String)] {
        let at = place ?? 1
        let minute = Int((at * (recording.detail.duration ?? 0) / 60).rounded())
        return recording.measures.filter(\.isDrawn).prefix(3).map { measure in
            guard place != nil else { return (measure.total, measure.unit) }
            return (measure.reading(at: at), measure.kind == .distance ? String(localized: "à \(minute) min") : measure.kind == .climb ? String(localized: "d’altitude") : measure.unit)
        }
    }

    private var choices: [SteelChoice] {
        recording.measures.filter(\.isDrawn).map(\.kind).map { option in
            SteelChoice(title: Self.word(option).capitalizedStart, isChosen: option == kind) {
                before = kind
                kind = option
                blend = 0
                withAnimation(.snappy) { isAsking = false }
                withAnimation(.smooth(duration: 0.55)) { blend = 1 }
            }
        }
    }

    private static func word(_ kind: SteelMeasure.Kind?) -> String {
        switch kind {
        case .heart: String(localized: "ton cœur")
        case .pace, .swimPace: String(localized: "ton allure")
        case .speed: String(localized: "ta vitesse")
        case .power: String(localized: "ta puissance")
        case .climb: String(localized: "le relief")
        case .distance, nil: String(localized: "kilomètre")
        }
    }

    /// The whole route in twelve seconds, from where it was stopped.
    private func play() {
        if let run {
            run.cancel()
            self.run = nil
            return
        }
        let start = place.flatMap { $0 < 0.995 ? $0 : nil } ?? 0
        run = Task {
            let began = ContinuousClock.now
            while !Task.isCancelled {
                let elapsed = Double((ContinuousClock.now - began).components.seconds) + Double((ContinuousClock.now - began).components.attoseconds) / 1e18
                let next = start + elapsed / Self.runLength
                guard next < 1 else { break }
                place = next
                try? await Task.sleep(for: .milliseconds(16))
            }
            guard !Task.isCancelled else { return }
            place = nil
            run = nil
        }
    }
}
