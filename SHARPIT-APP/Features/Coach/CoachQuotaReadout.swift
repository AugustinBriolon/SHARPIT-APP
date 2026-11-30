import Foundation

/// How the coach budget reads: on the bar's « Consommation » button (its needle and, once it
/// runs low, a dot) and in the sheet it opens. Nothing under the composer: the budget is looked
/// up, not announced (the athlete's call, 2026-11-30).
nonisolated enum CoachQuotaReadout {
    enum Level: Equatable, Sendable {
        case ample, low, spent
    }

    /// From this share spent, the button carries its dot.
    static let lowThreshold = 0.8

    static func level(_ quota: V1CoachQuota?) -> Level? {
        guard let quota else { return nil }
        if quota.retryAfterSeconds != nil || quota.remainingQuestions <= 0 { return .spent }
        return quota.usedRatio >= lowThreshold ? .low : .ample
    }

    /// The gauge's needle follows the spend: a third, two thirds, full.
    static func symbol(_ level: Level?) -> String {
        switch level {
        case .low: "gauge.with.dots.needle.67percent"
        case .spent: "gauge.with.dots.needle.100percent"
        case .ample, nil: "gauge.with.dots.needle.33percent"
        }
    }

    /// What VoiceOver adds to « Consommation » when the dot shows.
    static func accessibilityValue(_ level: Level?) -> String? {
        switch level {
        case .low: String(localized: "Budget presque épuisé")
        case .spent: String(localized: "Budget épuisé")
        case .ample, nil: nil
        }
    }

    /// « échanges restants », agreed with the count read big beside it.
    static func remainingCaption(_ quota: V1CoachQuota) -> String {
        max(0, quota.remainingQuestions) == 1
            ? String(localized: "échange restant")
            : String(localized: "échanges restants")
    }

    /// « sur 62 · 24 h glissantes »: what the count is out of, and over which window.
    static func window(_ quota: V1CoachQuota) -> String {
        String(localized: "sur \(quota.dailyQuestions) · 24 h glissantes")
    }

    /// The share still to spend, for the bar.
    static func remainingFraction(_ quota: V1CoachQuota) -> Double {
        level(quota) == .spent ? 0 : 1 - min(max(quota.usedRatio, 0), 1)
    }

    /// The one sentence under the figure, only when the budget asks something of the athlete.
    static func note(_ quota: V1CoachQuota, now: Date = .now) -> String? {
        if let wait = quota.retryAfterSeconds {
            return String(localized: "De nouveau disponible \(eta(wait, now: now))")
        }
        switch level(quota) {
        case .spent: return String(localized: "Plus d'échange pour l'instant : le budget se libère au fil des 24 h.")
        case .low: return String(localized: "Presque épuisé : chaque échange se libère 24 h après avoir été posé.")
        case .ample, nil: return nil
        }
    }

    /// Whether the budget is spent right now: the server's wait, counted from when it was read,
    /// has not run out. The composer will not send then — the server would refuse it.
    static func isSpent(_ quota: V1CoachQuota?, readAt: Date?, now: Date = .now) -> Bool {
        guard let wait = quota?.retryAfterSeconds, let readAt else { return false }
        return now < readAt.addingTimeInterval(TimeInterval(wait))
    }

    /// « 38 % » of the budget spent, for the Consommation sheet.
    static func usedPercent(_ quota: V1CoachQuota) -> String {
        "\(Int((min(max(quota.usedRatio, 0), 1) * 100).rounded())) %"
    }

    /// « dans 12 min », or the clock time past an hour: a relative wait goes stale on a screen
    /// left open, as the web's `formatBudgetRetryEta` says.
    static func eta(_ seconds: Int, now: Date = .now) -> String {
        if seconds < 3600 {
            return String(localized: "dans \(max(1, Int((Double(seconds) / 60).rounded(.up)))) min")
        }
        let time = now.addingTimeInterval(TimeInterval(seconds))
        return "à \(time.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))"
    }
}
