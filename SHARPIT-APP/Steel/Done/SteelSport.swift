import SwiftUI

/// A sport as the watch named it: its name, its sign, and the family that says which figures matter.
/// For display only: `V1ActivityType` stays what the plan, the load and the filters read (SHARPIT ADR-224).
nonisolated struct SteelSport: Equatable, Sendable {
    enum Family: Sendable { case endurance, lifting, gym, mind, team, racket, combat, climbing, snow, water, outdoor }

    let label: String
    let symbol: String
    let family: Family
    let ink: SteelInk

    /// The type's own face, unless the watch said more. A key of another type than the session's is left
    /// aside: the athlete has corrected the sport since.
    static func of(_ type: V1ActivityType, key: String?) -> SteelSport {
        if let key, let found = named(key), found.type == type { return found.sport }
        return SteelSport(label: type.label, symbol: type.steelSymbol, family: type == .strength ? .lifting : type == .other ? .outdoor : .endurance, ink: type.steelInk)
    }

    /// « Villevêque Football », as Garmin names a session by itself: the sport is its name, the town its detail.
    func titled(_ raw: String?) -> (name: String, detail: String?)? {
        guard let title = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return (label, nil) }
        guard title.count > label.count, title.lowercased().hasSuffix(" " + label.lowercased()) else { return nil }
        return (label, String(title.dropLast(label.count)).trimmingCharacters(in: .whitespaces))
    }

    private static func named(_ key: String) -> (type: V1ActivityType, sport: SteelSport)? {
        func core(_ type: V1ActivityType, _ label: String, _ symbol: String? = nil, _ family: Family = .endurance) -> (V1ActivityType, SteelSport) {
            (type, SteelSport(label: label, symbol: symbol ?? type.steelSymbol, family: family, ink: type.steelInk))
        }
        func other(_ family: Family, _ label: String, _ symbol: String) -> (V1ActivityType, SteelSport) {
            let ink: SteelInk = switch family {
            case .team, .racket: .moss
            case .water: .azure
            case .snow: .sky
            case .mind: .indigo
            case .climbing, .outdoor: .hike
            default: .plum
            }
            return (.other, SteelSport(label: label, symbol: symbol, family: family, ink: ink))
        }
        return switch key {
        // Running
        case "indoor_running", "treadmill_running": core(.run, String(localized: "Tapis de course"), "figure.run.treadmill")
        case "obstacle_run": core(.run, String(localized: "Course à obstacles"))
        case "street_running": core(.run, String(localized: "Course sur route"))
        case "track_running": core(.run, String(localized: "Course sur piste"), "figure.track.and.field")
        case "trail_running": core(.run, String(localized: "Trail"))
        case "ultra_run": core(.run, String(localized: "Ultra"))
        case "virtual_run": core(.run, String(localized: "Course virtuelle"), "figure.run.treadmill")
        // Cycling
        case "bmx": core(.bike, String(localized: "BMX"))
        case "cyclocross": core(.bike, String(localized: "Cyclo-cross"))
        case "downhill_biking": core(.bike, String(localized: "VTT de descente"))
        case "e_bike_fitness": core(.bike, String(localized: "Vélo électrique"))
        case "e_bike_mountain": core(.bike, String(localized: "VTT électrique"))
        case "enduro_mtb", "e_enduro_mtb": core(.bike, String(localized: "Enduro VTT"))
        case "gravel_cycling": core(.bike, String(localized: "Gravel"))
        case "mountain_biking": core(.bike, String(localized: "VTT"))
        case "indoor_cycling": core(.bike, String(localized: "Vélo d’intérieur"), "figure.indoor.cycle")
        case "virtual_ride": core(.bike, String(localized: "Home-trainer"), "figure.indoor.cycle")
        case "recumbent_cycling": core(.bike, String(localized: "Vélo couché"))
        case "road_biking": core(.bike, String(localized: "Vélo de route"))
        case "track_cycling": core(.bike, String(localized: "Vélo sur piste"))
        case "handcycling", "indoor_handcycling": core(.bike, String(localized: "Handbike"), "figure.hand.cycling")
        // Swimming, walking
        case "open_water_swimming": core(.swim, String(localized: "Eau libre"), "figure.open.water.swim")
        case "walking": core(.hike, String(localized: "Marche"), "figure.walk")
        case "casual_walking": core(.hike, String(localized: "Promenade"), "figure.walk")
        case "speed_walking": core(.hike, String(localized: "Marche rapide"), "figure.walk")
        case "rucking": core(.hike, String(localized: "Marche lestée"))
        case "mountaineering": core(.hike, String(localized: "Alpinisme"), "mountain.2.fill")
        // The gym
        case "strength_training": core(.strength, V1ActivityType.strength.label, nil, .lifting)
        case "fitness_equipment": core(.strength, String(localized: "Salle de sport"), nil, .lifting)
        case "indoor_cardio": core(.strength, String(localized: "Cardio"), "figure.mixed.cardio", .gym)
        case "hiit": core(.strength, String(localized: "HIIT"), "figure.highintensity.intervaltraining", .gym)
        case "yoga": core(.strength, String(localized: "Yoga"), "figure.yoga", .mind)
        case "pilates": core(.strength, String(localized: "Pilates"), "figure.pilates", .mind)
        case "elliptical": other(.gym, String(localized: "Elliptique"), "figure.elliptical")
        case "stair_climbing": other(.gym, String(localized: "Escaliers"), "figure.stair.stepper")
        case "floor_climbing": other(.gym, String(localized: "Montée d’étages"), "figure.stairs")
        case "indoor_rowing": other(.gym, String(localized: "Rameur"), "figure.indoor.rowing")
        case "cross_country_indoor_skiing": other(.gym, String(localized: "Ski-ergomètre"), "figure.skiing.crosscountry")
        case "jump_rope": other(.gym, String(localized: "Corde à sauter"), "figure.jumprope")
        case "dance": other(.gym, String(localized: "Danse"), "figure.dance")
        case "mobility": other(.mind, String(localized: "Mobilité"), "figure.flexibility")
        case "meditation": other(.mind, String(localized: "Méditation"), "figure.mind.and.body")
        case "breathwork": other(.mind, String(localized: "Respiration"), "lungs.fill")
        case "boxing": other(.combat, String(localized: "Boxe"), "figure.boxing")
        case "mixed_martial_arts": other(.combat, String(localized: "Arts martiaux"), "figure.martial.arts")
        // With a ball, or nearly
        case "team_sports": other(.team, String(localized: "Sport collectif"), "figure.play")
        case "soccer": other(.team, String(localized: "Football"), "figure.outdoor.soccer")
        case "american_football": other(.team, String(localized: "Football américain"), "figure.american.football")
        case "baseball": other(.team, String(localized: "Baseball"), "figure.baseball")
        case "basketball": other(.team, String(localized: "Basket"), "figure.basketball")
        case "cricket": other(.team, String(localized: "Cricket"), "figure.cricket")
        case "field_hockey": other(.team, String(localized: "Hockey sur gazon"), "figure.field.hockey")
        case "ice_hockey": other(.team, String(localized: "Hockey sur glace"), "figure.ice.hockey")
        case "lacrosse": other(.team, String(localized: "Crosse"), "figure.lacrosse")
        case "rugby": other(.team, String(localized: "Rugby"), "figure.rugby")
        case "softball": other(.team, String(localized: "Softball"), "figure.softball")
        case "ultimate_disc": other(.team, String(localized: "Ultimate"), "figure.disc.sports")
        case "volleyball": other(.team, String(localized: "Volley"), "figure.volleyball")
        case "racket_sports": other(.racket, String(localized: "Sport de raquette"), "figure.racquetball")
        case "badminton": other(.racket, String(localized: "Badminton"), "figure.badminton")
        case "padel": other(.racket, String(localized: "Padel"), "figure.racquetball")
        case "pickleball": other(.racket, String(localized: "Pickleball"), "figure.pickleball")
        case "platform_tennis": other(.racket, String(localized: "Platform tennis"), "figure.tennis")
        case "racquetball": other(.racket, String(localized: "Racquetball"), "figure.racquetball")
        case "squash": other(.racket, String(localized: "Squash"), "figure.squash")
        case "table_tennis": other(.racket, String(localized: "Tennis de table"), "figure.table.tennis")
        case "tennis": other(.racket, String(localized: "Tennis"), "figure.tennis")
        // On rock, snow and ice
        case "bouldering": other(.climbing, String(localized: "Bloc d’escalade"), "figure.climbing")
        case "indoor_climbing": other(.climbing, String(localized: "Escalade en salle"), "figure.climbing")
        case "rock_climbing": other(.climbing, String(localized: "Escalade"), "figure.climbing")
        case "winter_sports": other(.snow, String(localized: "Sport d’hiver"), "snowflake")
        case "backcountry_snowboarding": other(.snow, String(localized: "Splitboard"), "figure.snowboarding")
        case "backcountry_skiing": other(.snow, String(localized: "Ski de randonnée"), "figure.skiing.crosscountry")
        case "cross_country_skiing": other(.snow, String(localized: "Ski de fond"), "figure.skiing.crosscountry")
        case "skate_skiing": other(.snow, String(localized: "Ski de fond skating"), "figure.skiing.crosscountry")
        case "resort_skiing": other(.snow, String(localized: "Ski alpin"), "figure.skiing.downhill")
        case "resort_skiing_snowboarding": other(.snow, String(localized: "Ski et snowboard"), "figure.skiing.downhill")
        case "snowboarding": other(.snow, String(localized: "Snowboard"), "figure.snowboarding")
        case "skating": other(.snow, String(localized: "Patinage"), "figure.ice.skating")
        case "snow_shoe": other(.snow, String(localized: "Raquettes à neige"), "figure.hiking")
        case "snowmobiling": other(.snow, String(localized: "Motoneige"), "snowflake")
        // On the water
        case "water_sports": other(.water, String(localized: "Sport nautique"), "water.waves")
        case "boating": other(.water, String(localized: "Bateau"), "ferry.fill")
        case "fishing": other(.water, String(localized: "Pêche"), "figure.fishing")
        case "kayaking": other(.water, String(localized: "Kayak"), "oar.2.crossed")
        case "paddling": other(.water, String(localized: "Pagaie"), "oar.2.crossed")
        case "whitewater_rafting": other(.water, String(localized: "Rafting"), "oar.2.crossed")
        case "stand_up_paddleboarding": other(.water, String(localized: "Paddle"), "figure.surfing")
        case "rowing": other(.water, String(localized: "Aviron"), "figure.outdoor.rowing")
        case "sailing": other(.water, String(localized: "Voile"), "figure.sailing")
        case "offshore_grinding", "onshore_grinding": other(.water, String(localized: "Manœuvre de voile"), "figure.sailing")
        case "snorkeling": other(.water, String(localized: "Snorkeling"), "figure.open.water.swim")
        case "surfing": other(.water, String(localized: "Surf"), "figure.surfing")
        case "wakeboarding": other(.water, String(localized: "Wakeboard"), "figure.surfing")
        case "waterskiing": other(.water, String(localized: "Ski nautique"), "figure.surfing")
        case "kiteboarding": other(.water, String(localized: "Kitesurf"), "wind")
        case "windsurfing": other(.water, String(localized: "Planche à voile"), "sailboat.fill")
        // The rest
        case "golf": other(.outdoor, String(localized: "Golf"), "figure.golf")
        case "disc_golf": other(.outdoor, String(localized: "Disc golf"), "figure.disc.sports")
        case "inline_skating": other(.outdoor, String(localized: "Roller"), "figure.skating")
        case "para_sports": other(.outdoor, String(localized: "Handisport"), "figure.roll")
        case "wheelchair_push_run": other(.outdoor, String(localized: "Fauteuil, course"), "figure.roll.runningpace")
        case "wheelchair_push_walk": other(.outdoor, String(localized: "Fauteuil, marche"), "figure.roll")
        case "stop_watch": other(.outdoor, String(localized: "Chronomètre"), "stopwatch")
        default: nil
        }
    }
}

