import Foundation
import Testing
@testable import Sharpit

private let paris: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
    return calendar
}()

private func at(_ hour: Int, _ minute: Int = 0) -> Date {
    paris.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: hour, minute: minute))!
}

private func tonight(
    windDown: Double = 21 * 60,
    bedtime: Double = 21 * 60 + 45,
    sport: String? = "Natation",
    startTime: String? = "07:00"
) -> V1SleepTonight {
    V1SleepTonight(
        bedtimeMin: bedtime,
        windDownStartMin: windDown,
        tomorrow: sport.map { V1SleepTonight.Tomorrow(sportLabel: $0, startTime: startTime) }
    )
}

@Test func theEveningBeforeASessionSaysWhenToWindDown() throws {
    let reminder = try #require(WindDownReminderPlanner.reminder(tonight: tonight(), now: at(15), calendar: paris))
    #expect(reminder.fireDate == at(21))
    #expect(reminder.title == "🌙 Demain : Natation à 07:00")
    #expect(reminder.body == "Commence à décompresser : au lit vers 21:45, et tu arrives en forme.")
    #expect(reminder.id == "wind-down-2026-12-01")
}

@Test func aSessionWithoutATimeIsNamedAlone() {
    let reminder = WindDownReminderPlanner.reminder(tonight: tonight(startTime: nil), now: at(15), calendar: paris)
    #expect(reminder?.title == "🌙 Demain : Natation")
}

@Test func noSessionTomorrowNoPastMinuteNoOddHourRingsNothing() {
    #expect(WindDownReminderPlanner.reminder(tonight: tonight(sport: nil), now: at(15), calendar: paris) == nil)
    #expect(WindDownReminderPlanner.reminder(tonight: tonight(), now: at(21, 30), calendar: paris) == nil)
    // A wind-down past midnight or in the afternoon is left to the sleep page.
    #expect(WindDownReminderPlanner.reminder(tonight: tonight(windDown: 30, bedtime: 75), now: at(15), calendar: paris) == nil)
    #expect(WindDownReminderPlanner.reminder(tonight: tonight(windDown: 17 * 60), now: at(9), calendar: paris) == nil)
    #expect(WindDownReminderPlanner.reminder(tonight: nil, now: at(15), calendar: paris) == nil)
}

@Test func tonightDecodesAsTheWebSendsIt() throws {
    let json = #"{"bedtimeMin":1305,"windDownStartMin":1260,"tomorrow":{"sportLabel":"Course","startTime":null}}"#
    let decoded = try JSONDecoder().decode(V1SleepTonight.self, from: Data(json.utf8))
    #expect(decoded == V1SleepTonight(bedtimeMin: 1305, windDownStartMin: 1260, tomorrow: .init(sportLabel: "Course", startTime: nil)))
}
