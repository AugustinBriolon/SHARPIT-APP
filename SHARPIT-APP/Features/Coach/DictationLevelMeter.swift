import Foundation
import SwiftUI

/// How loud the microphone is, read as the composer's row of dots while the coach listens.
///
/// Measured against the room, not against zero: a steady noise (a fan, the street) sets the
/// ambient floor and stays dots, and only what rises above it — a voice — grows them. The floor
/// falls at once to a quieter reading and climbs slowly, so a sentence does not become the room.
/// A dot rises at once and falls back softly, as a VU meter's needle does.
struct DictationLevelMeter: Equatable {
    static let barCount = 28
    /// Below this nothing is heard, whatever the room.
    static let silence: Double = -55
    /// How far above the floor a voice reaches full height.
    static let speechRange: Double = 26
    /// Above the floor by less than this is the room breathing, not a voice.
    static let floorMargin: Double = 4
    /// How fast the floor climbs, per buffer (~21 ms): about 2.4 dB a second.
    static let floorRise: Double = 0.05
    /// What a dot keeps of its height per buffer when the sound drops.
    static let release: Double = 0.82
    /// Buffers per dot: one dot every ~43 ms, the row spanning about 1.2 s.
    static let buffersPerBar = 2

    /// Heights from 0 (a dot) to 1 (full), oldest first.
    private(set) var bars: [Double] = Array(repeating: 0, count: barCount)
    private var floor: Double?
    private var level: Double = 0
    private var peakSinceBar: Double = 0
    private var buffersSinceBar = 0

    /// Takes one buffer's loudness in dBFS; true when a new dot was pushed.
    @discardableResult
    mutating func hear(decibels: Double) -> Bool {
        let reading = decibels.isFinite ? decibels : -160
        let ambient = updatedFloor(with: reading)
        floor = ambient
        level = max(Self.height(of: reading, over: ambient), level * Self.release)
        peakSinceBar = max(peakSinceBar, level)
        buffersSinceBar += 1
        guard buffersSinceBar >= Self.buffersPerBar else { return false }
        bars.removeFirst()
        bars.append(peakSinceBar)
        peakSinceBar = 0
        buffersSinceBar = 0
        return true
    }

    /// A reading's height over the room's floor, 0…1.
    static func height(of decibels: Double, over floor: Double) -> Double {
        guard decibels > silence else { return 0 }
        let above = decibels - max(floor, silence) - floorMargin
        return min(max(above / speechRange, 0), 1)
    }

    private func updatedFloor(with reading: Double) -> Double {
        guard let floor else { return reading }
        return reading < floor ? reading : floor + min(reading - floor, Self.floorRise)
    }
}

/// The meter drawn: a dot per moment, the newest on the right, growing with the sound over the
/// room. At silence the row is dots; a voice raises them. The oldest fade out at the leading
/// edge so the row reads as time passing, not as a fixed scale.
struct DictationLevelDots: View {
    let levels: [Double]

    static let dot: CGFloat = 4
    static let tallest: CGFloat = 22

    var body: some View {
        HStack(spacing: 3) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule()
                    .fill(SharpitColor.foreground)
                    .frame(width: Self.dot, height: Self.dot + levels[index] * (Self.tallest - Self.dot))
            }
        }
        .frame(height: Self.tallest)
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3)], startPoint: .leading, endPoint: .trailing)
        }
        .accessibilityHidden(true)
    }
}
