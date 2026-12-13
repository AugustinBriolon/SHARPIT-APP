import Foundation

/// The first-login wizard's steps, in the order the athlete meets them.
///
/// The coach is built up: who they are (name, body, sports, kit, week, goal, injuries), then the
/// consents the data needs — just before the sources that bring the data in — then the first week
/// it plans. The privacy step is in the path only when the consents are owed
/// (`OnboardingStore.path`).
nonisolated enum OnboardingStep: Int, CaseIterable, Identifiable, Codable, Sendable {
    case identity
    case motivation
    case sports
    case equipment
    case week
    case goal
    case injuries
    case privacy
    case sources
    case firstWeek
    /// What the chosen goal needs: the race's sport, distance and date, or the figure.
    case goalDetail
    case measures
    /// Before sign-up only: why the account is asked for now.
    case account

    var id: Int { rawValue }

    /// The order the athlete meets them, one question a screen (`docs/adr/0058`): the race first —
    /// what brought them from the landing — then who they are, the week, and what stays optional.
    /// The account is the last thing asked (`docs/adr/0059`): the consents come before it, kept on
    /// the iPhone, and only what needs the server follows — the sources and the first week.
    /// Raw values keep the declaration order, since step memories and drafts on the iPhone store them.
    static let order: [OnboardingStep] = [
        .sports, .goal, .goalDetail, .identity, .measures, .week, .motivation, .equipment, .injuries,
        .privacy, .account, .sources, .firstWeek,
    ]

    /// A page whose answer is one tap: it has no button, the tap moves on.
    var advancesOnChoice: Bool { self == .goal }

    /// Bare names — the header owns the counting.
    var label: String {
        switch self {
        case .identity: String(localized: "Toi")
        case .motivation: String(localized: "Tes envies")
        case .sports: String(localized: "Sports")
        case .equipment: String(localized: "Matériel")
        case .week: String(localized: "Ta semaine")
        case .goal: String(localized: "Objectif")
        case .injuries: String(localized: "Corps")
        case .privacy: String(localized: "Confidentialité")
        case .sources: String(localized: "Sources")
        case .firstWeek: String(localized: "Première semaine")
        case .goalDetail: String(localized: "Ton objectif en détail")
        case .measures: String(localized: "Ta taille")
        case .account: String(localized: "Compte")
        }
    }

    var title: String {
        switch self {
        case .identity: String(localized: "Parle-nous de toi")
        case .motivation: String(localized: "Ce que tu suis aussi")
        case .sports: String(localized: "Tes sports")
        case .equipment: String(localized: "En plus, si tu as")
        case .week: String(localized: "Ta semaine type")
        case .goal: String(localized: "Ce que tu vises")
        case .injuries: String(localized: "Ton corps")
        case .privacy: String(localized: "Tes données, tes règles")
        case .sources: String(localized: "Tes sources")
        case .firstWeek: String(localized: "Ta première semaine")
        case .goalDetail: String(localized: "Ta course")
        case .measures: String(localized: "Ta taille")
        case .account: String(localized: "Garde tes réponses")
        }
    }

    var intro: String {
        switch self {
        case .identity:
            String(localized: "Le coach règle allures et récupération sur ton âge et ton sexe.")
        case .motivation:
            String(localized: "Le coaching est toujours là. Ajoute ce qui t'intéresse autour : le reste revient quand tu veux dans Paramètres.")
        case .sports:
            String(localized: "Touche tes disciplines. Un sport d'endurance, ou la musculation seule.")
        case .equipment:
            String(localized: "Optionnel : ce qui ouvre d'autres séances. Sans rien coché, le coach prévoit des séances dehors, sans matériel.")
        case .week:
            String(localized: "Combien de séances, et quels jours tu préfères.")
        case .goal:
            String(localized: "Un seul choix. Tu pourras ajouter d'autres objectifs ensuite.")
        case .injuries:
            String(localized: "Touche une zone à ménager, ou signale un terrain particulier. Sinon, continue.")
        case .privacy:
            String(localized: "Deux accords, pas un de plus. Tu les changes quand tu veux.")
        case .sources:
            String(localized: "Branche ta montre maintenant : le coach lit ta première nuit dès demain matin. Sans montre, Apple Santé compte déjà tes pas.")
        case .firstWeek:
            String(localized: "Le coach place tes premières séances, à partir de tes réponses.")
        case .goalDetail:
            String(localized: "L'essentiel suffit : le reste se précise plus tard, dans Plan.")
        case .measures:
            String(localized: "Elle sert à lire tes charges et ta foulée.")
        case .account:
            String(localized: "Un compte les enregistre, branche ta montre et laisse le coach écrire ta première semaine.")
        }
    }

    /// The optional steps: an athlete may not know their kit, their week or their goal yet, and
    /// may have nothing to declare.
    var allowsSkip: Bool {
        switch self {
        case .equipment, .week, .goal, .goalDetail, .injuries: true
        case .identity, .measures, .motivation, .sports, .account, .privacy, .sources, .firstWeek: false
        }
    }
}