nonisolated extension V1ActivityListItem {
    var face: SteelSport { .of(type, key: sport) }
    var said: (name: String, detail: String?) { SteelSessionReading.titled(plannedSession?.title, or: title, face: face, type: type) }
}

nonisolated extension V1ActivityDetail {
    var face: SteelSport { .of(type, key: sport) }
    var said: (name: String, detail: String?) { SteelSessionReading.titled(plannedSession?.title, or: title, face: face, type: type) }
    /// Yoga and HIIT are filed with the weights, and lift none.
    var isLift: Bool { type == .strength && (!strengthSets.isEmpty || face.family == .lifting) }
}

/// The sign of a session done, at the head of its page or of its row.
struct SteelSportTile: View {
    let sport: SteelSport
    let type: V1ActivityType
    var isDimmed = false
    var size = SharpitTokens.tileSize
    /// For the one tile that heads a page.
    var isGlass = false
    private var glyphShare: Double { isGlass ? 0.52 : 0.42 }

    var body: some View {
        if type == .other {
            Image(systemName: sport.symbol).font(.system(size: size * glyphShare, weight: .medium))
                .foregroundStyle(isDimmed ? SharpitColor.slate : sport.ink.color)
                .frame(width: size, height: size)
                .modifier(SteelTileGround(ink: isDimmed ? nil : sport.ink.color, isGlass: isGlass))
                .accessibilityHidden(true)
        } else {
            CliniqueSportTile(symbol: sport.symbol == type.steelSymbol ? type.symbolName : sport.symbol, size: size, glyphShare: glyphShare, isDimmed: isDimmed, sport: type, isGlass: isGlass)
        }
    }
}

