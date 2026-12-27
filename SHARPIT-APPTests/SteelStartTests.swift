import Foundation
import Testing
import UIKit
@testable import Sharpit

/// The first questions, Pro and « Toi »: what is read apart from what is drawn.
@Suite("Steel start and settings")
@MainActor
struct SteelStartTests {
    // MARK: - The way through the questions

    @Test("Two steps that ask about the same thing are one page")
    func stepsShareAPage() {
        let path = SteelFirstStage.path(of: [.sports, .practice, .goal, .goalDetail, .identity, .measures, .week, .injuries, .privacy, .sources, .firstWeek])
        #expect(path == [.sports, .level, .aim, .you, .week, .body, .data, .sources, .ready])
        #expect(SteelFirstStage.ready.share(in: path) == 1)
        #expect(SteelFirstStage.sports.share(in: path) > 0)
    }

    @Test("Every step the wizard walks has a page, in the same order")
    func everyStepHasAPage() {
        let stages = OnboardingStep.order.filter { $0 != .account }.map { SteelFirstStage($0).rawValue }
        #expect(stages == stages.sorted())
    }

    @Test("« Garder la forme » chosen on the goal's own page still goes on", arguments: [OnboardingIntentionKind.race, .habit])
    func habitLeavesTheGoal(_ kind: OnboardingIntentionKind) async {
        let store = OnboardingDemoHost.store()
        await store.load()
        store.showForDemo(.goalDetail)
        store.intention.kind = kind
        (store.intention.discipline, store.intention.formatKey) = (.run, "RUN_10K")
        await SteelAimSteps.keep(store)
        #expect(store.step == .identity)
        #expect(store.intention.kind == kind)
    }

    @Test("Back from the goal lands on the level, whatever was aimed at")
    func backFromTheGoal() async {
        let store = OnboardingDemoHost.store()
        await store.load()
        store.showForDemo(.goalDetail)
        store.intention.kind = .habit
        SteelAimSteps.back(store)
        #expect(store.step == .practice)
    }

    // MARK: - Who they are

    @Test("An age kept as a birth date reads as the same age", arguments: [16, 25, 40, 90])
    func ageRoundTrips(_ age: Int) {
        #expect(SteelAge.age(born: SteelAge.birth(atAge: age)) == age)
        // And for five months more.
        let later = Calendar.current.date(byAdding: .month, value: 5, to: .now) ?? .now
        #expect(SteelAge.age(born: SteelAge.birth(atAge: age), now: later) == age)
    }

    @Test("A height is read as it is said")
    func heights() {
        #expect(SteelMeasures.words(height: 185) == "1\u{A0}m\u{A0}85")
        #expect(SteelMeasures.words(height: 203) == "2\u{A0}m\u{A0}03")
    }

    @Test("Every sport of the catalogue has its own sign")
    func everySportHasItsSign() {
        let signs = PracticedSportCatalog.all.map { SteelSports.symbol($0.id) }
        #expect(Set(signs).count == signs.count)
    }

    // MARK: - The first week

    @Test("A written session sits on its day, counted from the first")
    func sessionsTakeTheirSeats() {
        let session = V1GeneratedSession(date: "2026-12-26", type: .run, intensity: "ENDURANCE", title: "Footing", description: "", durationMin: 45, load: 40)
        #expect(SteelFirstWords.day(of: session, from: "2026-12-24") == 2)
        #expect(SteelFirstWords.day(of: session, from: "2026-12-10") == nil)
        #expect(SteelFirstWords.day(of: session, from: "2026-12-27") == nil)
    }

    // MARK: - The rule's steps

    @Test("A named step writes its name, and a clock its hour")
    func ruleWords() {
        let named = SteelRuleScale(range: 0...2, unit: .named(["a", "b", "c"]))
        #expect((0...2).map(named.words) == ["a", "b", "c"])
        #expect(named.words(9).isEmpty)
        #expect(SteelRuleScale(range: 0...48, unit: .clock(30)).words(15) == SteelWords.clock(7.5))
        #expect(SteelRuleScale(range: 100...500, unit: .pace).words(296) == "4:56")
    }

    // MARK: - A day held open

    @Test("A slot is read and written as the server says it")
    func windows() throws {
        let window = try #require(SteelWindow(V1TimeWindow(start: "07:30", end: "09:00")))
        #expect(window.start == 7.5)
        #expect(window.slot == V1TimeWindow(start: "07:30", end: "09:00"))
        #expect(SteelWindow(V1TimeWindow(start: "18:00", end: "17:00")) == nil)
        #expect(SteelWindow(V1TimeWindow(start: "midi", end: "17:00")) == nil)
    }

