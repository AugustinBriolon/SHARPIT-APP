import CoreGraphics
import Foundation
import QuartzCore
import Testing
import UIKit
@testable import Sharpit

/// Jour, Semaine and the track that bends from one to the other.
@Suite("Steel: the times")
struct SteelTimeTests {
    // MARK: - The track

    @Test("The ring starts and ends open at the foot, and a finger on it reads the hour back")
    func theRingReadsAFingerBack() {
        let crown = CGPoint(x: 200, y: 27)
        #expect(SteelTrackGeometry.ringPoint(at: 0.5, crown: crown).y.rounded() == 27)
        #expect(SteelTrackGeometry.ringPoint(at: 0, crown: crown).x < 200)
        for share in [0.0, 0.2, 0.5, 0.83, 1.0] {
            let point = SteelTrackGeometry.ringPoint(at: share, crown: crown)
            #expect(abs(SteelTrackGeometry.ringShare(at: point, crown: crown) - share) < 0.001)
        }
        #expect(SteelTrackGeometry.ringShare(at: CGPoint(x: 190, y: 400), crown: crown) == 0)
        #expect(SteelTrackGeometry.ringShare(at: CGPoint(x: 210, y: 400), crown: crown) == 1)
    }

    /// Drawn before its new size was known, a ring stayed stretched once the iPad had turned.
    @Test("The ring waits for its size to be drawn")
    @MainActor
    func theRingWaitsForItsSize() {
        let view = SteelTrackLayerView(frame: .zero)
        var pose = SteelTrackLayerView.Pose(fold: 0, crown: CGPoint(x: 200, y: 27), rail: .zero, railLength: 331, filled: 0.5, bead: 0, isDark: false)
        view.take(pose)
        view.layoutIfNeeded()
        view.take(pose)
        #expect(!view.layer.needsLayout())
        pose.crown.x = 300
        view.take(pose)
        #expect(view.layer.needsLayout())
    }

    @Test("Unfolded, the track is the rail; folded, the ring's own arc")
    func theTrackGoesFromTheRingToTheRail() {
        let track = SteelTrackGeometry(railLength: 331)
        #expect(abs(track.length(1) - 331) < 0.01)
        #expect(abs(track.length(0) - 151 * SteelTrackGeometry.ringAngle) < 0.01)
        #expect(track.angle(1) == 0)
    }

    // MARK: - Jour

    private func session(
        _ id: String = "tempo", _ sport: V1ActivityType = .run, state: SteelSeatState = .ahead, hour: Double? = 18.5, minutes: Int? = 40, day: Int = 2
    ) -> SteelSession {
        SteelSession(id: id, plannedId: id, sport: sport, name: "Tempo", minutes: minutes, detail: "22 min", day: day, hour: hour, state: state, effort: 0.8)
    }

    @Test("A week said yes to does not ask again, unless a session moved or came")
    func aWeekAgreedTo() {
        let week = [session("a", day: 3), session("b", day: 5)], yes = SteelWeekReading.ahead(week)
        #expect(SteelWeekReading.sentence(for: week, offset: 0).word == "ça te va ?")
        #expect(SteelWeekReading.sentence(for: week, offset: 0, agreed: yes).word == "c’est parti.")
        #expect(SteelWeekReading.sentence(for: [session("a", state: .done, day: 3), week[1]], offset: 0, agreed: yes).word == "c’est parti.")
        #expect(SteelWeekReading.sentence(for: [week[0], session("b", day: 6)], offset: 0, agreed: yes).word == "ça te va ?")
        #expect(SteelWeekReading.sentence(for: week + [session("c", day: 6)], offset: 0, agreed: yes).word == "ça te va ?")
    }

