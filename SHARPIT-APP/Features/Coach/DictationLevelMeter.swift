import Foundation
import QuartzCore
import SwiftUI

/// How loud the microphone is, read as the composer's row of dots while the coach listens.
///
/// Measured against the room, not against zero: a steady noise (a fan, the street) sets the
/// ambient floor and stays dots, and only what rises above it — a voice — grows them. The floor
/// falls at once to a quieter reading and climbs slowly, so a sentence does not become the room.
/// A dot rises at once and falls back softly, as a VU meter's needle does.
///
/// Time is the audio's own: each 10 ms window is placed by when it was heard, and a dot stands
/// for a fixed slot of that time. The iPhone hands the microphone over in packets of up to
/// ~100 ms, whatever buffer is asked for; a dot per packet made the row crawl and jump (the
/// athlete's remark, 2026-12-19). Drawn a little behind the newest sound
/// (`DictationLevelLayout`), the row slides at the screen's rate however the packets come.
nonisolated struct DictationLevelMeter: Equatable, Sendable {
    /// One window of sound read at a time, in seconds.
    static let window: Double = 0.010
    /// The time a dot stands for: ~22 dots a second.
    static let slot: Double = 0.045
    /// Below this nothing is heard, whatever the room.
    static let silence: Double = -55
    /// How far above the floor a voice reaches full height.
    static let speechRange: Double = 26
    /// Above the floor by less than this is the room breathing, not a voice.
    static let floorMargin: Double = 4
    /// How fast the floor climbs: 2.4 dB a second.
    static let floorRisePerSecond: Double = 2.4
    /// What a dot keeps of its height a second after the sound dropped (0.82 per 21 ms).
    static let releasePerSecond: Double = 0.0001
    /// Slots kept, more than a row draws.
    static let keptSlots = 64

    struct Slot: Equatable {
        let index: Int
        var level: Double
    }

    /// The latest slots heard, oldest first; a slot with no sound in it is absent.
    private(set) var slots: [Slot] = []
    /// How far behind the newest sound reaches the app: the packets' size and their trip.
    private(set) var lag: Double = 0
    private var floor: Double?
    private var level: Double = 0
    private var lastTime: Double?

    /// Takes one window's loudness in dBFS, heard at `time` and handed over at `arrival`
    /// (both on the host clock, seconds).
    mutating func hear(decibels: Double, at time: Double, arrivedAt arrival: Double) {
        let reading = decibels.isFinite ? decibels : -160
        let elapsed = lastTime.map { min(max(time - $0, 0), 1) } ?? Self.window
        lastTime = time
        let ambient = updatedFloor(with: reading, after: elapsed)
        floor = ambient
        level = max(Self.height(of: reading, over: ambient), level * pow(Self.releasePerSecond, elapsed))
        place(level, at: time)
        // Follows the largest packet at once, forgets it over a few seconds.
        lag = max(arrival - time, lag * pow(0.6, elapsed))
    }

    /// A reading's height over the room's floor, 0…1.
    static func height(of decibels: Double, over floor: Double) -> Double {
        guard decibels > silence else { return 0 }
        let above = decibels - max(floor, silence) - floorMargin
        return min(max(above / speechRange, 0), 1)
    }

    static func slotIndex(at time: Double) -> Int { Int((time / slot).rounded(.down)) }

    private mutating func place(_ level: Double, at time: Double) {
        let index = Self.slotIndex(at: time)
        if let last = slots.indices.last, slots[last].index == index {
            slots[last].level = max(slots[last].level, level)
        } else if slots.last.map({ index > $0.index }) ?? true {
            slots.append(Slot(index: index, level: level))
            if slots.count > Self.keptSlots { slots.removeFirst(slots.count - Self.keptSlots) }
        }
    }

    private func updatedFloor(with reading: Double, after elapsed: Double) -> Double {
        guard let floor else { return reading }
        return reading < floor ? reading : floor + min(reading - floor, Self.floorRisePerSecond * elapsed)
    }
}

/// Where each dot stands at a moment: the row read from right (now) to left (past), sliding
/// continuously with the time elapsed, a dot for every slot whether sound filled it or not.
nonisolated enum DictationLevelLayout {
    struct Bar: Equatable {
        /// From the row's trailing edge, in points.
        let distance: Double
        let level: Double
    }

    /// The least the row is drawn behind the newest sound, and the most.
    static let minimumDelay: Double = 0.06
    static let maximumDelay: Double = 0.30

    /// How far behind `now` the row is drawn: just past the packets' lag, so the dot at the
    /// right edge has always been heard.
    static func delay(lag: Double) -> Double {
        min(max(lag + 0.02, minimumDelay), maximumDelay)
    }

    /// `count` dots from the newest drawn (distance under one pitch) back.
    static func bars(
        slots: [DictationLevelMeter.Slot],
        lag: Double,
        now: Double,
        count: Int,
        pitch: Double
    ) -> [Bar] {
        let playhead = (now - delay(lag: lag)) / DictationLevelMeter.slot
        let newest = Int(playhead.rounded(.down))
        let fraction = playhead - Double(newest)
        var levels: [Int: Double] = [:]
        for slot in slots { levels[slot.index] = slot.level }
        return (0..<max(count, 0)).map { back in
            Bar(distance: (Double(back) + fraction) * pitch, level: levels[newest - back] ?? 0)
        }
    }
}

/// The meter drawn: a dot per moment, the newest on the right, growing with the sound over the
/// room. At silence the row is dots; a voice raises them. It slides at the screen's own rate;
/// the oldest fade out at the leading edge, so the row reads as time passing.
struct DictationLevelDots: View {
    let meter: DictationLevelMeter

    static let dot: CGFloat = 4
    static let gap: CGFloat = 3
    static let tallest: CGFloat = 22

    var body: some View {
        // Low Power Mode keeps it moving at half the frames.
        TimelineView(.animation(minimumInterval: SharpitMotion.isCalm ? 1.0 / 30 : nil)) { timeline in
            // Read from the timeline's frame date, on the audio's host clock: a Canvas that read
            // the clock alone was not redrawn between packets, and the row moved in jumps.
            let now = CACurrentMediaTime() + timeline.date.timeIntervalSinceNow
            Canvas { context, size in
                let pitch = Double(Self.dot + Self.gap)
                let bars = DictationLevelLayout.bars(
                    slots: meter.slots,
                    lag: meter.lag,
                    now: now,
                    count: Int(size.width / CGFloat(pitch)) + 2,
                    pitch: pitch
                )
                for bar in bars {
                    let height = Self.dot + CGFloat(bar.level) * (Self.tallest - Self.dot)
                    let x = size.width - CGFloat(bar.distance) - Self.dot
                    let rect = CGRect(x: x, y: (size.height - height) / 2, width: Self.dot, height: height)
                    context.fill(Capsule().path(in: rect), with: .color(SharpitColor.foreground))
                }
            }
        }
        .frame(height: Self.tallest)
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        .accessibilityHidden(true)
    }
}
