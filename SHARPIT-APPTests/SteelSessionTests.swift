import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Sharpit

/// A session's pages: what is read of it, what a change makes of it, what was done against what was asked.
@Suite("Steel: the session")
struct SteelSessionTests {
    private let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23)) ?? .now

    /// 8 min, 2 × (20 s + 40 s), 22 min, 8 min.
    private func tempo(minutes: Int = 40, isStructured: Bool = true) throws -> V1PlannedSessionItem {
        let steps = try JSONDecoder().decode(JSONValue.self, from: Data(#"""
        {"version":1,"sport":"RUN","blocks":[{"kind":"step","step":{"kind":"warmup","duration":{"type":"time","seconds":480},"target":{"metric":"none"}}},
         {"kind":"repeat","iterations":2,"steps":[{"kind":"interval","duration":{"type":"time","seconds":20}},{"kind":"recovery","duration":{"type":"time","seconds":40}}]},
         {"kind":"step","step":{"kind":"interval","duration":{"type":"time","seconds":1320},"target":{"metric":"pace","zone":3}}},
         {"kind":"step","step":{"kind":"cooldown","duration":{"type":"time","seconds":480}}}]}
        """#.utf8))
        return V1PlannedSessionItem(
            id: "tempo", date: day, startTime: "18:00", title: "Course · Tempo", type: "RUN", durationMin: minutes, intensity: "THRESHOLD", load: 35,
            endurancePrescription: isStructured ? steps : nil,
            breakdown: V1PlannedSessionBreakdown(steps: [
                V1PlannedSessionStep(key: "0-0", label: "Échauffement", detail: "8 min", group: "0", kind: "warmup", seconds: 480, guideCeiling: "max 5:38/km", guideFeel: "RPE 2–4 · monte progressivement"),
                V1PlannedSessionStep(key: "1-0", label: "Bloc", detail: "20 s", group: "1", repeatCount: 2, kind: "interval", seconds: 20),
                V1PlannedSessionStep(key: "1-1", label: "Récup", detail: "40 s", group: "1", repeatCount: 2, kind: "recovery", seconds: 40),
                V1PlannedSessionStep(key: "2-0", label: "Bloc", detail: "22 min", target: "5:20–5:38/km", group: "2", notes: "La même allure, du début à la fin", kind: "interval", seconds: 1_320),
                V1PlannedSessionStep(key: "3-0", label: "Retour au calme", detail: "8 min", group: "3", kind: "cooldown", seconds: 480),
            ], derived: !isStructured)
        )
    }

    // MARK: - To come

    @Test("Each step reads as a line, a set as one, and « Bloc » takes the session's name")
    func theStepsAreRead() throws {
        for isStructured in [true, false] {
            let legs = SteelLegReading.legs(of: try tempo(isStructured: isStructured))
            #expect(legs.map(\.name) == ["Échauffement", "Accélérations", "Tempo", "Retour au calme"])
            #expect(legs.map(\.dose) == ["8 min", "2 × 20 s", "22 min", "8 min"])
            #expect(legs[2].aim == "5:20 à 5:38")
            #expect(legs[2].tip == "La même allure, du début à la fin.")
            #expect(legs[0].tip == "Monte progressivement. Effort 2-4 sur 10. Max 5:38/km.")
            #expect(legs[1].tip == "40 s tranquilles après chacun.")
            #expect(legs.map(\.seconds) == [480, 120, 1_320, 480])
            #expect(legs.allSatisfy { ($0.block != nil) == isStructured })
        }
    }

    @Test("A target keeps its unit unless the sport says it")
    func theAimIsShort() {
        #expect(SteelLegReading.aim("5:20–5:38/km") == "5:20 à 5:38")
        #expect(SteelLegReading.aim("1:46 – 1:51 /100 m") == "1:46 à 1:51")
        #expect(SteelLegReading.aim("137–145 W") == "137 à 145 W")
        #expect(SteelLegReading.aim("max 5:38/km") == "max 5:38")
    }

    @Test("Metres are drawn as long as the session's own time makes them, and never guessed without it")
    func aSwimIsDrawnFromItsTime() {
        func swim(minutes: Int?) -> V1PlannedSessionItem {
            V1PlannedSessionItem(id: "s", date: day, type: "SWIM", durationMin: minutes, endurancePrescription: .object([
                "version": .number(1), "sport": .string("SWIM"),
                "blocks": .array([400.0, 1_200].map { metres in
                    .object(["kind": .string("step"), "step": .object([
                        "kind": .string("interval"), "duration": .object(["type": .string("distance"), "meters": .number(metres)]),
                    ])])
                }),
            ]))
        }
        #expect(SteelLegReading.legs(of: swim(minutes: 40)).map(\.seconds) == [600, 1_800])
        #expect(SteelLegReading.shape(of: SteelLegReading.legs(of: swim(minutes: nil))) == nil)
    }

    @Test("A step nudged moves the session's length, its load, and only what changed is sent")
    func aNudgeIsSmall() throws {
        let edit = SteelSessionEdit(item: try tempo())
        #expect(!edit.isChanged)
        #expect(edit.load == 35)
        let main = try #require(edit.mainLeg)
        #expect(main.name == "Tempo")
        edit.nudge(main, by: -1)
        #expect(edit.minutes == 39)
        #expect(edit.legs[2].dose == "21 min")
        #expect(edit.load.map { $0 < 35 && $0 > 32 } == true)
        let sent = edit.draft.changes(from: edit.original).values
        #expect(Set(sent.keys) == ["durationMin", "endurancePrescription"])
        edit.nudge(edit.legs[1], by: 1)
        #expect(edit.legs[1].dose == "3 × 20 s")
        #expect(edit.minutes == 40)
        edit.undo()
        #expect(!edit.isChanged)
    }

    @Test("Shorter is a round figure taken out of the main stretch, and never a stub")
    func shorterCutsTheMainStretch() throws {
        let short = try #require(SteelSessionEdit(item: try tempo()).shorter())
        #expect(short.minutes == 30)
        #expect(short.effect == "Tempo : 12 min au lieu de 22 min")
        #expect(SteelSessionEdit(item: try tempo(minutes: 20)).shorter() == nil)
        // Without steps to cut, the length alone changes: the server writes the steps again.
        let plain = try #require(SteelSessionEdit(item: try tempo(isStructured: false)).shorter())
        #expect(plain.minutes == 30)
        #expect(plain.effect == nil)
    }

    @Test("The plan read again never takes a change out of the athlete's hands")
    func aReadDoesNotUndoAChange() throws {
        let edit = SteelSessionEdit(item: try tempo())
        edit.shift(by: 2)
        #expect(edit.hour == 18.5)
        edit.take(V1PlannedSessionItem(id: "tempo", date: day, type: "RUN", durationMin: 60))
        #expect(edit.minutes == 40)
        edit.undo()
        edit.take(V1PlannedSessionItem(id: "tempo", date: day, type: "RUN", durationMin: 60))
        #expect(edit.minutes == 60)
        #expect(edit.hour == nil)
        edit.shift(by: 1)
        #expect(edit.hour == 18)
    }

    @Test("Once kept, the advice stays and the load is the one the change made, until the server speaks")
    func aKeptChangeKeepsItsAdvice() throws {
        let item = try tempo()
        let edit = SteelSessionEdit(item: item)
        edit.draft = try #require(edit.shorter()).draft
        let load = try #require(edit.load)
        let sent = item.applying(edit.draft)
        edit.keep(sent)
        #expect(!edit.isChanged)
        #expect(edit.load == load && load < 30)
        #expect(edit.legs[2].tip == "La même allure, du début à la fin.")
        edit.take(sent)
        #expect(edit.load == load)
        edit.take(try tempo(minutes: 30))
        #expect(edit.load == 35)
    }

    @Test("The last time is the last of the same name, whatever came since")
    func theLastTimeHasTheSameName() {
        func done(_ id: String, _ title: String, _ daysAgo: Double) -> V1ActivityListItem {
            V1ActivityListItem(id: id, type: .run, date: day.addingTimeInterval(-daysAgo * 86_400), title: title, duration: 2_400, distanceM: 7_000)
        }
        let list = [done("a", "Course · Tempo", 20), done("b", "tempo", 9), done("c", "Endurance", 2), done("d", "Tempo", -1)]
        #expect(SteelSessionDesk.last(like: "Tempo", sport: .run, before: day, in: list)?.id == "b")
        #expect(SteelSessionDesk.last(like: "Tempo", sport: .bike, before: day, in: list) == nil)
        #expect(SteelMeasureWords.pace(of: list[0]) == "5:43")
    }

    // MARK: - Done

    private func recording(_ type: String = "RUN", metrics: String = #""distanceM":6000,"avgHr":150"#, watts: Bool = false, cadence: Int? = nil, hasStream: Bool = true) throws -> SteelRecording {
        let key = ["RUN": "runMetrics", "BIKE": "bikeMetrics", "HIKE": "hikeMetrics", "SWIM": "swimMetrics"][type] ?? "runMetrics"
        let detail = try JSONDecoder().decode(V1ActivityDetail.self, from: Data(#"{"id":"r","type":"\#(type)","date":"2026-12-09T18:31:00Z","duration":1800,"load":40,"\#(key)":{\#(metrics)}}"#.utf8))
        // Half an hour: ten minutes at 3 m/s, ten at 3.7, ten at 3.3.
        var distance = 0.0
        let samples = (0...360).map { index -> String in
            let speed = index < 120 ? 3.0 : index < 240 ? 3.7 : 3.3
            defer { distance += speed * 5 }
            return #"{"t":\#(index * 5),"d":\#(distance),"alt":\#(40 + index % 3),"hr":\#(index < 120 ? 130 : 165),"speed":\#(speed)\#(watts ? #","watts":\#(100 + index % 50)"# : "")\#(cadence.map { ",\"cadence\":\($0)" } ?? "")}"#
        }
        let stream = try JSONDecoder().decode(V1ActivityStreamPayload.self, from: Data(#"""
        {"available":true,"path":null,"samples":[\#(samples.joined(separator: ","))],"stats":null,"analysis":{"hr":{"zones":[
         {"id":"1","label":"","shortLabel":"","seconds":600,"percent":33,"min":0,"max":136},{"id":"2","label":"","shortLabel":"","seconds":0,"percent":0,"min":136,"max":150},
         {"id":"3","label":"","shortLabel":"","seconds":0,"percent":0,"min":150,"max":157},{"id":"4","label":"","shortLabel":"","seconds":1200,"percent":67,"min":157,"max":168},
         {"id":"5","label":"","shortLabel":"","seconds":0,"percent":0,"min":168,"max":null}]}}}
        """#.utf8))
        return SteelRecording(detail: detail, stream: hasStream ? stream : nil)
    }

    @Test("A run opens on the heart, every line on the same points")
    func aRunIsRead() throws {
        let run = try recording()
        #expect(run.opening == .heart)
        #expect(run.measures.map(\.kind) == [.distance, .pace, .heart])
        #expect(run.measures.allSatisfy { $0.rise.count == SteelMeasure.points + 1 && $0.hues.dark.count == $0.rise.count })
        #expect(run.measures.flatMap(\.rise).allSatisfy { (0...1).contains($0) })
        let heart = try #require(run.measures.first { $0.kind == .heart })
        #expect(heart.total == "150")
        #expect(heart.reading(at: 0.1) == "130")
        #expect(heart.reading(at: 0.9) == "165")
        // Above the fourth zone's floor it is warmer than under the second's.
        #expect(heart.heat[20] < 0.46 && heart.heat[200] > 0.74)
        let distance = try #require(run.measures.first { $0.kind == .distance })
        #expect(distance.total == "6 km")
        #expect(distance.splits.count == 6)
        #expect(distance.splits.first?.pace == "5:33")
    }

    @Test("Typed by hand, a session keeps its figures and draws nothing")
    func withoutARecordingNothingIsDrawn() throws {
        let run = try recording(hasStream: false)
        #expect(run.opening == nil)
        #expect(run.measures.map(\.total) == ["6 km", "5:00", "150"])
        #expect(run.measures.allSatisfy { !$0.isDrawn })
        #expect(!run.hasRoute)
        #expect(SteelMeasure(kind: .pace, total: "—", unit: "").reading(at: 0.5) == "—")
    }

    @Test("On a bike the power leads and the heart has its own line")
    func aRideIsRead() throws {
        let ride = try recording("BIKE", metrics: #""distanceM":15000,"elevationM":120,"avgPower":124,"avgHr":120"#, watts: true)
        #expect(ride.opening == .power)
        #expect(ride.measures.map(\.kind) == [.distance, .speed, .power, .climb, .heart])
        #expect(ride.measures[1].total == "30")
    }

    @Test("A band is read from the server's own words")
    func theBandIsRead() {
        let pace = SteelComparison.band("5:20–5:38/km")
        #expect(pace?.kind == .pace)
        #expect(pace.map { abs($0.range.lowerBound - 1_000 / 338) < 0.001 && abs($0.range.upperBound - 1_000 / 320) < 0.001 } == true)
        #expect(SteelComparison.band("137–145 W") == .init(kind: .power, range: 137...145))
        #expect(SteelComparison.band("145–155 bpm")?.kind == .heart)
        #expect(SteelComparison.band("1:46–1:51/100 m")?.kind == .swimPace)
        #expect(SteelComparison.band("Bande légère") == nil)
        #expect(SteelComparison.band(nil) == nil)
    }

    @Test("The score says what it is made of: the time, and the time in the band")
    func theSessionIsHeldAgainstItsPlan() throws {
        let asked = V1PlannedSessionItem(id: "p", date: day, title: "Tempo", type: "RUN", durationMin: 40, intensity: "THRESHOLD", load: 50, breakdown: V1PlannedSessionBreakdown(steps: [
            V1PlannedSessionStep(key: "0-0", label: "Échauffement", detail: "20 min", group: "0", kind: "warmup", seconds: 1_200),
            // 3.7 m/s is 4:30.
            V1PlannedSessionStep(key: "1-0", label: "Bloc", detail: "20 min", target: "4:25–4:35/km", group: "1", kind: "interval", seconds: 1_200),
        ]))
        #expect(SteelComparison.why(SteelComparison.parts(try recording(), asked: asked)) == "30 min sur 40, dont 10 sur 20 dans la cible")
        let free = V1PlannedSessionItem(id: "p", date: day, type: "RUN", durationMin: 40)
        #expect(SteelComparison.why(SteelComparison.parts(try recording(), asked: free)) == "30 min sur 40")
        #expect(SteelComparison.parts(try recording(), asked: asked) == [.minutes(done: 30, asked: 40), .target(held: 10, asked: 20, band: "4:25–4:35/km")])
        // A step ended by hand has no length to be held against.
        let byHand = V1PlannedSessionItem(id: "p", date: day, title: "Tempo", type: "RUN", durationMin: 40, intensity: "THRESHOLD", breakdown: V1PlannedSessionBreakdown(steps: [
            V1PlannedSessionStep(key: "0-0", label: "Bloc", detail: "au bouton", target: "4:25–4:35/km", group: "0", kind: "interval"),
        ]))
        #expect(SteelComparison.parts(try recording(), asked: byHand) == [.minutes(done: 30, asked: 40)])
        #expect(SteelComparison.why([.exercises(done: 5, asked: 6, missed: ["Planche"])]) == "5 exercices sur 6" && SteelComparison.why([]) == nil)
    }

    @Test("The words of an effort come back from the figure they were kept as")
    func theEffortComesBack() {
        for word in SteelEffortWord.allCases { #expect(SteelEffortWord(rpe: Double(word.rawValue)) == word) }
        #expect(SteelEffortWord(rpe: 10) == .veryHard)
        #expect(SteelEffortWord(rpe: 1) == .veryEasy)
        #expect(SteelZones.heats(5) == [0.34, 0.52, 0.67, 0.80, 1])
        #expect(SteelZones.heats(7).count == 7 && SteelZones.heats(7).last == 1)
    }

    @Test("The route fits the plate at both sizes, a straight line and a stopped watch included")
    func theRouteFitsThePlate() {
        for (width, height) in [(4_000.0, 2_000.0), (200, 9_000), (9_000, 10), (0, 0)] {
            let framing = SteelEngraver.framing(width: width, height: height, for: .plate)
            #expect(framing.unitsPerPoint > 0 && framing.zoom >= 1)
            #expect(width / framing.unitsPerPoint <= SteelGround.pageSize.width && height / framing.unitsPerPoint <= SteelGround.pageSize.height)
            #expect(framing.canvas.width >= SteelGround.pageSize.width && framing.canvas.height >= SteelGround.pageSize.height)
            // Seen from the day, the picture is shrunk by the zoom and still covers the widest plate.
            for isPad in [false, true] {
                let cut = SteelEngraver.framing(width: width, height: height, for: .plate, isPad: isPad)
                #expect(cut.canvas.width / cut.zoom >= SteelGround.widest(isPad: isPad) && cut.unitsPerPoint == framing.unitsPerPoint)
            }
        }
    }

    @Test("The cadence is a measure of its own, in both feet whatever the recording counts")
    func theCadenceIsRead() throws {
        let run = try recording(metrics: #""distanceM":6000,"avgHr":150,"cadence":162"#, cadence: 81)
        #expect(run.measures.map(\.kind) == [.distance, .pace, .heart, .cadence])
        #expect(run.measures.last?.reading(at: 0.5) == "162")
        let ride = try recording("BIKE", metrics: #""distanceM":15000,"elevationM":120,"avgPower":124,"avgHr":120,"avgCadence":81"#, watts: true, cadence: 81)
        #expect(ride.measures.map(\.kind) == [.distance, .speed, .power, .climb, .cadence, .heart])
        #expect(ride.measures.first { $0.kind == .cadence }?.reading(at: 0.5) == "81")
    }

    @Test("A measure says its average and its best, a distance neither")
    func aMeasureIsSummedUp() throws {
        let run = try recording()
        #expect(run.measures.map(\.summary) == [nil, "5:00 en moyenne, 4:30 au plus vite", "150 en moyenne, 165 au plus haut"])
    }

    @Test("Each kilometre is timed, the fastest the longest")
    func theKilometresAreCut() throws {
        let rows = try recording().splits
        #expect(rows.map(\.name) == ["1", "2", "3", "4", "5", "6"])
        #expect(rows.first?.figure == "5:33")
        #expect(rows[2].figure == "4:30")
        #expect(rows[2].rise > rows[5].rise && rows[5].rise > rows[0].rise)
        #expect(try recording(hasStream: false).splits.isEmpty)
        #expect(try recording("SWIM").splits.isEmpty)
    }

    @Test("Every figure stands once on the page, over its name and beside its unit")
    func noFigureIsSaidTwice() throws {
        let run = try recording(metrics: #""distanceM":6000,"avgHr":150,"load":47,"rpe":6,"calories":410"#)
        let figures = SteelDoneFigure.all(of: run)
        #expect(Set(figures.map(\.name)).count == figures.count)
        #expect(figures.prefix(3).map(\.name) == ["Durée", "Distance", "Allure moyenne"])
        #expect(figures.prefix(3).map(\.value) == ["30:00", "6", "5:00"] && figures.prefix(3).map(\.unit) == [nil, "km", "/km"])
        #expect(figures.contains { $0.name == "Énergie" && $0.value == "410" && $0.unit == "kcal" })
        // The heart's own card says its mean and its highest.
        #expect(!figures.contains { $0.name == "Cœur moyen" || $0.name == "Cœur max" })
        // The load stands against a usual day when there is one.
        #expect(figures.last == SteelDoneFigure("Charge", "40"))
        #expect(SteelDoneFigure.all(of: run, usualDay: 20).last?.note == "2 × d’habitude")
    }

    @Test("A session is told by one figure, and the others keep their order")
    func oneFigureOpensTheSession() throws {
        func opening(_ names: [String], isRace: Bool = false) -> String? { SteelDoneFigure.opening(names.map { .init($0, "1") }, isRace: isRace)?.lead.name }
        #expect(opening(["Durée", "Distance", "Montée"]) == "Distance")
        #expect(opening(["Durée", "Exercices", "Volume soulevé"]) == "Volume soulevé")
        // Bands and body weight lift no kilogram; yoga goes nowhere.
        #expect(opening(["Durée", "Exercices"]) == "Durée")
        // A race is its time, however far it went.
        #expect(opening(["Durée", "Distance"], isRace: true) == "Durée")
        #expect(opening(["Énergie"]) == "Énergie" && opening([]) == nil)
        let all = SteelDoneFigure.all(of: try recording()), told = try #require(SteelDoneFigure.opening(all))
        #expect(told.others == all.filter { $0 != told.lead } && told.others.count == all.count - 1)
    }

    @Test("A figure leaves its unit, a number with a gap in it stays whole")
    func aFigureLeavesItsUnit() {
        #expect(SteelDoneFigure("Montée", "25 m") == SteelDoneFigure("Montée", "25", unit: "m"))
        #expect(SteelDoneFigure("Pas", "12 400").value == "12 400")
        #expect(SteelDoneFigure("Face à l’objectif", "20 min d’avance", unit: "").unit == nil)
    }

    @Test("A line is read by round values that stand where they are drawn")
    func aLineHasItsMarks() throws {
        let run = try recording()
        for line in run.lines {
            #expect(!line.marks.isEmpty && Set(line.marks.map(\.label)).count == line.marks.count)
            #expect(line.marks.allSatisfy { (0...1).contains($0.rise) })
        }
        // A faster pace stands higher, and is said to five seconds.
        let pace = try #require(run.measure(.pace)?.marks)
        #expect(pace.map(\.rise) == pace.map(\.rise).sorted())
        #expect(pace.allSatisfy { $0.label.hasSuffix("0") || $0.label.hasSuffix("5") })
        #expect(!run.lines.contains { $0.kind == .distance })
    }

    @Test("A moment says its value, its minute and its kilometre")
    func aMomentIsSaid() throws {
        let run = try recording(), heart = try #require(run.measure(.heart))
        let said = run.moment(of: heart, at: 0.5)
        #expect(said.hasPrefix(heart.reading(at: 0.5)) && said.contains("15 min") && said.contains("km"))
    }

    @Test("A match's speed is drawn as it was, never as a pace by the kilometre")
    func aMatchKeepsItsSpeed() throws {
        let run = try recording()
        let detail = try JSONDecoder().decode(V1ActivityDetail.self, from: Data(#"{"id":"m","type":"OTHER","sport":"soccer","date":"2026-12-09T18:31:00Z","duration":1800,"measures":{"distanceM":6000,"avgHr":150}}"#.utf8))
        let line = try #require(SteelRecording(detail: detail, stream: run.stream).measure(.distance))
        #expect(line.splits.isEmpty && line.isDrawn && Set(line.rise).count > 2)
        #expect(line.marks.allSatisfy { !$0.label.contains(":") })
    }

    @Test("Longer stretches are offered once the session holds one, and cut from the same recording")
    func theStretchesAreChosen() throws {
        let run = try recording()
        #expect(SteelSplits.steps(of: run) == [1_000, 5_000])
        let long = SteelSplits.rows(of: run.detail, samples: run.stream?.samples ?? [], step: 5_000)
        #expect(long.count == 2 && long[0].name == "5")
    }

    @Test("At the head of the page the route keeps clear of the bar and of the name")
    func theRouteFitsTheHead() {
        for (width, height) in [(4_000.0, 2_000.0), (200, 9_000), (0, 0)] {
            let framing = SteelEngraver.framing(width: width, height: height, for: .head)
            #expect(framing.canvas == SteelGround.headSize)
            #expect(width / framing.unitsPerPoint <= 291 && height / framing.unitsPerPoint <= 186)
        }
    }

    @Test("Every sport is read in the same groups, each card once, and only the session's own changes")
    func theCardsHaveAnOrder() {
        func parts(_ type: V1ActivityType, isLift: Bool = false) -> [SteelDonePart] { SteelDoneGroup.order(isLift: isLift).flatMap { $0.parts(of: type, isLift: isLift) } }
        for type in [V1ActivityType.run, .bike, .swim, .hike, .triathlon, .strength, .other] {
            let all = parts(type)
            #expect(Set(all).count == all.count && all.first == .felt)
            #expect(Set(all).isSuperset(of: [.plan, .effort, .figures, .coach, .heart, .zones, .recovery, .muscles, .routines, .notes, .goal]))
        }
        #expect(parts(.swim).contains(.lanes) && parts(.bike).contains(.powerZones) && parts(.run).contains(.kilometres) && parts(.hike).contains(.descent))
        // Weights: their exercises, then the muscles before the heart, and no effort read on its zones.
        let lift = parts(.strength, isLift: true)
        #expect(lift.contains(.exercises) && !lift.contains(.effort) && !lift.contains(.lines))
        #expect(lift.firstIndex(of: .muscles)! < lift.firstIndex(of: .heart)!)
        #expect(parts(.run).firstIndex(of: .heart)! < parts(.run).firstIndex(of: .muscles)!)
        // One sport of a race: what was measured, and nothing said of the whole.
        #expect(parts(.bike).filter { !$0.isOfTheWhole } == [.figures, .lines, .powerEffort, .powerZones, .kilometres, .heart, .effort, .zones, .recovery])
        // The section opens on its own figures, before what they are compared with.
        #expect(SteelDoneGroup.session.parts(of: .run, isLift: false).prefix(3) == [.figures, .plan, .coach])
        // Two rings never follow one another: the effort waits for the zones it is read from.
        #expect(parts(.run).firstIndex(of: .effort)! == parts(.run).firstIndex(of: .zones)! - 1)
        #expect(parts(.run).last == .goal && SteelDoneGroup.goal.title(of: .run) != SteelDoneGroup.goal.title(of: .run, isRaced: true))
    }

    @Test("Each face is the one under the finger, and a finger gone away answers nothing")
    func theArcIsReadByTheFinger() {
        for hangs in [false, true] {
            let arc = SteelFeltArc(width: 354, hangs: hangs)
            for face in 0..<SteelFeltArc.count {
                let place = arc.place(face)
                #expect(arc.face(at: place) == face && place.x > 27 && place.x < 327 && arc.reach.contains(place))
            }
            #expect(arc.face(at: CGPoint(x: 177, y: 700)) == nil)
            #expect(arc.ask(at: arc.seat(of: .effort).x) == .effort && arc.ask(at: arc.seat(of: .feeling).x) == .feeling)
            // A chain asks a third thing: each seat still answers for its own part of the line.
            let three = SteelFeltArc(width: 354, hangs: hangs, asks: [.effort, .feeling, .transitions], isStacked: true, foot: 96)
            for ask in three.asks { #expect(three.ask(at: three.seat(of: ask).x) == ask) }
            #expect(three.reach.contains(three.place(4)) && (!hangs || three.place(0).y > 96))
        }
        #expect([SteelFace].transitions.count == SteelFeltArc.count)
    }

    @Test("Sessions prepared are read once, the first ones first, and a long scroll keeps only the last ones")
    func sessionsAreReadAhead() async throws {
        let server = CountingActivities()
        let recordings = SteelRecordings(activities: server, tokenProvider: { "t" })
        recordings.prepare(["ran", "rode"])
        for _ in 0..<200 where recordings["rode"] == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(recordings["ran"] != nil && recordings["rode"] != nil)
        recordings.prepare(["ran", "rode"])
        await recordings.read("ran")
        #expect(server.asked == ["ran", "rode"])
        recordings.prepare((0..<60).map { "s\($0)" })
        for _ in 0..<200 where recordings["s\(SteelRecordings.reach - 1)"] == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(server.asked.count == 2 + SteelRecordings.reach)
        #expect(server.asked[2] == "s0")
    }

    @Test("The poster without a ground has nothing behind it, and is sent so")
    func theBarePosterIsClear() throws {
        let renderer = ImageRenderer(content: SteelDonePoster(recording: try recording(), ground: nil, look: .bare))
        let drawn = try #require(renderer.uiImage)
        let sent = try #require(UIImage(data: SteelPicture(image: drawn).png())?.cgImage)
        #expect(![.none, .noneSkipFirst, .noneSkipLast].contains(sent.alphaInfo))
        #expect(SteelDonePoster.looks(of: try recording(), ground: nil) == [.ink, .bare])
    }

    @Test("The route is cut where its shade changes, and joins up again")
    func theRouteIsCutByShade() {
        let route = (0...4).map { V1ActivityCoordinate(latitude: 48 + Double($0) / 100, longitude: 2) }
        let cut = SteelMapRoute.stretches(route, heat: [0.4, 0.4, 0.4, 0.9, 0.9])
        #expect(cut.map(\.level) == [8, 18])
        #expect(cut.map(\.coordinates) == [Array(route[0...2]), Array(route[2...4])])
        #expect(SteelMapRoute.stretches(route, heat: []).map(\.coordinates) == [route])
        #expect(SteelMapRoute.stretches([], heat: [0.4]).isEmpty)
    }

    @Test("Everything the coach found is kept, and what it did not say has no title")
    func theFindingsAreWhole() throws {
        let analysis = try JSONDecoder().decode(V1PlannedSessionAnalysis.self, from: Data(#"""
        {"strengths":["a","b","c","d"],"improvements":[],"remarks":["e"],"recommendation":"f"}
        """#.utf8))
        #expect(SteelFindingsPage.parts(of: analysis).map(\.lines) == [["a", "b", "c", "d"], ["e"], ["f"]])
    }

    @Test("A set says its stroke and its rest, when the watch knew them")
    func aSetSaysItsRest() {
        func note(_ stroke: String?, rest: Double) -> String? {
            SteelSwimReading.note(on: SwimInterval(id: 0, distanceM: 100, durationSec: 110, restSec: rest, swolfSeconds: 0, swolfStrokes: 0, swolfLengths: 0, stroke: stroke))
        }
        #expect(note("freestyle", rest: 30) == "Crawl, 30 s de repos")
        #expect(note("breaststroke", rest: 0) == "Brasse")
        #expect(note(nil, rest: 0) == nil)
    }
}

/// Answers any session, and remembers which were asked for.
private final class CountingActivities: ActivityServing {
    private(set) var asked: [String] = []

    func activities(token _: String) async throws -> [V1ActivityListItem] { [] }
    func activity(id: String, token _: String) async throws -> V1ActivityDetail {
        asked.append(id)
        return try JSONDecoder().decode(V1ActivityDetail.self, from: Data(#"{"id":"\#(id)","type":"RUN","date":"2026-12-20T08:00:00.000Z","title":"Course","duration":1800}"#.utf8))
    }
    func activityStream(id _: String, token _: String) async throws -> V1ActivityStreamPayload { throw SharpitAPIError.server }
    func generateNarrative(id: String, token: String) async throws -> V1ActivityDetail { try await activity(id: id, token: token) }
    func updateSubjective(id _: String, rpe _: Double?, feeling _: String?, token _: String) async throws {}
}