/// One answer, as the account step reads it back.
nonisolated struct OnboardingRecapLine: Identifiable, Equatable, Sendable {
    let symbol: String
    let text: String
    var id: String { symbol }
}

/// Who the athlete is, for the identity step: the first name goes to their Clerk account, the
/// rest to the profile.
nonisolated struct OnboardingIdentityDraft: Equatable, Codable, Sendable {
    var firstName = ""
    var sex: AthleteSex?
    var heightCm: Int?
    var birthDate: Date?

    var trimmedFirstName: String { firstName.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// First name, sex, height and birth date are all required — the coach sets loads and
    /// paces from them; `missing` says which one holds the button.
    var isValid: Bool {
        missing.isEmpty
    }

    /// The fields still empty, in the pages' order, as the hint names them.
    var missing: [String] { missingWho + missingMeasures }

    /// What « Toi » still waits for.
    var missingWho: [String] {
        var fields: [String] = []
        if trimmedFirstName.isEmpty { fields.append(String(localized: "ton prénom")) }
        if sex == nil { fields.append(String(localized: "ton sexe")) }
        if birthDate == nil { fields.append(String(localized: "ta date de naissance")) }
        return fields
    }

    /// What « Ta taille » still waits for.
    var missingMeasures: [String] {
        heightCm == nil ? [String(localized: "ta taille")] : []
    }

    /// The profile fields this step holds — only those answered, so nothing saved is cleared.
    /// The first name is Clerk's.
    var profilePatch: AthleteProfilePatch {
        var patch = AthleteProfilePatch()
        if let sex { patch.setSex(sex) }
        if let heightCm { patch.set(.heightCm, int: heightCm) }
        if let birthDate { patch.set(.birthDate, string: ProfileFieldFormat.isoDay(birthDate)) }
        return patch
    }
}

/// A zone the athlete declares on the body step — a pain, an injury in progress, an old one
/// still fragile — placed on the silhouette. The questions follow how a zone is managed: what it
/// is, since when, how much it hurts (0 to 10, the pain-monitoring scale: up to 5 the plan can keep
/// loading, above it lightens) and what the athlete can still do (`functionalImpact`, SHARPIT
/// ADR-068). Nothing is chosen for the athlete. Kept on the phone until the health consent is
/// given, then written as a physical note.
nonisolated struct OnboardingInjuryDraft: Identifiable, Equatable, Codable, Sendable {
    enum Kind: String, CaseIterable, Identifiable, Codable, Sendable {
        case pain = "PAIN"
        case injury = "INJURY"
        /// Healed, but the coach should still go easy on it (SHARPIT `MONITORING`).
        case fragile = "FRAGILE"

        var id: String { rawValue }

        var label: String {
            switch self {
            case .pain: String(localized: "Douleur")
            case .injury: String(localized: "Blessure en cours")
            case .fragile: String(localized: "Ancienne blessure, encore fragile")
            }
        }

        var detail: String {
            switch self {
            case .pain: String(localized: "Ça fait mal, sans blessure identifiée.")
            case .injury: String(localized: "Diagnostiquée ou évidente : entorse, déchirure, tendinite…")
            case .fragile: String(localized: "Guérie, mais elle revient si tu forces.")
            }
        }

        var symbolName: String {
            switch self {
            case .pain: "bolt"
            case .injury: "bandage"
            case .fragile: "shield.lefthalf.filled"
            }
        }

        /// The note's first word.
        var titleWord: String {
            switch self {
            case .pain: String(localized: "Douleur")
            case .injury: String(localized: "Blessure")
            case .fragile: String(localized: "Fragilité")
            }
        }

        /// The web's `PhysicalCategory`.
        var category: String {
            switch self {
            case .pain: "PAIN"
            case .injury, .fragile: "INJURY"
            }
        }
    }

    enum Side: String, CaseIterable, Identifiable, Codable, Sendable {
        case left = "LEFT"
        case right = "RIGHT"
        case both = "BILATERAL"

        var id: String { rawValue }
        var label: String {
            switch self {
            case .left: String(localized: "Gauche")
            case .right: String(localized: "Droite")
            case .both: String(localized: "Les deux")
            }
        }
    }

    /// Since when it hurts: acute, settling, or persistent — where load management starts from.
    enum Onset: String, CaseIterable, Identifiable, Codable, Sendable {
        case recent
        case weeks
        case persistent

        var id: String { rawValue }
        var label: String {
            switch self {
            case .recent: String(localized: "Moins de 2 semaines")
            case .weeks: String(localized: "2 semaines à 3 mois")
            case .persistent: String(localized: "Plus de 3 mois")
            }
        }

        /// The note's start, as far back as the answer reaches.
        func startDate(from now: Date, calendar: Calendar = .current) -> Date {
            let days = switch self {
            case .recent: 7
            case .weeks: 42
            case .persistent: 120
            }
            return calendar.date(byAdding: .day, value: -days, to: now) ?? now
        }
    }

    /// The web's `COMMON_BODY_PARTS` the silhouette draws — never the onboarding's old « Cuisse ».
    static let bodyParts: [String] = SensitiveZoneBody.mappedParts.filter { $0 != "Cuisse" }.sorted()

    /// The pain-monitoring threshold: above it the plan lightens instead of loading.
    static let painThreshold = 5

    var id: String { bodyPart }
    let bodyPart: String
    var kind: Kind?
    var side: Side?
    var onset: Onset?
    /// 0…10.
    var pain: Int?
    /// `NONE` … `STOPPED` (`SensitiveZoneOptions.impacts`).
    var impact: String?

    init(bodyPart: String, side: Side? = nil) {
        self.bodyPart = bodyPart
        self.side = side
    }

    var asksForSide: Bool { SensitiveZoneBody.isPaired(bodyPart) }

    /// A fragile zone does not hurt now: no onset, pain or impact to ask.
    var asksForState: Bool { kind == .pain || kind == .injury }

    var isComplete: Bool {
        guard kind != nil, !asksForSide || side != nil else { return false }
        return !asksForState || (onset != nil && pain != nil && impact != nil)
    }

    /// Stopped, or hurting beyond 7: say to see a professional.
    var warrantsCare: Bool { impact == "STOPPED" || (pain ?? 0) > 7 }

    /// « Douleur genou droit », « Fragilité cheville gauche ».
    var title: String {
        var words = [(kind ?? .pain).titleWord, bodyPart.lowercased()]
        switch side {
        case .left: words.append("gauche")
        case .right: words.append("droit")
        case .both: words.append(String(localized: "des deux côtés"))
        case nil: break
        }
        return words.joined(separator: " ")
    }

    func note(now: Date = Date()) -> CreatePhysicalNoteInput {
        let kind = kind ?? .pain
        return CreatePhysicalNoteInput(
            category: kind.category,
            title: title,
            bodyPart: bodyPart,
            side: side?.rawValue ?? "NA",
            severity: asksForState ? (pain ?? 5) : 2,
            affectsTraining: true,
            functionalImpact: asksForState ? impact : "NONE",
            // Nothing hurts now: the coach watches it rather than treating it.
            status: asksForState ? nil : "MONITORING",
            startDate: onset.flatMap { ProfileFieldFormat.isoDay($0.startDate(from: now)) }
        )
    }
}

/// What the intention step records — the web's `OnboardingIntentionKind` minus `later`,
/// which is the step's Passer.
nonisolated enum OnboardingIntentionKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case race
    case metric
    /// Keep fit, train regularly: no date and no figure.
    case habit

    var id: String { rawValue }

    var label: String {
        switch self {
        case .race: String(localized: "Une course")
        case .metric: String(localized: "Un chiffre à atteindre")
        case .habit: String(localized: "Garder la forme")
        }
    }

    var symbolName: String {
        switch self {
        case .race: "flag.checkered"
        case .metric: "gauge.with.needle"
        case .habit: "figure.walk.motion"
        }
    }

    var detail: String {
        switch self {
        case .race: String(localized: "Une date et une distance : ton plan y mène, semaine après semaine.")
        case .metric: String(localized: "Une FTP, une VMA, une charge au squat.")
        case .habit: String(localized: "Pas d'échéance. De la régularité, sans te blesser.")
        }
    }

    /// The hue its row takes on the goal page.
    var pillar: CliniquePillar {
        switch self {
        case .race: .coach
        case .metric: .sleep
        case .habit: .recovery
        }
    }
}