    @Test("The morning says the session, its hour nearing says how long is left")
    func theSentenceFollowsTheSession() {
        let facts = SteelDayFacts(sessions: [session()], bedtime: 22.5, wake: 6.8)
        let morning = SteelDayReading.sentence(for: facts, at: 7.3)
        #expect(morning.lead == "Cours ce soir,")
        #expect(morning.word == "40 minutes.")
        #expect(morning.action == .openSession("tempo"))
        #expect(SteelDayReading.sentence(for: facts, at: 18.1).word == "dans 24 min.")
        #expect(SteelDayReading.sentence(for: facts, at: 19).word == "maintenant.")
        // Long past its hour, it is asked about rather than taken for done.
        #expect(SteelDayReading.sentence(for: facts, at: 20.5).word == "c’est fait ?")
        #expect(SteelDayReading.sentence(for: facts, at: 22).lead == "Couche-toi vers")
    }

    @Test("A cautious morning and a hard session: the decision is the sentence, never a footnote")
    func theDecisionComesFirst() {
        for code in VerdictStateCode.knownOrdered {
            let stance = SteelDayStance(code)
            let facts = SteelDayFacts(sessions: [session()], instruction: "Baisse l’intensité de la séance prévue.", stance: stance, cause: "Nuit trop courte", bedtime: 22.5, wake: 6.8)
            for hour in [7.3, 12, 17.5, 18.4] {
                let said = SteelDayReading.sentence(for: facts, at: hour)
                #expect((said.action == .ease("tempo")) == (stance != .free))
            }
        }
        let facts = SteelDayFacts(sessions: [session()], stance: .easy, cause: "Nuit trop courte")
        let said = SteelDayReading.sentence(for: facts, at: 9)
        #expect(said.lead == "Reste facile,")
        #expect(said.word == "allège ta séance.")
        #expect(said.why == "Nuit trop courte\nTempo à 18 h 30")
        // Its hour has come: nothing of it is left to change.
        #expect(SteelDayReading.sentence(for: facts, at: 18.6).word == "maintenant.")
    }

    @Test("An easy session is not eased, nor a lift, nor one already answered")
    func theDecisionIsNotRepeated() {
        var easy = session()
        easy.effort = SteelSessionReading.effort(of: "ENDURANCE")
        for other in [easy, session("lift", .strength)] {
            #expect(SteelDayReading.sentence(for: SteelDayFacts(sessions: [other], stance: .easy), at: 9).action == .openSession(other.id))
        }
        // A tempo done this morning leaves the evening's one to ease.
        let second = SteelDayFacts(sessions: [session("ride", .bike, state: .done, hour: 7), session()], stance: .rest)
        #expect(SteelDayReading.sentence(for: second, at: 11).lead == "Repose-toi,")
    }

    @Test("A session without an hour is still said")
    func aSessionWithoutAnHour() {
        let sentence = SteelDayReading.sentence(for: SteelDayFacts(sessions: [session(hour: nil)]), at: 9)
        #expect(sentence.lead == "Cours aujourd’hui,")
    }

    @Test("Once all is done, a meal, then the night")
    func theEveningSaysTheNight() {
        let facts = SteelDayFacts(sessions: [session(state: .done)], caloriesLeft: 550, bedtime: 22.5, wake: 6.8)
        #expect(SteelDayReading.sentence(for: facts, at: 15).action == .openFood)
        let night = SteelDayReading.sentence(for: facts, at: 20)
        #expect(night.lead == "Couche-toi vers")
        #expect(night.word == "22 h 30.")
    }

    @Test("Nothing planned is rest, never an empty page; sick, nothing is asked")
    func restAndIllness() {
        #expect(SteelDayReading.sentence(for: SteelDayFacts(), at: 10).lead == "Repose-toi,")
        let sick = SteelDayReading.sentence(for: SteelDayFacts(sessions: [session()], status: .sick), at: 10)
        #expect(sick.action == .openStatus)
    }