    @Test("Its two ends never cross")
    func windowEnds() {
        let window = SteelWindow(start: 12, end: 14)
        #expect(window.starting(at: 20) == SteelWindow(start: 13.5, end: 14))
        #expect(window.ending(at: 6) == SteelWindow(start: 12, end: 12.5))
    }

    @Test("A week whose days were never named is open every day, whatever its slots")
    func openDays() {
        var week = V1TrainingAvailability()
        week.setDayPlan(V1DayPlan(slots: [V1TimeWindow(start: "12:00", end: "14:00")]), for: 1)
        #expect(week.openWeekdays == [1, 2, 3, 4, 5, 6, 0])
        week.open(3, false)
        #expect(week.availableWeekdays == [1, 2, 4, 5, 6, 0] && week.dayPlan(1)?.slots?.count == 1)
        // The last day stays: none left would read as all of them.
        for day in [1, 2, 4, 5, 6, 0] { week.open(day, false) }
        #expect(week.availableWeekdays == [0])
    }

    @Test("Two slots of a day never overlap, and a new one lands where there is room")
    func slots() {
        let day = [SteelWindow(start: 12, end: 14), SteelWindow(start: 18, end: 20)]
        #expect(SteelWindow.pulling(.end, of: 0, in: day, to: 19)[0].end == 18)
        #expect(SteelWindow.pulling(.start, of: 1, in: day, to: 9)[1].start == 14)
        #expect(SteelWindow.pulling(.whole, of: 0, in: day, to: 17) == [SteelWindow(start: 16, end: 18), day[1]])
        #expect(SteelWindow.pulling(.whole, of: 1, in: day, to: 30)[1] == SteelWindow(start: 20, end: 22))
        #expect(SteelWindow.room(in: []) == SteelWindow(start: 18, end: 20))
        #expect(SteelWindow.room(in: day) == SteelWindow(start: 7, end: 9))
        #expect(SteelWindow.room(in: [SteelWindow(start: 6, end: 22)]) == nil)
    }

    /// A touch on the empty line puts two hours there, cut to what is free; on a slot, or a fifth time, nothing.
    @Test func aTouchPutsASlotWhereNothingStands() {
        let day = [SteelWindow(start: 12, end: 14), SteelWindow(start: 15, end: 20)]
        #expect(SteelWindow.around(9.1, in: day) == SteelWindow(start: 8, end: 10))
        #expect(SteelWindow.around(6, in: []) == SteelWindow(start: 6, end: 8))
        #expect(SteelWindow.around(21.8, in: day) == SteelWindow(start: 20, end: 22))
        #expect(SteelWindow.around(14.5, in: day) == SteelWindow(start: 14, end: 15))
        #expect(SteelWindow.around(13, in: day) == nil)
        #expect(SteelWindow.around(7, in: (0..<4).map { SteelWindow(start: 12 + Double($0) * 2, end: 13 + Double($0) * 2) }) == nil)
    }

    @Test func aDayIsSaidWhole() {
        let noon = SteelWindow(start: 12, end: 14), evening = SteelWindow(start: 18, end: 19.5)
        // One line in the list, whatever the day holds.
        #expect(SteelFreeWords.hours(V1DayPlan(slots: [noon.slot, evening.slot]), isOpen: true) == String(localized: "\(noon.partOfDay) et \(evening.partOfDay)"))
        #expect(!SteelFreeWords.hours(V1DayPlan(slots: [noon.slot, evening.slot, SteelWindow(start: 20, end: 21).slot]), isOpen: true).contains("\n"))
        #expect(SteelFreeWords.sentence("Lundi", slots: [noon], isOpen: false) == String(localized: "\("Lundi"), c’est repos."))
        #expect(SteelFreeWords.sentence("Lundi", slots: [], isOpen: true) == String(localized: "\("Lundi"), quand tu veux."))
        #expect(SteelFreeWords.sentence("Lundi", slots: [noon, evening], isOpen: true) == String(localized: "\("Lundi"), \(SteelWords.duration(210)) en \(2) créneaux."))
    }

    @Test("The ring gives back the hour it shows", arguments: Array(stride(from: 6.0, through: 22, by: 0.5)))
    func ringHours(_ hour: Double) {
        #expect(SteelWindow.hour(at: SteelWindow.share(hour)) == hour)
    }

