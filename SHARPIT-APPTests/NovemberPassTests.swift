import Foundation
import Testing
@testable import Sharpit

@Test func aCodeKeepsItsDigitsOnlyAndStopsAtSix() {
    #expect(SharpitOTPReadout.sanitized("12a3") == "123")
    #expect(SharpitOTPReadout.sanitized("123 456") == "123456")
    #expect(SharpitOTPReadout.sanitized("Code : 1234567") == "123456")
    #expect(SharpitOTPReadout.sanitized("١٢٣") == "")
}

@Test func aCodeIsCompleteAtSixDigitsOnly() {
    #expect(!SharpitOTPReadout.isComplete("12345"))
    #expect(SharpitOTPReadout.isComplete("123456"))
    #expect(!SharpitOTPReadout.isComplete("12345a"))
}

@Test func everyJournalSignalHasItsOwnEmoji() {
    for trackable in JournalCatalogue.all {
        #expect(trackable.emoji.unicodeScalars.contains { $0.properties.isEmoji && $0.value > 0x238C }, "\(trackable.id)")
    }
    #expect(JournalCatalogue.emoji(forAuto: "unknown_signal") == "📈")
}

@Test func aWellnessFaceFollowsTheWayTheQuestionRuns() {
    #expect(WellnessDimension.mood.emoji(for: .init(rawValue: 5)!) == "😄")
    #expect(WellnessDimension.stress.emoji(for: .init(rawValue: 5)!) == "😫")
}

@Test func aLoadImpactIsReadFromTheDetail() throws {
    let detail = try JSONDecoder().decode(V1ActivityDetail.self, from: Data(#"{"id":"x","type":"RUN","date":"2026-11-12T07:30:00Z","load":72,"loadImpact":{"ratio":1.4,"ctl":51,"band":"HIGH"}}"#.utf8))
    #expect(detail.loadImpact?.band == .high)
    #expect(detail.withSubjective(rpe: 6, feeling: nil).loadImpact == detail.loadImpact)
}