    @Test("The ring covers the day the athlete lives, a bedtime past midnight included")
    func theRingCoversTheDay() {
        let late = SteelDayFacts(bedtime: 24.5, wake: 8)
        #expect(late.hours == 8...24.5)
        #expect(late.share(of: 8) == 0)
        #expect(late.share(of: 30) == 1)
        #expect(SteelWords.clock(24.5) == "0 h 30")
        #expect(SteelWords.clock(18, in: .english) == "18:00")
        #expect(SteelWords.clock(18.5, in: .english) == "18:30")
        // A wake-up missing or read wrong still leaves a day to stand on.
        #expect(SteelDayFacts(bedtime: 9, wake: 2).hours == 4...14)
    }

    @Test("A ring is full once its goal is reached, and never empty when the measure is known")
    func gaugesStandAgainstTheBand() throws {
        #expect(SteelGauge.sleep(minutes: nil, target: 480).says == "—")
        // Seven hours slept of eight are seven eighths of the ring.
        #expect(SteelGauge.sleep(minutes: 420, target: 480).filled == 0.875)
        #expect(SteelGauge.sleep(minutes: 540, target: 480).filled == 1)
        #expect(SteelGauge.recovery(score: 72).filled == 0.72)
        #expect(SteelGauge.recovery(score: nil).says == "—")
        #expect(SteelGauge.fuel(eaten: 1_200, goal: 2_400).filled == 0.5)
        #expect(SteelGauge.fuel(eaten: 1_200, goal: 0).filled == nil)
        #expect(SteelGauge.effort(score: 9.7, low: 7.7, high: 12.7).filled == 1)
        #expect(SteelGauge.effort(score: 4, low: 8, high: 12).filled == 0.5)
        #expect(SteelGauge.effort(score: 10.5, low: nil, high: nil).filled == 0.5)
        #expect(SteelGauge.fuel(eaten: 0, goal: 2_400).says == "à noter")
        // The same figure at both ends must not divide by nothing.
        #expect(SteelGauge.place(60, in: 60...60).isFinite)
    }

    @Test("A day gone by is told, and asks for nothing")
    func aPastDayIsTold() {
        let facts = SteelDayFacts(sessions: [session(state: .done)], bedtime: 22.5, wake: 6.8, isPast: true)
        #expect(SteelDayReading.sentence(for: facts, at: 20).word == "c’est fait.")
        #expect(SteelDayReading.sentence(for: SteelDayFacts(sessions: [session(state: .missed)], isPast: true), at: 24).word == "pas faite.")
        #expect(SteelDayReading.sentence(for: SteelDayFacts(bedtime: 22.5, isPast: true), at: 24).lead == "Jour de repos,")
    }

