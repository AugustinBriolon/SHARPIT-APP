import CoreGraphics
import Foundation

/// The one track of the app, from the day's ring (`fold` 0) to the week's rail (`fold` 1): an arc
/// whose angle closes from 292° to nothing. Shared by the shader and by whatever rides on it.
nonisolated struct SteelTrackGeometry: Equatable, Sendable {
    /// Across the ring's middle line.
    static let ringDiameter: Double = 302
    static let ringAngle = 292.0 * .pi / 180
    /// The metal's own width, whatever its bend.
    static let thickness: Double = 23

    /// The rail's middle line, end to end.
    var railLength: Double = 331

    func angle(_ fold: Double) -> Double { Self.ringAngle * (1 - fold) }

    /// As long as it takes to keep both arms inside the margins, however far it has opened.
    func length(_ fold: Double) -> Double {
        let width = Self.ringDiameter + (railLength - Self.ringDiameter) * min(1, max(0, fold))
        let angle = abs(angle(fold))
        if angle >= .pi { return width / 2 * angle }
        return angle < 1e-4 ? width : width * angle / (2 * sin(angle / 2))
    }

    /// A point of the resting ring, `share` of the day along it, from the ring's top middle.
    static func ringPoint(at share: Double, crown: CGPoint) -> CGPoint {
        let radius = ringDiameter / 2
        let angle = ringAngle * (share - 0.5) - .pi / 2
        return CGPoint(
            x: crown.x + radius * cos(angle),
            y: crown.y + radius + radius * sin(angle)
        )
    }

    /// Which share of the day a finger at `point` stands on; past an end, that end.
    static func ringShare(at point: CGPoint, crown: CGPoint) -> Double {
        var angle = atan2(point.y - (crown.y + ringDiameter / 2), point.x - crown.x) + .pi / 2
        if angle > .pi { angle -= 2 * .pi }
        return min(1, max(0, angle / ringAngle + 0.5))
    }

    /// The middle of a weekday's seat on the rail, from its left end; 0 is Monday.
    static func seat(ofDay day: Int, contentWidth: Double) -> Double {
        contentWidth / 7 * (Double(day) + 0.5)
    }
}

/// The spring that bends the track, solved exactly for any frame length: no drift, whatever the
/// refresh rate, and it can be asked for the other side at any instant.
nonisolated struct SteelFoldSpring: Equatable, Sendable {
    var position = 0.0
    var velocity = 0.0
    var target = 0.0
    var damping = 1.0
    var response = 0.55

    var isAtRest: Bool { abs(position - target) < 0.0006 && abs(velocity) < 0.01 }

    mutating func advance(by time: Double) {
        let pulse = 2 * .pi / response
        let distance = position - target
        if damping >= 1 {
            let push = velocity + pulse * distance
            let decay = exp(-pulse * time)
            position = target + (distance + push * time) * decay
            velocity = (push - pulse * (distance + push * time)) * decay
        } else {
            let swing = pulse * (1 - damping * damping).squareRoot()
            let decay = exp(-damping * pulse * time)
            let push = (velocity + damping * pulse * distance) / swing
            let (c, s) = (cos(swing * time), sin(swing * time))
            position = target + decay * (distance * c + push * s)
            velocity = decay * ((push * swing - damping * pulse * distance) * c
                - (distance * swing + damping * pulse * push) * s)
        }
    }

    /// Past an end the track resists more the further it is pulled.
    static func resisted(_ wanted: Double, last: Double = 1) -> Double {
        func soft(_ over: Double) -> Double { over * 0.16 * 0.55 / (0.16 + 0.55 * over) }
        if wanted < 0 { return -soft(-wanted) }
        return wanted > last ? last + soft(wanted - last) : wanted
    }
}

/// How a time is reached: by the track bending, by two pages crossing, or straight past the middle one.
nonisolated enum SteelWay: Equatable, Sendable {
    case bend, turn, leap

    init(from position: Double, to target: Double) {
        if max(position, target) <= 1 {
            self = .bend
        } else {
            self = min(position, target) >= 1 ? .turn : .leap
        }
    }

    /// How much of a page is there. Two pages are never read one over the other.
    func presence(of side: SteelFold.Side, at position: Double) -> Double {
        switch (self, side) {
        case (.bend, .day): 1 - Self.ramp(position, from: 0, to: 0.24)
        case (.bend, .week): Self.ramp(position, from: 0.86, to: 1)
        case (.bend, .season): 0
        case (.turn, .day): 0
        case (.turn, .week): 1 - Self.ramp(position, from: 1, to: 1.42)
        case (.turn, .season): Self.ramp(position, from: 1.4, to: 1.85)
        case (.leap, .day): 1 - Self.ramp(position, from: 0, to: 0.9)
        case (.leap, .week): 0
        case (.leap, .season): Self.ramp(position, from: 0.9, to: 1.9)
        }
    }

    static func ramp(_ value: Double, from start: Double, to end: Double) -> Double {
        let share = min(1, max(0, (value - start) / (end - start)))
        return share * share * (3 - 2 * share)
    }
}