/// The few fields the wizard asks for a first goal, turned into the same payload as the
/// web's `buildOnboardingGoalPayload` (`src/lib/onboarding/status/intention.ts`).
nonisolated struct OnboardingIntentionDraft: Equatable, Codable, Sendable {
    /// What the plan aims at. Stored as soon as a choice is tapped; the page itself shows none
    /// until then (`OnboardingStore.chosenGoal`).
    var kind: OnboardingIntentionKind = .race

    /// Optional custom name (« Marathon de Paris »); empty → format label.
    var raceTitle = ""
    var raceDate: Date
    var raceLocation = ""
    /// ADR-082 structured race — required for a race intention.
    var discipline: RaceDiscipline?
    var formatKey = ""
    /// « Terminer », « Sub 5 h » — optional.
    var targetPerformance = ""

    var metricTitle = ""
    var metricTargetText = ""
    var metricUnit = ""

    init(now: Date = Date(), calendar: Calendar = .current) {
        raceDate = calendar.date(byAdding: .month, value: 3, to: now) ?? now
    }

    var selectedFormat: RaceFormatEntry? {
        RaceFormatCatalog.entry(key: formatKey)
    }

    /// Accepts « 42,2 » as the French keyboard types it.
    var metricTarget: Double? {
        Double(metricTargetText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    /// Why the button is held, in the athlete's words — nil when the goal can be sent.
    var missingHint: String? {
        switch kind {
        case .race:
            if discipline == nil { return String(localized: "Choisis le sport de ta course.") }
            if formatKey.trimmed.isEmpty || RaceFormatCatalog.entry(key: formatKey) == nil {
                return String(localized: "Choisis la distance de ta course.")
            }
            return nil
        case .metric:
            if metricTitle.trimmed.isEmpty { return String(localized: "Choisis le chiffre que tu vises.") }
            return isValid ? nil : String(localized: "Règle la valeur visée.")
        case .habit:
            return nil
        }
    }

    var isValid: Bool {
        switch kind {
        case .race:
            return discipline != nil && !formatKey.trimmed.isEmpty && RaceFormatCatalog.entry(key: formatKey) != nil
        case .metric:
            guard let target = metricTarget, target.isFinite, target > 0 else { return false }
            return !metricTitle.trimmed.isEmpty && !metricUnit.trimmed.isEmpty
        case .habit:
            return true
        }
    }

    /// A race is the season's A goal; a metric starts from nothing measured yet.
    var goalInput: CreateGoalInput? {
        guard isValid else { return nil }
        switch kind {
        case .race:
            let format = selectedFormat
            let title = raceTitle.trimmed.isEmpty ? (format?.label ?? formatKey) : raceTitle.trimmed
            let distances = format?.distances
            return CreateGoalInput(
                title: title,
                kind: .race,
                priority: .a,
                targetDate: raceDate,
                location: raceLocation.trimmed.isEmpty ? nil : raceLocation.trimmed,
                raceFormat: format?.label,
                targetPerformance: targetPerformance.trimmed.isEmpty ? nil : targetPerformance.trimmed,
                discipline: discipline?.rawValue,
                formatKey: formatKey,
                swimM: distances?.swimM,
                bikeM: distances?.bikeM,
                runM: distances?.runM,
                run2M: distances?.run2M,
                segments: distances?.segments
            )
        case .metric:
            return CreateGoalInput(
                title: metricTitle.trimmed,
                kind: .metric,
                targetValue: metricTarget,
                unit: metricUnit.trimmed
            )
        case .habit:
            return CreateGoalInput(title: String(localized: "Garder la forme"), kind: .habit)
        }
    }
}

/// A figure an athlete commonly aims at, offered as a chip so nothing is typed: its name, its
/// unit and the range its ruler covers. Anything else is a goal added later, in Objectifs.
nonisolated struct OnboardingMetricPreset: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let unit: String
    let symbol: String
    let range: ClosedRange<Int>
    /// Where the ruler rests before it is touched.
    let resting: Int
    /// The practiced sport it belongs to.
    let sport: String

    static let all: [OnboardingMetricPreset] = [
        OnboardingMetricPreset(id: "vma", title: String(localized: "VMA"), unit: "km/h", symbol: "figure.run", range: 8...25, resting: 15, sport: "run"),
        OnboardingMetricPreset(id: "ftp", title: String(localized: "FTP"), unit: "W", symbol: "bicycle", range: 80...500, resting: 220, sport: "bike"),
        OnboardingMetricPreset(id: "swim100", title: String(localized: "100 m nage libre"), unit: "s", symbol: "figure.pool.swim", range: 50...180, resting: 105, sport: "swim"),
        OnboardingMetricPreset(id: "squat", title: String(localized: "Squat"), unit: "kg", symbol: "figure.strengthtraining.traditional", range: 20...300, resting: 80, sport: "strength"),
        OnboardingMetricPreset(id: "bench", title: String(localized: "Développé couché"), unit: "kg", symbol: "figure.strengthtraining.traditional", range: 20...250, resting: 60, sport: "strength"),
        OnboardingMetricPreset(id: "deadlift", title: String(localized: "Soulevé de terre"), unit: "kg", symbol: "figure.strengthtraining.traditional", range: 20...350, resting: 100, sport: "strength"),
        OnboardingMetricPreset(id: "pullups", title: String(localized: "Tractions"), unit: "reps", symbol: "figure.strengthtraining.functional", range: 1...50, resting: 8, sport: "strength"),
    ]

    /// The figures of the sports the athlete practices (a triathlete's three), catalog order.
    static func offered(for sports: Set<String>) -> [OnboardingMetricPreset] {
        let practiced = sports.contains("triathlon") ? sports.union(["run", "bike", "swim"]) : sports
        return all.filter { practiced.contains($0.sport) }
    }
}

nonisolated extension OnboardingIntentionDraft {
    /// The preset the figure was chosen from, read back from its name and unit.
    var metricPreset: OnboardingMetricPreset? {
        OnboardingMetricPreset.all.first { $0.title == metricTitle && $0.unit == metricUnit }
    }

    /// Choosing a figure names the goal and its unit; the value is asked again, on its own ruler.
    mutating func choose(_ preset: OnboardingMetricPreset) {
        guard preset != metricPreset else { return }
        metricTitle = preset.title
        metricUnit = preset.unit
        metricTargetText = ""
    }

    /// The whole number the ruler holds.
    var metricValue: Int? {
        get { metricTarget.flatMap { Int(exactly: $0.rounded()) } }
        set { metricTargetText = newValue.map(String.init) ?? "" }
    }

    /// What the weeks left allow, said in a few words under their count.
    static func preparationVerdict(weeks: Int) -> String {
        switch weeks {
        case ..<4: String(localized: "Court : on vise d'arriver frais.")
        case ..<8: String(localized: "Serré, mais faisable.")
        case ...20: String(localized: "Le temps d'un vrai plan.")
        default: String(localized: "Large : on construit d'abord la base.")
        }
    }
}

/// How a weekly count of sessions reads on the week page: its name, and how the days chosen
/// stand against it.
nonisolated enum OnboardingWeekLevel {
    static func label(sessions: Int) -> String {
        switch sessions {
        case ...1: String(localized: "Découverte")
        case 2: String(localized: "Tranquille")
        case 3: String(localized: "Régulier")
        case 4: String(localized: "Soutenu")
        case 5: String(localized: "Intensif")
        case 6: String(localized: "Très intensif")
        default: String(localized: "Tous les jours")
        }
    }

    /// What the coach does with the days against the count — never a rule the athlete must meet.
    static func note(sessions: Int, days: Int) -> String {
        if days == 0 { return String(localized: "Le coach place tes séances sur ces jours.") }
        if sessions > days { return String(localized: "Plus de séances que de jours : le coach en double certains, par exemple natation le matin et course le soir.") }
        if sessions < days { return String(localized: "Plus de jours que de séances : le coach choisit les meilleurs selon ta récupération.") }
        return String(localized: "Une séance par jour préféré, repos entre les deux.")
    }
}

/// Weekday labels for the availability step, indexed by `Date#getDay` as the web stores them.
nonisolated enum OnboardingWeekday {
    static let shortLabels = [String(localized: "Dim"), String(localized: "Lun"), String(localized: "Mar"), String(localized: "Mer"), String(localized: "Jeu"), String(localized: "Ven"), String(localized: "Sam")]
    static let labels = [String(localized: "Dimanche"), String(localized: "Lundi"), String(localized: "Mardi"), String(localized: "Mercredi"), String(localized: "Jeudi"), String(localized: "Vendredi"), String(localized: "Samedi")]

    static func label(_ day: Int) -> String {
        labels.indices.contains(day) ? labels[day] : ""
    }

    /// « 3 séances possibles · Mardi, Jeudi, Samedi » — nil when nothing is declared, rather
    /// than inventing a default.
    static func reading(_ availability: V1TrainingAvailability) -> String? {
        let days = availability.availableWeekdays
        guard !days.isEmpty else { return nil }
        let count = availability.targetSessionsPerWeek ?? days.count
        let sessions = count == 1 ? String(localized: "1 séance possible") : String(localized: "\(count) séances possibles")
        return "\(sessions) · \(days.map(label).joined(separator: ", "))"
    }
}

private extension String {
    nonisolated var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Why the athlete comes, beyond the coaching every account gets: each answer turns a part of
/// SharpIt on, and what is left unticked stays out of the app until Paramètres brings it back.
nonisolated enum OnboardingMotivation {
    /// The plan and the coach — said to be Pro here, so the paywall on the first week is no
    /// surprise (SHARPIT ADR-097); the athlete's own data stays free.
    static let coachingTitle = String(localized: "Être coaché vers mon objectif")
    static let coachingDetail = String(localized: "Ton plan et ton coach, avec SharpIt Pro. Tes données restent gratuites.")

    /// The pillar's hue a feature takes on its row.
    static func hue(_ feature: SharpitFeature) -> CliniquePillar {
        switch feature {
        case .health: .sleep
        case .journal: .coach
        case .nutrition: .nutrition
        case .regularity: .recovery
        }
    }

    /// The question as the athlete reads it, one per feature.
    static func title(_ feature: SharpitFeature) -> String {
        switch feature {
        case .health: String(localized: "Suivre ma santé")
        case .journal: String(localized: "Comprendre l'effet de mes habitudes")
        case .nutrition: String(localized: "Suivre ce que je mange")
        case .regularity: String(localized: "Garder un œil sur ma régularité")
        }
    }

    static func detail(_ feature: SharpitFeature) -> String {
        switch feature {
        case .health: String(localized: "Cœur au repos, VFC, sommeil, VO₂max : l'onglet Santé.")
        case .journal: String(localized: "Alcool, écrans, humeur : leur effet sur ta nuit et ta récupération.")
        case .nutrition: String(localized: "Tes repas face à ta charge du jour.")
        case .regularity: String(localized: "Tes jours d'entraînement autour d'aujourd'hui, sur Résumé et en widget.")
        }
    }

    /// Health first: it is what most athletes come for after the coach.
    static let order: [SharpitFeature] = [.health, .journal, .nutrition, .regularity]
}