/// A session's sign in a list: the same one planned or done, a check beside it once done.
struct SteelSessionTile: View {
    let session: SteelSession

    var body: some View {
        SteelSportTile(sport: session.face, type: session.sport, isDimmed: session.state == .missed)
            .overlay(alignment: .bottomTrailing) {
                if session.state == .done {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 17, weight: .semibold))
                        .symbolRenderingMode(.palette).foregroundStyle(SharpitColor.card, session.score == nil ? SharpitColor.foreground : (session.isAsPlanned ? SteelInk.moss : .gold).color)
                        .background(SharpitColor.card, in: .circle.inset(by: -2))
                        .offset(x: 3, y: 3)
                        .accessibilityLabel("faite")
                }
            }
    }
}

private struct SteelTileGround: ViewModifier {
    let ink: Color?
    let isGlass: Bool

    func body(content: Content) -> some View {
        let fill = ink?.opacity(0.14) ?? SharpitColor.tile
        if isGlass { content.sharpitGlassControl(in: Circle(), tint: ink?.opacity(0.22), fallback: fill) } else { content.background(fill, in: .circle) }
    }
}

/// What a sport is really looked at for, beside its distance and its heart.
nonisolated enum SteelSportFigures {
    /// Above this, a player no longer jogs: 14.4 km/h, the threshold match analysis counts running from.
    static let run = 4.0

    static func figures(of detail: V1ActivityDetail, samples: [V1ActivityStreamSample]) -> [(value: String, name: String)] {
        let family = detail.face.family
        guard detail.type == .other || family == .gym || family == .mind else { return [] }
        var figures: [(value: String, name: String)] = []
        func add(_ value: Double?, _ name: String, _ words: (Double) -> String) {
            if let value, value.isFinite, value > 0 { figures.append((words(value), name)) }
        }
        let whole = { (value: Double) in "\(Int(value.rounded()))" }
        let beats = samples.compactMap(\.hr).filter { $0 > 0 }
        if family == .mind {
            add(beats.min(), String(localized: "battements au plus bas"), whole)
        } else {
            add(detail.measures?.maxHr ?? beats.max(), String(localized: "battements max"), whole)
        }
        if [.team, .snow, .water, .outdoor].contains(family) {
            add(detail.measures?.maxSpeedMps.map { $0 * 3.6 }, String(localized: "km/h en pointe"), SteelMeasureWords.decimal)
        }
        if family == .team { add(running(samples), String(localized: "en course rapide")) { SteelMeasureWords.clock($0) } }
        if family == .snow { add(detail.measures?.elevationLossM, String(localized: "de descente")) { "\(Int($0.rounded())) m" } }
        if detail.sport == "golf" || detail.sport == "disc_golf" { add(detail.measures?.steps, String(localized: "pas")) { Int($0.rounded()).formatted(.number.locale(AppLanguage.locale)) } }
        add(detail.calories, "kcal", whole)
        return figures
    }

    /// Seconds spent running for good; nil without a speed, or when there was none. A sample speaks for the
    /// time to the next one, a pause left out.
    static func running(_ samples: [V1ActivityStreamSample]) -> Double? {
        let seconds = zip(samples, samples.dropFirst()).reduce(0.0) { total, pair in
            guard let speed = pair.0.speed, speed >= run else { return total }
            return total + min(30, max(0, pair.1.t - pair.0.t))
        }
        return seconds > 0 ? seconds : nil
    }
}
