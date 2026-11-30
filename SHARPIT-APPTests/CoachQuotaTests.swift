import Foundation
import Testing
@testable import Sharpit

private func quota(
    isPro: Bool = false,
    remaining: Int,
    usedRatio: Double,
    retryAfter: Int? = nil
) -> V1CoachQuota {
    V1CoachQuota(
        isPro: isPro,
        dailyQuestions: isPro ? 62 : 6,
        remainingQuestions: remaining,
        usedRatio: usedRatio,
        retryAfterSeconds: retryAfter
    )
}

/// Nothing under the composer any more: the bar's gauge says it, its needle following the
/// spend and a dot from 80 % (the athlete's call, 2026-11-30).
@Test func theBarGaugeMarksABudgetRunningLow() {
    #expect(CoachQuotaReadout.level(nil) == nil)
    #expect(CoachQuotaReadout.level(quota(remaining: 20, usedRatio: 0.61)) == .ample)
    #expect(CoachQuotaReadout.level(quota(remaining: 2, usedRatio: 0.8)) == .low)
    #expect(CoachQuotaReadout.level(quota(remaining: 0, usedRatio: 0.97)) == .spent)
    #expect(CoachQuotaReadout.level(quota(remaining: 3, usedRatio: 1, retryAfter: 60)) == .spent)
    #expect(CoachQuotaReadout.symbol(.ample) == "gauge.with.dots.needle.33percent")
    #expect(CoachQuotaReadout.symbol(.low) == "gauge.with.dots.needle.67percent")
    #expect(CoachQuotaReadout.symbol(.spent) == "gauge.with.dots.needle.100percent")
    #expect(CoachQuotaReadout.accessibilityValue(.ample) == nil)
    #expect(CoachQuotaReadout.accessibilityValue(.low) == "Budget presque épuisé")
}

@Test func theUsageSheetCountsTheExchangesLeft() {
    #expect(CoachQuotaReadout.remainingCaption(quota(remaining: 1, usedRatio: 0.9)) == "échange restant")
    #expect(CoachQuotaReadout.remainingCaption(quota(remaining: 24, usedRatio: 0.6)) == "échanges restants")
    #expect(CoachQuotaReadout.window(quota(isPro: true, remaining: 24, usedRatio: 0.6)) == "sur 62 · 24 h glissantes")
    #expect(CoachQuotaReadout.remainingFraction(quota(remaining: 4, usedRatio: 0.25)) == 0.75)
    #expect(CoachQuotaReadout.remainingFraction(quota(remaining: 0, usedRatio: 0.9)) == 0)
}

@Test func theUsageSheetSpeaksOnlyWhenTheBudgetAsksSomething() {
    let now = Date(timeIntervalSince1970: 0)
    #expect(CoachQuotaReadout.note(quota(remaining: 20, usedRatio: 0.5), now: now) == nil)
    #expect(CoachQuotaReadout.note(quota(remaining: 1, usedRatio: 0.9), now: now)?.hasPrefix("Presque épuisé") == true)
    #expect(CoachQuotaReadout.note(quota(remaining: 0, usedRatio: 1, retryAfter: 600), now: now) == "De nouveau disponible dans 10 min")
    #expect(CoachQuotaReadout.eta(30, now: now) == "dans 1 min")
    #expect(CoachQuotaReadout.eta(7200, now: now).hasPrefix("à "))
}

@Test func theQuotaDecodesAsTheWebSendsIt() throws {
    let json = #"{"isPro":true,"dailyQuestions":62,"remainingQuestions":50,"usedRatio":0.2,"retryAfterSeconds":null}"#
    let decoded = try JSONDecoder().decode(V1CoachQuota.self, from: Data(json.utf8))
    #expect(decoded == quota(isPro: true, remaining: 50, usedRatio: 0.2))
}

private struct StubQuota: CoachQuotaServing {
    let answer: V1CoachQuota
    func quota(token: String) async throws -> V1CoachQuota { answer }
}

@MainActor
@Test func theQuotaIsReadAgainAfterEachAnswer() async {
    let coach = CoachStore(
        client: StubCoachClient(deltas: ["Oui"]),
        quota: StubQuota(answer: quota(remaining: 3, usedRatio: 0.5)),
        tokenProvider: { "token" }
    )
    coach.draft = "Je pousse demain ?"

    await coach.send()

    #expect(coach.quota?.remainingQuestions == 3)
}

@Test func aSpentBudgetBlocksSendingUntilItsWaitRunsOut() {
    let readAt = Date(timeIntervalSince1970: 1_000)
    let spent = quota(remaining: 0, usedRatio: 1, retryAfter: 600)
    #expect(CoachQuotaReadout.isSpent(spent, readAt: readAt, now: readAt.addingTimeInterval(60)))
    #expect(!CoachQuotaReadout.isSpent(spent, readAt: readAt, now: readAt.addingTimeInterval(601)))
    #expect(!CoachQuotaReadout.isSpent(quota(remaining: 2, usedRatio: 0.7), readAt: readAt, now: readAt))
    #expect(!CoachQuotaReadout.isSpent(nil, readAt: nil))
}

@Test func settingsReadTheSpentShare() {
    #expect(CoachQuotaReadout.usedPercent(quota(remaining: 4, usedRatio: 0.384)) == "38 %")
    #expect(CoachQuotaReadout.usedPercent(quota(remaining: 0, usedRatio: 1.2)) == "100 %")
}

/// Chips wrap onto a new row instead of scrolling sideways.
@Test func aFlowLayoutWrapsWhatDoesNotFit() {
    let sizes = Array(repeating: CGSize(width: 60, height: 32), count: 5)
    let rows = SharpitFlowLayout.rows(of: sizes, width: 200, spacing: 8)
    #expect(rows.map(\.indices) == [[0, 1, 2], [3, 4]])
    #expect(SharpitFlowLayout.rows(of: [CGSize(width: 300, height: 10)], width: 200, spacing: 8).count == 1)
}
