import AuthenticationServices
import StoreKit
import SwiftUI
import UIKit

// MARK: - Week

private extension View {
    /// A piece of the week page arriving in its turn: it rises a little out of a blur, once.
    /// Kept to this page, seen once, where the app's plain arrival read flat (the athlete's call,
    /// 2026-12-13); near-instant under Reduce Motion.
    func staged(_ isShown: Bool, index: Int, step: Double = 0.07) -> some View {
        opacity(isShown ? 1 : 0)
            .offset(y: isShown || SharpitMotion.reduceMotion ? 0 : 12)
            .blur(radius: isShown || SharpitMotion.reduceMotion ? 0 : 4)
            .animation(SharpitMotion.gated(.spring(response: 0.5, dampingFraction: 0.86)).delay(Double(index) * step), value: isShown)
    }
}

// MARK: - Goal

private extension RaceDiscipline {
    var symbolName: String {
        switch self {
        case .run, .duathlon: "figure.run"
        case .trail: "mountain.2"
        case .bike: "bicycle"
        case .swim, .swimrun: "figure.pool.swim"
        case .triathlon: SharpitCustomSymbol.triathlon
        }
    }

    /// The hue its sport's tile takes on the sports page.
    var hue: Color {
        switch self {
        case .run, .trail: SharpitColor.pillarNutrition
        case .bike: SharpitColor.pillarRecovery
        case .swim: SharpitColor.pillarSleep
        case .triathlon, .duathlon, .swimrun: SharpitColor.pillarCoach
        }
    }
}

// MARK: - Injuries

private extension HealthGroundCatalog.Entry {
    /// The hue of the ground's tile: the pillar it touches, so the chips are told apart at a glance.
    var hue: Color {
        switch key {
        case "asthma": SharpitColor.pillarSleep
        case "diabetes", "osteoarthritis": SharpitColor.pillarNutrition
        case "menstrual_cycle", "cardiovascular": SharpitColor.pillarCoach
        case "pregnancy", "postpartum", "osteoporosis": SharpitColor.pillarRecovery
        default: SharpitColor.slate
        }
    }
}