    // MARK: - Thresholds

    @Test("The zones touch without sharing a beat")
    func zones() {
        let words = SteelZoneBounds.words([137, 150, 157, 169])
        #expect(words.count == SteelZoneBounds.efforts.count)
        #expect(words[1].contains("137") && words[1].contains("149"))
        #expect(words[4].contains("169"))
    }

    @Test("A 400 and a 200 give a pace, unless they make no sense")
    func swimTest() {
        #expect(SteelTestWords.swimPace(four: 412, two: 198) == 107)
        #expect(SteelTestWords.swimPace(four: 198, two: 412) == nil)
        #expect(SteelTestWords.swimPace(four: nil, two: 198) == nil)
    }

    // MARK: - What is owned and linked

    @Test("Every piece of equipment has its drawing")
    func everyToolIsDrawn() {
        for item in EquipmentCatalog.all {
            #expect(UIImage(named: item.imageName) != nil, "\(item.id)")
        }
    }

    @Test("Every source can be linked from the steel pages")
    func everySourceIsListed() {
        #expect(Set(SteelLinks.order) == Set(ManagedSource.allCases))
    }

    @Test("A permission that ran out reads as a source to link again")
    func lapsedSource() async {
        let store = SteelMeStore(services: SteelMeDemo.services(), tokenProvider: { "demo" }, modelContext: nil)
        await store.links.load()
        #expect(store.links.isLinked(.garmin))
        #expect(!store.links.isLinked(.withings))
        #expect(store.links.problem(with: .withings) != nil)
    }

    @Test("What slides is sent once, and nothing is lost when the page closes")
    func slidingIsKept() async {
        let store = SteelMeStore(services: SteelMeDemo.services(), tokenProvider: { "demo" }, modelContext: nil)
        await store.profile.load()
        for height in 180...190 { store.slide { $0.set(.heightCm, int: height) } }
        store.slide { $0.set(.ftpW, int: 210) }
        store.settle()
        await store.profile.settle()
        await store.profile.load()
        #expect(store.athlete.heightCm == 190)
        #expect(store.athlete.ftpW == 210)
        #expect(store.athlete.lthr == 169)
    }

    // MARK: - Pro

    @Test("The price that renews is always the one written large")
    func offers() {
        let first = SteelOffer.monthly(price: "12,99 €", first: "6,49 €")
        #expect(first.price == "12,99 €")
        #expect(first.note.contains("6,49 €"))
        #expect(first.terms.contains("12,99 €"))
        #expect(!SteelOffer.monthly(price: "12,99 €", first: nil).note.contains("6,49 €"))
        #expect(SteelOffer.yearly(price: "99,99 €", perMonth: "8,33 €").terms.contains("99,99 €"))
    }

    @Test("A sign-in closed by the athlete says nothing")
    func signInWords() {
        #expect(SteelSignInFlow.words(CancellationError(), fallback: "x") == nil)
        #expect(SteelSignInFlow.words(URLError(.notConnectedToInternet), fallback: "x") != "x")
        #expect(SteelSignInFlow.words(SharpitAPIError.server, fallback: "x") == "x")
    }

    @Test func aHikeIsNoSportToBuildAWeekOn() {
        #expect(!SteelFirstSports.offered(chosen: ["run"]).contains("hike"))
        #expect(SteelFirstSports.offered(chosen: ["run", "hike"]).contains("hike"))
    }

    @Test func aTimeToBeatIsSentAsOne() throws {
        var draft = OnboardingIntentionDraft()
        draft.kind = .metric
        let swim = try #require(OnboardingMetricPreset.all.first { $0.id == "swim100" })
        draft.choose(swim)
        draft.metricValue = 105
        #expect(draft.goalInput?.lowerIsBetter == true && swim.words(105) == "1:45")
        let bike = try #require(OnboardingMetricPreset.all.first { $0.id == "ftp" })
        draft.choose(bike)
        draft.metricValue = 250
        #expect(draft.goalInput?.lowerIsBetter == false && bike.words(250) == "250 W")
    }

    @Test func aRideKeepsItsCity() {
        var draft = OnboardingIntentionDraft()
        (draft.kind, draft.discipline, draft.formatKey, draft.raceLocation) = (.race, .bike, "BIKE_CUSTOM", "Annecy")
        #expect(draft.goalInput?.location == "Annecy")
    }
}
