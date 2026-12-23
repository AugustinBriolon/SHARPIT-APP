#if DEBUG
import SwiftUI

/// The steel foundations on one page, to be judged on a real iPhone: material, glass, gestures and
/// smoothness. Debug builds only: `-SharpitSteelGallery YES`, or Paramètres → « Nouveau design ».
enum SteelGalleryDemo {
    static var isRequested: Bool {
        UserDefaults.standard.bool(forKey: "SharpitSteelGallery")
    }
}

struct SteelGallery: View {
    @State private var age = 25
    @State private var isAgeOpen = false
    @State private var weight = 82
    @State private var isReminderOn = true
    @State private var isJournalOn = false
    @State private var isDisabled = false
    @State private var knotRound = 0
    @State private var meter = FrameMeter()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                knot
                sentence
                VStack(alignment: .leading, spacing: 44) {
                    slider
                    switches
                    buttons
                    tracks
                    engravings
                }
                .stepsBack(behind: $isAgeOpen)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
        }
        .scrollDisabled(isAgeOpen)
        .safeAreaInset(edge: .bottom) { frames }
        .steelPage()
        .onAppear { meter.start() }
        .onDisappear { meter.stop() }
    }

    private var knot: some View {
        Button { knotRound += 1 } label: {
            VStack(spacing: 2) {
                SteelKnot().id(knotRound)
                Text(verbatim: "SharpIt").font(SteelType.label)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private var sentence: some View {
        HStack(spacing: 6) {
            SteelSentence("J’ai", size: 26)
            GlassWord("\(age) ans.") { withAnimation(.spring(duration: 0.36, bounce: 0.14)) { isAgeOpen.toggle() } }
            Spacer(minLength: 0)
        }
        .steelRule("Ton âge", value: $age, in: 16...90, isOpen: isAgeOpen, from: 0.3)
    }

    private var slider: some View {
        VStack(alignment: .leading, spacing: 10) {
            SteelSentence("\(weight) kg", size: 44).contentTransition(.numericText())
            SteelSlider(name: "Ton poids", value: $weight, range: 40...130, spoken: "\(weight) kilos")
        }
    }

    private var switches: some View {
        VStack(spacing: 8) {
            Toggle(isOn: $isReminderOn) { row("Me prévenir le matin", symbol: "bell.fill", ink: .gold, isLit: isReminderOn) }
            Toggle(isOn: $isJournalOn) { row("Tenir mon journal", symbol: "book.closed.fill", ink: .plum, isLit: isJournalOn) }
            Toggle(isOn: $isDisabled) { row("Éteindre les boutons", symbol: "power", ink: .copper, isLit: isDisabled) }
        }
        .toggleStyle(.steel)
    }

    private var buttons: some View {
        VStack(spacing: 14) {
            Button {} label: { Text(verbatim: "Garder ma semaine") }.buttonStyle(.steelTempered)
            Button {} label: { Text(verbatim: "Plus tard") }.buttonStyle(.steelCold)
        }
        .disabled(isDisabled)
    }

    private var tracks: some View {
        VStack(spacing: 26) {
            SteelTrack(parts: [.init(amount: 5, color: SteelColor.fill)], total: 11, height: 17)
            SteelTrack(parts: [
                .init(amount: 4, color: SteelColor.heat(0.5)), .init(amount: 2, color: SteelColor.heat(0.68)),
                .init(amount: 1, color: SteelColor.heat(0.9)),
            ], height: 30)
            HStack(spacing: 18) {
                SteelKnob(symbol: "figure.run", diameter: 54)
                SteelKnob(symbol: "bicycle", heat: 0.56, diameter: 54)
                SteelKnob(symbol: "figure.pool.swim", heat: 0.98, diameter: 54)
                SteelKnob(symbol: "dumbbell", heat: 0.8, diameter: 54)
            }
        }
    }

    /// Long on purpose: a real list is where a costly engraving would show.
    private var engravings: some View {
        let marks: [(String, String, SteelInk, Bool)] = [
            ("Course", "figure.run", .copper, true), ("Vélo", "bicycle", .gold, true),
            ("Natation", "figure.pool.swim", .azure, true), ("Renfo", "dumbbell", .plum, true),
            ("Sommeil", "moon.fill", .indigo, true), ("Cœur", "heart.fill", .rose, true),
            ("Repas", "fork.knife", .moss, true), ("Langue", "globe", .azure, false),
        ]
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(0..<32, id: \.self) { index in
                let mark = marks[index % marks.count]
                row(mark.0, symbol: mark.1, ink: mark.2, isLit: mark.3).frame(minHeight: 52)
            }
        }
    }

    private func row(_ name: String, symbol: String, ink: SteelInk, isLit: Bool) -> some View {
        HStack(spacing: 14) {
            SteelEngraving(mark: .symbol(symbol), ink: ink, isLit: isLit).frame(width: 34)
            Text(verbatim: name).font(SteelType.row)
        }
    }

    private var frames: some View {
        Button { meter.reset() } label: {
            Text(verbatim: meter.summary)
                .font(SteelType.caption)
                .monospacedDigit()
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// Counts the frames the screen waited for, from the display's own clock.
@Observable
final class FrameMeter {
    private(set) var frames = 0
    private(set) var late = 0
    private(set) var worst = 0.0

    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var previous: CFTimeInterval?
    @ObservationIgnored private var pending = (frames: 0, late: 0, worst: 0.0)

    var summary: String {
        "\(frames) images, \(late) en retard, pire \(Int(worst)) ms"
    }

    func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    func reset() {
        pending = (0, 0, 0)
        publish()
    }

    @objc private func tick(_ link: CADisplayLink) {
        defer { previous = link.timestamp }
        guard let previous else { return }
        let gap = link.timestamp - previous
        pending.frames += 1
        // One missed beat or more, against the rate the screen is running at.
        if gap > link.duration * 1.5 { pending.late += 1 }
        pending.worst = max(pending.worst, gap * 1000)
        // Twice a second: a counter redrawn on every frame would be what it measures.
        if pending.frames.isMultiple(of: 60) { publish() }
    }

    private func publish() {
        (frames, late, worst) = pending
    }
}
#endif