    @Test("A day turned to keeps what was read of the ones beside it")
    func daysStayRead() async throws {
        let store = SteelDemo.dayStore(.day)
        await store.load()
        // Read a moment later when the app opens: asked for here, not waited for.
        await store.readBeside(TrainingDayId.today())
        let today = TrainingDayId.today(), yesterday = try #require(TrainingDayId.previous(today))
        // Read ahead, never past today.
        #expect(SteelDayStore.beside(today) == [yesterday])
        #expect(store.reads[yesterday]?.sleep != nil)
        await store.select(day: try #require(TrainingDayId.date(yesterday)))
        #expect(store.sleep?.trainingDayId == yesterday)
        #expect(store.reads[today]?.sleep != nil)
        #expect(store.facts(sessions: []).isPast)
        #expect(!store.facts(sessions: [], on: today).isPast)
    }

    @Test("A day over is summed up, never left at an hour")
    func aDayOverIsClosed() {
        var ride = session("ride", state: .done)
        ride.minutes = 60
        var facts = SteelDayFacts(sessions: [session(state: .done), ride], bedtime: 22.5, wake: 6.8, strain: 14.2)
        let night = SteelDayReading.sentence(for: facts, at: 22.5, now: 23)
        #expect(night.small == "Journée finie" && night.symbol != nil)
        #expect(night.lead == "2 séances," && night.why == "Effort 14,2")
        // Looked at from noon, the evening is still ahead.
        #expect(SteelDayReading.sentence(for: facts, at: 22.5, now: 12).symbol == nil)
        facts.isPast = true
        #expect(SteelDayReading.sentence(for: facts, at: 22.5).symbol != nil)
        #expect(SteelDayReading.sentence(for: facts, at: 12).symbol == nil)
        // Before the first night is read, the small hours are the night's.
        #expect(SteelDayReading.sentence(for: SteelDayFacts(), at: 7, now: 2).lead == "Dors encore,")
    }

    @Test("The ring's colours come from the heart, a session's own first, and silence stays silent")
    func theDayHasItsHeat() throws {
        let calm = stride(from: 6.0, to: 12, by: 1.0 / 6).map { SteelBeat(hour: $0, bpm: 58) }
        let heat = SteelDayHeat(beats: calm, bouts: [.init(start: 8, hours: 1, beats: [170, 175, 172], effort: 0.5)], hours: 6...22, rest: 50, top: 190)
        #expect(heat.levels.count == SteelDayHeat.steps)
        #expect(try #require(heat.levels[2]) < 0.4)
        #expect(try #require(heat.levels[15]) > 0.75)
        #expect(heat.bpm(at: 8.5) == 175 && heat.bpm(at: 20) == nil)
        #expect(heat.levels[SteelDayHeat.steps - 1] == nil)
        // A short gap is crossed, not a long one.
        let holed = SteelDayHeat(beats: calm.filter { !(9...9.5).contains($0.hour) }, hours: 6...22)
        #expect(holed.bpm(at: 9.3) != nil)
        let left = SteelDayHeat(beats: calm.filter { !(7...10).contains($0.hour) }, hours: 6...22)
        #expect(left.bpm(at: 8.5) == nil)
        // Yet the ring never shows a hole: an hour not read is a calm one, whatever stands beside it.
        let run = SteelDayHeat(bouts: [.init(start: 8, hours: 1, beats: [151, 152], effort: 0.6)], hours: 6...22, rest: 50, top: 194).tints(isDark: false)
        #expect(run.last == SteelColor.rgb(SteelDayHeat.calm, isDark: false) && run.first == run.last && run[15] != run.last)
        // With no pulse at all, moving still shows: a walk, then a ride known by its energy alone.
        let moved = SteelDayHeat(moves: stride(from: 9.0, to: 10, by: 1.0 / 6).map { SteelMove(hour: $0, steps: 1_000) } + stride(from: 14.0, to: 15, by: 1.0 / 6).map { SteelMove(hour: $0, kcal: 90) }, hours: 6...22)
        #expect(try #require(moved.levels[20]) > 0.55 && (try #require(moved.levels[50])) > 0.6)
        #expect(moved.tints(isDark: false)[80] == SteelColor.rgb(SteelDayHeat.calm, isDark: false))
        #expect(moved.steps(around: 9.5) == 6_000 && moved.steps(around: 14.5) == nil)
        #expect(SteelDayHeat.level(of: SteelMove(hour: 9, steps: 30)) == SteelDayHeat.calm)
        // The watch's day by the server, silences left to what the iPhone read.
        let watched = SteelBeat.read(V1DayHeart(slotMinutes: 10, bpm: [54, nil, 60]))
        #expect(watched.count == 2 && abs(watched[1].hour - 25.0 / 60) < 0.001)
        #expect(SteelBeat.merged(watched, [SteelBeat(hour: 0.1, bpm: 99), SteelBeat(hour: 0.25, bpm: 58)]).map(\.bpm) == [54, 58, 60])
        // An easy run is far from red.
        #expect((0.55...0.68).contains(SteelDayHeat.level(bpm: 151, rest: 50, top: 194)))
        // With no heart at all, an effort still warms its hour.
        let bare = SteelDayHeat(bouts: [.init(start: 8, hours: 1, effort: 0.8)], hours: 6...22)
        #expect(bare.levels.compactMap(\.self).count == 6)
        #expect(SteelDayHeat.level(bpm: 40, rest: 50, top: 190) == 0.34 && SteelDayHeat.level(bpm: 210, rest: 50, top: 190) == 0.94)
    }

    // MARK: - Semaine

    @Test("A week over has no free day left, and its nine columns follow the week shown")
    func farWeeks() {
        #expect(SteelWeekReading.freeDay(for: [], today: 9) == nil)
        #expect(SteelWeeksStore.offsets(around: 0) == Array(-7...1))
        #expect(SteelWeeksStore.offsets(around: -20) == Array(-20 ... -12))
        #expect(SteelWeeksStore.offsets(around: 5) == Array(-3...5))
    }

    @Test("The week's sentence says what is left, then how it went")
    func theWeekSentence() {
        let three = ["a", "b", "c"].map { session($0) }
        #expect(SteelWeekReading.sentence(for: three, offset: 0).lead == "Encore 3 séances,")
        #expect(SteelWeekReading.sentence(for: [session()], offset: 0).lead == "Encore une séance,")
        #expect(SteelWeekReading.sentence(for: three.map { var done = $0; done.state = .done; return done }, offset: 0).word == "bonne semaine.")
        #expect(SteelWeekReading.sentence(for: [], offset: 1).ask == .fill)
        #expect(SteelWeekReading.sentence(for: [], offset: -3).word == nil)
        // The review is only written for the week that ended last.
        #expect(SteelWeekReading.sentence(for: [session(state: .missed)], offset: -4).ask == nil)
    }

    @Test("A missed session is caught up on the first free day, never in the past")
    func theFreeDay() {
        let week = [session("a", state: .missed, day: 0), session("b", day: 2), session("c", day: 3)]
        #expect(SteelWeekReading.freeDay(for: week, today: 2) == 4)
        #expect(SteelWeekReading.freeDay(for: (0..<7).map { session("\($0)", day: $0) }, today: 0) == nil)
    }

    @Test("Two sessions of one day stand side by side, the earlier on the left")
    func twoOnADay() {
        let (morning, evening) = (session("ride", .bike, hour: 7.5), session())
        let week = [evening, morning, session("other", day: 4)]
        #expect(SteelWeekReading.aside(morning, among: week) == -10)
        #expect(SteelWeekReading.aside(evening, among: week) == 10)
        #expect(SteelWeekReading.aside(week[2], among: week) == 0)
    }

    @Test("Two trips over the same days keep a line each, the same place told twice only one")
    @MainActor func tripsOfAWeek() throws {
        let monday = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 21)))
        func trip(_ id: String, _ place: String, _ from: Int, _ to: Int) -> CoachMemoryEntry {
            CoachMemoryEntry(id: id, type: .travel, locationLabel: place, startDate: monday.addingTimeInterval(Double(from) * 86_400 + 43_200), endDate: monday.addingTimeInterval(Double(to) * 86_400 + 43_200))
        }
        let week = SteelTrip.week(of: [trip("b", "Lyon, France", 3, 9), trip("a", "Annecy", -2, 4), trip("c", "lyon", 5, 6), trip("d", "Nice", 8, 9)], from: monday)
        #expect(week.map(\.place) == ["Annecy", "Lyon"])
        #expect(week.map(\.days) == [0...4, 3...6])
        // Side by side while they share days, on the same strand again after.
        let apart = SteelTrip.week(of: [trip("a", "Annecy", 0, 2), trip("b", "Lyon", 2, 4), trip("c", "Nice", 4, 4), trip("d", "Metz", 6, 6)], from: monday)
        let journeys = SteelJourney.gathered(apart)
        #expect(journeys.map(\.days) == [0...4, 6...6])
        #expect(journeys.map(\.strands) == [[0, 1, 0], [0]])
        #expect(journeys.map(\.width) == [2, 1])
    }

    @Test("The offer counts only the changes kept")
    func whatTheOfferSpares() throws {
        let changes = try JSONDecoder().decode([V1AdaptChange].self, from: Data(#"""
        [{ "action": "MODIFY", "sessionId": "tempo", "durationMin": 30, "reason": "" },
         { "action": "REMOVE", "sessionId": "swim", "reason": "" },
         { "action": "MODIFY", "sessionId": "long", "reason": "plus doux" }]
        """#.utf8))
        let before = ["tempo": 40, "swim": 45, "long": 65]
        #expect(SteelWeekOffer.spared(in: changes, kept: [0, 1, 2], before: before) == 55)
        #expect(SteelWeekOffer.spared(in: changes, kept: [0], before: before) == 10)
    }

    // MARK: - Sessions

    @Test("Plan's entries keep their day, hour and state")
    func sessionsFromEntries() throws {
        let day = try #require(TrainingDayId.date("2026-12-23"))
        let planned = V1PlannedSessionItem(id: "p", date: day, startTime: "18:05", title: " ", type: "SWIM", durationMin: 45, intensity: "VO2MAX", isKey: true)
        let read = SteelSessionReading.session(from: .planned(planned))
        #expect(read.day == 2)
        #expect(read.name == "Natation")
        #expect(read.hour.map(SteelWords.clock) == "18 h 05")
        #expect(read.effort == 1)
        #expect(read.shape == nil)
        #expect(read.canMove)
        #expect(SteelSessionReading.session(from: .missed(planned)).state == .missed)
    }

    @Test("A title does not repeat the sport its sign already says")
    func titles() {
        #expect(SteelSessionReading.titled("Course · Endurance 9km", sport: .run).name == "Endurance 9km")
        let mobility = SteelSessionReading.titled("Mobilité · Hanches et jambes", sport: .strength)
        #expect(mobility.name == "Mobilité" && mobility.detail == "Hanches et jambes")
        #expect(SteelSessionReading.titled("Sortie longue", sport: .run).name == "Sortie longue")
        #expect(SteelSessionReading.titled(nil, sport: .swim).name == "Natation")
    }

    @Test("The main step says its length and its aim")
    func theMainStep() throws {
        let day = try #require(TrainingDayId.date("2026-12-23"))
        let steps = V1PlannedSessionBreakdown(steps: [
            V1PlannedSessionStep(key: "a", label: "Échauffement", kind: "warmup", seconds: 600),
            V1PlannedSessionStep(key: "b", label: "Bloc", target: "5:20–5:38/km", repeatCount: 3, kind: "interval", seconds: 480),
        ])
        let item = V1PlannedSessionItem(id: "p", date: day, type: "RUN", breakdown: steps)
        #expect(SteelSessionReading.session(from: .planned(item)).detail == "3 × 8 min, 5:20–5:38/km")
    }

    @Test("A strength session says how many exercises it holds, not the dose of one")
    func theNumberOfExercises() throws {
        let day = try #require(TrainingDayId.date("2026-12-23"))
        let steps = V1PlannedSessionBreakdown(steps: [V1PlannedSessionStep(key: "a", label: "Clamshell", detail: "1 × 10 par côté", kind: "interval")])
        func item(_ names: [String]) -> V1PlannedSessionItem {
            V1PlannedSessionItem(
                id: "p", date: day, type: "STRENGTH",
                strengthPrescription: StrengthExerciseDraft.prescription(names.map { StrengthExerciseDraft(name: $0) }), breakdown: steps
            )
        }
        #expect(SteelSessionReading.session(from: .planned(item(["Clamshell", "Planche"]))).detail == SteelLiftWords.count(2))
        #expect(SteelLiftWords.count(1) != SteelLiftWords.count(2))
        #expect(SteelSessionReading.session(from: .planned(item([]))).detail == "1 × 10 par côté")
    }

    @Test("A session's outline rises with its work and never leaves its frame")
    func theOutline() throws {
        let profile = SteelProfile([.init(seconds: 600, effort: 0.38), .init(seconds: 1_200, effort: 0.9), .init(seconds: 480, effort: 0.32)])
        let middle = profile.rise[profile.rise.count / 2]
        #expect(middle > 0.8)
        #expect(try #require(profile.rise.first) < 0.5)
        #expect(profile.rise.allSatisfy { (0...1).contains($0) })
        #expect(SteelProfile([]).rise.count == 2)
    }

    // MARK: - Reading

    @MainActor
    @Test("Two reads crossing never leave the page waiting", arguments: [SteelDemo.empty, .offline, .day])
    func crossingReadsSettle(state: SteelDemo) async {
        let store = SteelDemo.dayStore(state)
        async let first: Void = store.load()
        async let second: Void = store.load()
        _ = await (first, second)
        await store.load()
        #expect(store.today.phase != .loading)
        #expect(store.isWaitingForData == (state == .empty))
    }

    @Test("A session the plan asked for says how it went and colours its check; another has no score")
    func aScoreStandsForTheLength() {
        let planned = V1ActivityPlannedSession(id: "p", title: "Course · Tempo", analysis: V1PlannedSessionAnalysis(
            complianceScore: 74.6, verdict: "LONGER", summary: nil, remarks: nil, strengths: nil, improvements: nil, scoreTags: nil, recommendation: nil, physicalReassessments: nil
        ))
        func read(_ planned: V1ActivityPlannedSession?) -> SteelSession? {
            let run = V1ActivityListItem(id: "a", type: .run, date: .now, title: "Tempo", duration: 2_520, plannedSession: planned)
            return PlanEntryBuilder.entries(planned: [], activities: [run]).first.map { SteelSessionReading.session(from: $0) }
        }
        #expect(read(planned)?.score == 75 && read(planned)?.detail == "Plus longue que prévu" && read(planned)?.isAsPlanned == false && read(planned)?.minutes == 42)
        #expect(read(nil)?.score == nil && read(nil)?.isAsPlanned == false)
    }

    @Test("A battery is drawn over its whole day, holes kept, and not at all without a level")
    func theBatteryOfADay() throws {
        let factor = try #require(SteelFactor(day: [80, nil, 78, nil]))
        #expect(factor.values == [80, nil, 78, nil] && factor.axis.map(\.at) == [0, 0.25, 0.5, 0.75])
        #expect(SteelFactor(day: []) == nil && SteelFactor(day: [nil, 60]) == nil)
        // A finger over a hole, or past the last level, rests on the closest one.
        #expect(factor.nearest(to: 0, width: 312) == 0 && factor.nearest(to: 90, width: 312) == 0 && factor.nearest(to: 312, width: 312) == 2)
        #expect(factor.point(at: 0, in: CGSize(width: 312, height: 112)) == CGPoint(x: 6, y: 6) && factor.point(at: 1, in: CGSize(width: 312, height: 112)) == nil)
        let day = SteelBattery(slots: Array(repeating: 62, count: 86) + [58, nil, nil])
        #expect(day.reading()?.level == 58 && day.reading()?.hour == "14 h 20")
        #expect(day.reading(at: 0)?.level == 62 && day.reading(at: 87) == nil)
        #expect(SteelBattery(slots: [nil]).reading() == nil && SteelBattery().reading(at: 4) == nil)
        // Only a computed one is told apart: a server that says no source sent the watch's.
        #expect(SteelBattery(V1DayHeart(slotMinutes: 10, bpm: [], battery: [60, nil], batterySource: "sharpit")) == SteelBattery(slots: [60, nil], isMeasured: false))
        #expect(SteelBattery(V1DayHeart(slotMinutes: 10, bpm: [], battery: [60])).isMeasured && SteelBattery(V1DayHeart(slotMinutes: 10, bpm: [54])).levels.isEmpty)
    }
}
