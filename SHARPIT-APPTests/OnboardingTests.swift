import Foundation
import Testing
@testable import Sharpit

// MARK: - Stubs

private actor RecordingProfileClient: AthleteProfileServing {
    private(set) var patches: [AthleteProfilePatch] = []
    private var profile: V1AthleteProfile
    private let failsPatch: Bool
    private let failsRead: Bool

    init(_ profile: V1AthleteProfile = V1AthleteProfile(), failsPatch: Bool = false, failsRead: Bool = false) {
        self.profile = profile
        self.failsPatch = failsPatch
        self.failsRead = failsRead
    }

    func athleteProfile(token _: String) async throws -> V1AthleteProfile {
        if failsRead { throw SharpitAPIError.transport }
        return profile
    }

    func patchAthleteProfile(_ patch: AthleteProfilePatch, token _: String) async throws -> V1AthleteProfile {
        if failsPatch { throw SharpitAPIError.server }
        patches.append(patch)
        return profile
    }

    func thresholdHistory(token _: String) async throws -> [V1ThresholdSnapshot] { [] }
}

private actor RecordingGoalClient: GoalServing {
    private(set) var created: [CreateGoalInput] = []
    private let refuses: Bool

    init(refuses: Bool = false) { self.refuses = refuses }

    func goals(token _: String) async throws -> [V1Goal] { [] }

    func createGoal(_ input: CreateGoalInput, token _: String) async throws -> V1Goal {
        if refuses { throw SharpitAPIError.badRequest }
        created.append(input)
        return V1Goal(title: input.title, kind: input.kind)
    }

    func toggleAchieved(id _: String, achieved _: Bool, token _: String) async throws -> V1Goal {
        throw SharpitAPIError.server
    }

    func deleteGoal(id _: String, token _: String) async throws {}
}

private actor RecordingOnboardingClient: OnboardingServing {
    private(set) var completions = 0
    private let fails: Bool

    init(fails: Bool = false) { self.fails = fails }

    func completeOnboarding(token _: String) async throws {
        if fails { throw SharpitAPIError.server }
        completions += 1
    }
}

@MainActor
private final class RecordingPlanClient: CoachPlanServing {
    private(set) var requestedGoalIds: [String?] = []
    private(set) var inserted: [(sessions: [V1GeneratedSession], goalId: String?)] = []
    private let fails: Bool
    /// The server's `pro_required` on « Ajouter » (SHARPIT ADR-097).
    private let insertProOnly: Bool

    init(fails: Bool = false, insertProOnly: Bool = false) {
        self.fails = fails
        self.insertProOnly = insertProOnly
    }

    func generateWeek(
        days _: Int,
        goalId: String?,
        focus _: String?,
        startDate _: Date?,
        token _: String,
        onDraft: @escaping @Sendable ([V1GeneratedSession]) -> Void
    ) async throws -> V1GeneratedPlan {
        requestedGoalIds.append(goalId)
        if fails { throw SharpitAPIError.server }
        onDraft([])
        return V1GeneratedPlan(summary: "Installation", sessions: [
            V1GeneratedSession(date: "2026-09-28", type: .run, intensity: "ENDURANCE", title: "Footing", description: "", durationMin: 45, load: 40),
            V1GeneratedSession(date: "2026-09-30", type: .run, intensity: "THRESHOLD", title: "Seuil", description: "", durationMin: 55, load: 62),
        ])
    }


    func insertWeek(_ sessions: [V1GeneratedSession], goalId: String?, token _: String) async throws {
        if insertProOnly { throw SharpitAPIError.proRequired }
        inserted.append((sessions, goalId))
    }
}

private actor NoteRecorder: PhysicalNoteCreating {
    private(set) var notes: [CreatePhysicalNoteInput] = []

    func createNote(_ input: CreatePhysicalNoteInput, token _: String) async throws { notes.append(input) }

    func recordNote(_ input: CreatePhysicalNoteInput, token _: String) async throws -> String? {
        notes.append(input)
        return "note-\(notes.count)"
    }

    private(set) var withdrawn: [String] = []
    func withdrawNote(id: String, token _: String) async throws { withdrawn.append(id) }
}

private actor WeightRecorder: BodyWeightWriting {
    private(set) var saved: [Double] = []

    func saveWeight(kilograms: Double, on _: Date, token _: String) async throws { saved.append(kilograms) }
}

/// The guest route, in memory: refuses unless a token is given, and notes what was claimed.
private actor StubGuest: OnboardingGuestServing {
    private let token: String?
    private(set) var opened = 0
    private(set) var claimed: [String] = []
    private let claim: GuestClaim

    private let refusal: SharpitAPIError

    init(token: String? = nil, claim: GuestClaim = .claimed, refusal: SharpitAPIError = .rateLimited) {
        self.token = token
        self.claim = claim
        self.refusal = refusal
    }

    func openGuest() async throws -> String {
        opened += 1
        guard let token else { throw refusal }
        return token
    }

    func claim(guestToken: String, token _: String) async throws -> GuestClaim {
        claimed.append(guestToken)
        return claim
    }
}

private actor GroundRecorder: HealthGroundWriting {
    private(set) var sets: [[HealthGroundInput]] = []

    func replaceHealthGrounds(_ grounds: [HealthGroundInput], token _: String) async throws { sets.append(grounds) }
}

private actor NameRecorder {
    private(set) var names: [String] = []

    func save(_ name: String) { names.append(name) }
}

/// Fails its first `failures` completions, then succeeds.
private actor FlakyOnboardingClient: OnboardingServing {
    private(set) var completions = 0
    private var failures: Int

    init(failures: Int) { self.failures = failures }

    func completeOnboarding(token _: String) async throws {
        if failures > 0 {
            failures -= 1
            throw SharpitAPIError.server
        }
        completions += 1
    }
}

/// The server's pull of the linked sources: who asked, and how many times.
private actor PullRecorder: SyncServing {
    private(set) var tokens: [String] = []

    func syncStatus(token: String) async throws -> V1SyncStatus {
        V1SyncStatus(lastSyncAt: nil, providers: [])
    }

    func sync(token: String) async throws -> V1SyncStatus {
        tokens.append(token)
        return V1SyncStatus(lastSyncAt: nil, providers: [])
    }
}

@MainActor
private func makeStore(
    profile: RecordingProfileClient = RecordingProfileClient(),
    goals: RecordingGoalClient = RecordingGoalClient(),
    onboarding: any OnboardingServing = RecordingOnboardingClient(),
    consents: StubConsentClient = StubConsentClient(),
    plan: RecordingPlanClient = RecordingPlanClient(),
    notes: NoteRecorder = NoteRecorder(),
    grounds: GroundRecorder = GroundRecorder(),
    names: NameRecorder = NameRecorder(),
    weights: WeightRecorder = WeightRecorder(),
    guest: StubGuest = StubGuest(),
    sync: PullRecorder = PullRecorder(),
    consentsOwed: Bool = false,
    currentConsents: V1PrivacyConsents? = nil,
    stepMemory: OnboardingStepMemory? = nil,
    hasAccount: Bool = true,
    draftFile: OnboardingDraftFile? = nil,
    accountDraftFile: OnboardingDraftFile? = nil,
    onAccountNeeded: (() -> Void)? = nil,
    onExit: (() -> Void)? = nil
) -> OnboardingStore {
    OnboardingStore(
        services: OnboardingServices(
            profile: profile,
            goals: goals,
            onboarding: onboarding,
            consents: consents,
            plan: plan,
            physicalNotes: notes,
            healthGrounds: grounds,
            bodyWeight: weights,
            guest: guest,
            sync: sync,
            saveFirstName: { await names.save($0) }
        ),
        consentsOwed: consentsOwed,
        currentConsents: currentConsents,
        stepMemory: stepMemory,
        hasAccount: hasAccount,
        draftFile: draftFile,
        accountDraftFile: accountDraftFile,
        onAccountNeeded: onAccountNeeded,
        onExit: onExit,
        tokenProvider: { "t" }
    )
}

/// Fills the identity step so « Continuer » can run.
@MainActor
private func fillIdentity(_ store: OnboardingStore, firstName: String = "Zoé") {
    store.identity.firstName = firstName
    store.identity.sex = .female
    store.identity.heightCm = 168
    store.identity.birthDate = Calendar.current.date(byAdding: .year, value: -30, to: .now)
}

/// Answers « Où tu en es » for every sport it asks about — a beginner — and moves on.
@MainActor
private func answerPractice(_ store: OnboardingStore) async {
    for sport in store.practiceSports {
        store.setPractice(sport) {
            $0.span = .never
            $0.continuousMin = 0
        }
    }
    await store.advance()
}

/// The race the walks aim at when they set a goal.
@MainActor
private func setRace(_ store: OnboardingStore) {
    store.intention.discipline = .triathlon
    store.intention.formatKey = "TRI_L"
    store.intention.raceTitle = "Triathlon de Nice"
}

/// Loads the wizard and walks it to the week: an endurance sport, the goal (a race, or
/// skipped), then the identity, each saved as it is left.
@MainActor
private func storeOnWeek(_ store: OnboardingStore, race: Bool = false) async {
    await store.load()
    store.toggleSport("run")
    await store.advance()
    await answerPractice(store) // Où tu en es
    if race {
        store.chooseGoal(.race) // Objectif: one tap, then its detail
        await store.advance()
        setRace(store)
        await store.advance()
    } else {
        await store.skip()
    }
    fillIdentity(store)
    await store.advance() // Toi
    await store.advance() // Ta taille
}

/// Walks on to the body: the week skipped (declared empty).
@MainActor
private func storeOnInjuries(_ store: OnboardingStore, race: Bool = false) async {
    await storeOnWeek(store, race: race)
    await store.skip()
}

/// The first week is generated in a task of its own; this waits for it to settle.
@MainActor
private func settledFirstWeek(_ store: OnboardingStore) async -> OnboardingStore.FirstWeek {
    for _ in 0..<500 where store.firstWeek == .generating {
        try? await Task.sleep(for: .milliseconds(2))
    }
    return store.firstWeek
}

private actor StubConsentClient: PrivacyConsentServing {
    private var current: V1PrivacyConsents
    private let fails: Bool
    private(set) var updates: [PrivacyConsentUpdate] = []

    init(_ consents: V1PrivacyConsents = .accepted, fails: Bool = false) {
        current = consents
        self.fails = fails
    }

    func consents(token _: String) async throws -> V1PrivacyConsents {
        if fails { throw SharpitAPIError.transport }
        return current
    }

    func updateConsents(_ update: PrivacyConsentUpdate, token _: String) async throws -> V1PrivacyConsents {
        updates.append(update)
        return current
    }
}

extension V1PrivacyConsents {
    nonisolated static let accepted = V1PrivacyConsents(
        termsAcceptedAt: Date(timeIntervalSince1970: 1_800_000_000),
        privacyAcceptedAt: Date(timeIntervalSince1970: 1_800_000_000),
        privacyVersion: "v0-2026-09",
        healthDataConsentAt: Date(timeIntervalSince1970: 1_800_000_000),
        currentPrivacyVersion: "v0-2026-09"
    )
}

private func freshDefaults(_ name: String) throws -> UserDefaults {
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    return defaults
}

// MARK: - Profile contract

@Test func aNullCompletionStampMeansTheWizardIsOwed() throws {
    let json = Data(#"{ "displayMode": "essential", "onboardingCompletedAt": null }"#.utf8)

    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: json)

    #expect(profile.needsOnboarding)
    #expect(profile.onboardingCompletedAt == nil)
}

@Test func aStampedProfileIsDone() throws {
    let json = Data(#"{ "onboardingCompletedAt": "2026-09-20T08:12:44.120Z" }"#.utf8)

    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: json)

    #expect(!profile.needsOnboarding)
    #expect(profile.onboardingCompletedAt != nil)
}

/// The web's fallback payload for an athlete with no row carries no stamp at all — as on the
/// web, that never traps anyone in the wizard.
@Test func aPayloadWithoutTheStampIsNotOwedTheWizard() throws {
    let json = Data(#"{ "id": "a1", "displayMode": "essential", "tier": "FREE" }"#.utf8)

    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: json)

    #expect(!profile.needsOnboarding)
}

@Test func theOwedWizardSurvivesTheCache() throws {
    let owed = V1AthleteProfile(needsOnboarding: true)

    let decoded = try JSONDecoder().decode(V1AthleteProfile.self, from: JSONEncoder().encode(owed))

    #expect(decoded.needsOnboarding)
}

@Test func theTrainingWeekDecodesMondayFirst() throws {
    let json = Data(#"""
    { "trainingAvailability": { "version": 1, "targetSessionsPerWeek": 3, "availableWeekdays": [0, 2, 4, 2, 9] } }
    """#.utf8)

    let profile = try JSONDecoder().decode(V1AthleteProfile.self, from: json)

    #expect(profile.trainingAvailability?.availableWeekdays == [2, 4, 0])
    #expect(profile.trainingAvailability?.targetSessionsPerWeek == 3)
}

@Test func theTrainingWeekPatchCarriesTheWebShape() {
    var patch = AthleteProfilePatch()

    patch.setTrainingAvailability(V1TrainingAvailability(availableWeekdays: [6, 2, 4]))

    #expect(patch.fields["trainingAvailability"] == .object([
        "version": .number(1),
        "targetSessionsPerWeek": .number(3),
        "availableWeekdays": .array([.number(2), .number(4), .number(6)]),
    ]))
}

@Test func anEmptyWeekIsDeclaredEmptyNotCleared() {
    var patch = AthleteProfilePatch()

    patch.setTrainingAvailability(V1TrainingAvailability())

    #expect(patch.fields["trainingAvailability"] == .object([
        "version": .number(1),
        "targetSessionsPerWeek": .null,
        "availableWeekdays": .array([]),
    ]))
}

// MARK: - Steps

@Test func theWizardOpensOnTheRaceThenPlansItsWeek() {
    // The race first, as the landing sells it; raw values stay in declaration order for the
    // step memories already on iPhones.
    #expect(OnboardingStep.order == [
        .sports, .practice, .goal, .goalDetail, .identity, .measures, .week, .injuries,
        .privacy, .sources, .firstWeek, .account,
    ])
    // The sources come before the week, so the coach reads a history; a guest holds both.
    #expect(OnboardingStore.guestSteps == [.sources, .firstWeek])
    // The features and the kit are no longer asked; their cases stay for stored raw values.
    #expect(Set(OnboardingStep.order).union([.motivation, .equipment]) == Set(OnboardingStep.allCases))
    #expect(OnboardingStep.identity.rawValue == 0 && OnboardingStep.firstWeek.rawValue == 9)
}

@Test func theIdentityHintNamesWhatIsMissing() {
    var draft = OnboardingIdentityDraft()
    draft.firstName = "Zoé"
    draft.heightCm = 170
    #expect(draft.missing == ["ton sexe", "ta date de naissance"])
    #expect(!draft.isValid)
}

@Test func onlyTheKitTheWeekAndTheGoalCanBeSkipped() {
    #expect(OnboardingStep.allCases.filter(\.allowsSkip) == [.week, .goal, .injuries, .goalDetail])
}

@MainActor
@Test func theConsentsAreAStepOnlyWhenOwed() {
    #expect(!makeStore().path.contains(.privacy))
    // The account has no page of its own: the sign-up drawer opens from the consents.
    // No sport chosen yet: « Où tu en es » has nothing to ask.
    #expect(makeStore(consentsOwed: true).path == OnboardingStep.order.filter { $0 != .account && $0 != .practice })
    #expect(!makeStore(hasAccount: false).path.contains(.account))
}

@Test func theWeekReadsAsSessionsThenDays() {
    #expect(OnboardingWeekday.reading(V1TrainingAvailability()) == nil)
    #expect(OnboardingWeekday.reading(V1TrainingAvailability(availableWeekdays: [3])) == "1 séance possible · Mercredi")
    #expect(
        OnboardingWeekday.reading(V1TrainingAvailability(availableWeekdays: [0, 2]))
            == "2 séances possibles · Mardi, Dimanche"
    )
}

// MARK: - Intention

@Test func aRaceBecomesTheSeasonsAGoal() {
    var draft = OnboardingIntentionDraft()
    draft.discipline = .run
    draft.formatKey = "RUN_MARATHON"
    draft.raceTitle = "  Marathon de Paris "
    draft.raceLocation = " "

    let input = draft.goalInput

    #expect(input?.title == "Marathon de Paris")
    #expect(input?.kind == .race)
    #expect(input?.priority == .a)
    #expect(input?.targetDate == draft.raceDate)
    #expect(input?.location == nil)
    #expect(input?.discipline == "RUN")
    #expect(input?.formatKey == "RUN_MARATHON")
    #expect(input?.raceFormat == "Marathon")
    #expect(input?.runM == 42_195)
    #expect(input?.targetPerformance == nil)
}

/// The server takes a trail or a ride as a structured race only with its climb, which the first
/// run does not ask: both go as a named race, or the goal is refused whole (422).
@Test func aTrailOrARideGoesAsANamedRaceWithoutAStructure() {
    for (discipline, key, label) in [(RaceDiscipline.trail, "TRAIL_CUSTOM", "Trail"), (.bike, "BIKE_CUSTOM", "Cyclosportive")] {
        var draft = OnboardingIntentionDraft()
        draft.discipline = discipline
        draft.formatKey = key

        let input = draft.goalInput
        #expect(input?.title == label)
        #expect(input?.raceFormat == label)
        #expect(input?.discipline == nil)
        #expect(input?.formatKey == nil)
        #expect(input?.runM == nil)
        #expect(input?.bikeM == nil)
    }
}

/// ADR-082 format key drives distances; a custom title stays optional.
@Test func aTriathletesRaceCarriesItsFormatKeyAndAim() {
    var draft = OnboardingIntentionDraft()
    draft.discipline = .triathlon
    draft.formatKey = "TRI_L"
    draft.raceTitle = "Nice"
    draft.targetPerformance = " Sub 5 h "

    #expect(draft.goalInput?.discipline == "TRIATHLON")
    #expect(draft.goalInput?.formatKey == "TRI_L")
    #expect(draft.goalInput?.raceFormat == "Triathlon L")
    #expect(draft.goalInput?.swimM == 1_900)
    #expect(draft.goalInput?.bikeM == 90_000)
    #expect(draft.goalInput?.runM == 21_097)
    #expect(draft.goalInput?.targetPerformance == "Sub 5 h")
    #expect(draft.goalInput?.title == "Nice")
}

@Test func aRaceWithoutFormatKeyIsInvalid() {
    var draft = OnboardingIntentionDraft()
    draft.raceTitle = "Marathon de Paris"
    #expect(!draft.isValid)
    draft.discipline = .run
    draft.formatKey = "RUN_MARATHON"
    #expect(draft.isValid)
}

@Test func emptyRaceTitleFallsBackToFormatLabel() {
    var draft = OnboardingIntentionDraft()
    draft.discipline = .run
    draft.formatKey = "RUN_10K"
    #expect(draft.goalInput?.title == "10 km")
}

@Test func aMetricNeedsATitleAPositiveTargetAndAUnit() {
    var draft = OnboardingIntentionDraft()
    draft.kind = .metric
    draft.metricTitle = "FTP"
    draft.metricTargetText = "0"
    draft.metricUnit = "W"
    #expect(!draft.isValid)

    draft.metricTargetText = "280,5"
    #expect(draft.goalInput?.targetValue == 280.5)
    #expect(draft.goalInput?.unit == "W")
    #expect(draft.goalInput?.priority == nil)

    draft.metricUnit = " "
    #expect(draft.goalInput == nil)
}

// MARK: - Store

@MainActor
@Test func sportsRefuseMobilityAlone() async {
    let profile = RecordingProfileClient()
    let store = makeStore(profile: profile)
    await store.load()

    store.toggleSport("mobility")
    await store.advance()

    #expect(store.step == .sports)
    #expect(!store.canAdvance)
    await store.flushWrites()
    #expect(await profile.patches.allSatisfy { $0.fields["practicedSports"] == nil })
}

/// Strength alone is a real programme (SHARPIT ADR-086): it goes on, with a palier for goal.
@MainActor
@Test func strengthAloneGoesOnWithAPalierGoal() async {
    let store = makeStore(profile: RecordingProfileClient())
    await store.load()

    store.toggleSport("strength")
    #expect(store.isStrengthOnly)
    await store.advance()

    #expect(store.step == .goal)
    #expect(store.intention.kind == .metric)
}

/// « Garder la forme » asks nothing more: no detail page, and the goal goes from the choice.
@MainActor
@Test func keepingFitHasNoDetailPage() async {
    let goals = RecordingGoalClient()
    let store = makeStore(goals: goals)
    await store.load()
    store.toggleSport("run")
    await store.advance()
    await answerPractice(store) // Où tu en es
    #expect(store.path.contains(.goalDetail))

    store.chooseGoal(.habit)
    #expect(!store.path.contains(.goalDetail))
    await store.advance()

    #expect(store.step == .identity)
    await store.flushWrites()
    #expect(await goals.created.map(\.title) == ["Garder la forme"])
}

@MainActor
@Test func sportsAreSavedInCatalogOrderBeforeMovingOn() async {
    let profile = RecordingProfileClient()
    let store = makeStore(profile: profile)
    await store.load()

    store.toggleSport("strength")
    store.toggleSport("run")
    await store.advance()
    await answerPractice(store) // Où tu en es

    #expect(store.step == .goal)
    await store.flushWrites()
    let patches = await profile.patches
    #expect(patches.first { $0.fields["practicedSports"] != nil }?.fields["practicedSports"] == .object([
        "version": .number(1),
        "sports": .array([.string("run"), .string("strength")]),
    ]))
}

@MainActor
@Test func aFailedSaveIsShownAndHoldsWhatDependsOnIt() async {
    let store = makeStore(profile: RecordingProfileClient(failsPatch: true))
    await store.load()

    store.toggleSport("bike")
    await store.advance()

    #expect(store.step == .practice)
    #expect(await store.flushWrites() == false)
    #expect(store.error == "Impossible d'enregistrer tes sports. On réessaie avant de continuer.")
    #expect(!store.isBusy)

    // The finish is held once, then a second tap lets the athlete in without the answer.
    store.showForDemo(.sources)
    await store.advance()
    #expect(store.step == .firstWeek)
    await store.finishWithoutFirstWeek()
    #expect(store.phase == .steps)
    #expect(store.error == "Une réponse n'a pas pu être enregistrée. Touche encore pour continuer sans elle.")
    await store.finishWithoutFirstWeek()
    #expect(store.phase == .bootstrap)
}

/// A step with nothing to save moves at once; the same tap delivered again must not skip the
/// step it lands on.
@MainActor
@Test func aTapFromAStepAlreadyLeftIsDropped() async {
    let profile = RecordingProfileClient()
    let store = makeStore(profile: profile)
    await storeOnWeek(store)

    await store.skip(from: .week)
    await store.skip(from: .week)
    await store.advance(from: .week)

    #expect(store.step == .injuries)
    await store.flushWrites()
    // Sports, the practice, the identity body and the week, each once.
    #expect(await profile.patches.count == 4)
}

@MainActor
@Test func skippingTheWeekStillDeclaresItEmpty() async {
    let profile = RecordingProfileClient()
    let store = makeStore(profile: profile)
    await storeOnWeek(store)

    await store.skip()

    #expect(store.step == .injuries)
    await store.flushWrites()
    #expect(await profile.patches.last?.fields.keys.contains("trainingAvailability") == true)
}

@MainActor
@Test func theWeekPageProposesThreeSessionsSpreadAndSkippingDropsThem() async {
    let store = makeStore()
    #expect(!store.canContinueFromWeek)

    store.proposeWeekIfNeeded()
    #expect(store.sessionsPerWeek == 3)
    #expect(store.availability.intensity == .steady)
    #expect(store.availability.availableWeekdays == [2, 4, 6])
    #expect(store.canContinueFromWeek)

    // Seen again, the page proposes nothing over what is there.
    store.setSessionsPerWeek(5)
    store.proposeWeekIfNeeded()
    #expect(store.sessionsPerWeek == 5)
}

@MainActor
@Test func theCountAndThePreferredDaysAreIndependent() {
    let store = makeStore()
    store.proposeWeekIfNeeded()

    // More sessions than days, and fewer: both are answers the coach works with.
    store.setSessionsPerWeek(6)
    #expect(store.availability.availableWeekdays == [2, 4, 6])
    #expect(store.availability.intensity == .max)
    #expect(store.canContinueFromWeek)
    store.setSessionsPerWeek(1)
    #expect(store.availability.intensity == .easy)
    #expect(store.canContinueFromWeek)

    store.setSessionsPerWeek(9)
    #expect(store.sessionsPerWeek == 7)
    store.setSessionsPerWeek(0)
    #expect(store.sessionsPerWeek == 1)

    store.toggleWeekday(2)
    store.toggleWeekday(4)
    store.toggleWeekday(6)
    #expect(store.availability.availableWeekdays.isEmpty)
    #expect(!store.canContinueFromWeek)
    store.toggleWeekday(1)
    #expect(store.availability.availableWeekdays == [1])
}

@Test func theIntensityFollowsTheCount() {
    #expect((1...7).map(TrainingIntensity.matching(sessions:)) == [.easy, .easy, .steady, .hard, .max, .max, .max])
    #expect(OnboardingWeekLevel.label(sessions: 1) != OnboardingWeekLevel.label(sessions: 2))
    #expect(Set((1...7).map(OnboardingWeekLevel.label(sessions:))).count == 7)
}

@Test func theTrainingWeekPatchCarriesTheIntensity() {
    var patch = AthleteProfilePatch()

    patch.setTrainingAvailability(V1TrainingAvailability(intensity: .easy, sessionsPerWeek: 2, availableWeekdays: [6, 2]))

    #expect(patch.fields["trainingAvailability"] == .object([
        "version": .number(1),
        "targetSessionsPerWeek": .number(2),
        "availableWeekdays": .array([.number(2), .number(6)]),
        "intensity": .string("easy"),
    ]))
}

/// The whole path of a new account: goal, consents with AI, the week generated towards the
/// goal while the sources are linked, then added to the plan and the wizard closed.
@MainActor
@Test func theFirstWeekIsPlannedTowardsTheGoalThenAdded() async {
    let goals = RecordingGoalClient()
    let consents = StubConsentClient()
    let plan = RecordingPlanClient()
    let notes = NoteRecorder()
    let onboarding = RecordingOnboardingClient()
    let store = makeStore(goals: goals, onboarding: onboarding, consents: consents, plan: plan, notes: notes, consentsOwed: true)
    await storeOnInjuries(store, race: true)
    #expect(store.step == .injuries)
    await store.flushWrites()
    #expect(await goals.created.map(\.title) == ["Triathlon de Nice"])
    #expect(await goals.created.first?.formatKey == "TRI_L")
    #expect(await goals.created.first?.discipline == "TRIATHLON")

    var knee = OnboardingInjuryDraft(bodyPart: "Genou")
    knee.kind = .pain
    knee.side = .right
    knee.onset = .weeks
    knee.pain = 5
    knee.impact = "MILD"
    store.saveInjury(knee)
    await store.advance()
    #expect(store.step == .privacy)
    await store.flushWrites()
    #expect(await notes.notes.isEmpty)

    await store.advance()
    #expect(store.step == .privacy)

    store.consents.acceptAll()
    await store.advance()
    // The sources come before the week, so the coach reads a history.
    #expect(store.step == .sources)
    await store.advance()
    #expect(store.step == .firstWeek)
    await store.flushWrites()
    #expect(await consents.updates == [.wall(ai: true)])
    await store.flushWrites()
    #expect(await notes.notes.map(\.title) == ["Douleur genou droit"])

    guard case .ready(_, let week) = await settledFirstWeek(store) else {
        Issue.record("The first week was not generated")
        return
    }
    #expect(week.count == 2)
    #expect(plan.requestedGoalIds.count == 1)
    #expect(plan.requestedGoalIds.first != nil)

    #expect(await onboarding.completions == 0)
    // « Garder ma semaine » adds it and ends the wizard.
    await store.advance()

    #expect(plan.inserted.count == 1)
    #expect(plan.inserted.first?.sessions.map(\.title) == ["Footing", "Seuil"])
    #expect(plan.inserted.first?.goalId != nil)
    #expect(await onboarding.completions == 1)
    #expect(store.phase == .bootstrap)
}

@MainActor
@Test func withoutTheAIConsentNoWeekIsGenerated() async {
    let plan = RecordingPlanClient()
    let onboarding = RecordingOnboardingClient()
    let store = makeStore(onboarding: onboarding, plan: plan, consentsOwed: true)
    await storeOnInjuries(store)
    await store.skip()

    store.consents.terms = true
    store.consents.privacy = true
    store.consents.health = true
    await store.advance()
    #expect(store.step == .sources)
    await store.advance()

    #expect(store.step == .firstWeek)
    #expect(store.firstWeek == .unavailable)
    #expect(plan.requestedGoalIds.isEmpty)

    await store.advance()
    #expect(store.phase == .bootstrap)
    #expect(await onboarding.completions == 1)
}

/// An athlete who already consented walks no privacy step: the week is written after the body.
@MainActor
@Test func consentsAlreadyGivenSkipThePrivacyStep() async {
    var consented = V1PrivacyConsents.accepted
    consented.aiProcessingConsentAt = Date(timeIntervalSince1970: 1_800_000_000)
    let store = makeStore(currentConsents: consented)
    await storeOnInjuries(store)
    await store.skip()

    #expect(store.step == .sources)
    await store.advance()
    #expect(store.step == .firstWeek)
    if case .ready = await settledFirstWeek(store) {} else {
        Issue.record("The first week was not generated")
    }
}

@MainActor
@Test func aFailedGenerationCanBeRetried() async {
    var consented = V1PrivacyConsents.accepted
    consented.aiProcessingConsentAt = Date(timeIntervalSince1970: 1_800_000_000)
    let plan = RecordingPlanClient(fails: true)
    let store = makeStore(plan: plan, currentConsents: consented)

    store.startFirstWeek()
    guard case .failed = await settledFirstWeek(store) else {
        Issue.record("The generation should have failed")
        return
    }
    store.startFirstWeek()
    _ = await settledFirstWeek(store)

    #expect(plan.requestedGoalIds.count == 2)
}

/// Coming back to the sources step with the same answers keeps the week the coach wrote.
@MainActor
@Test func theFirstWeekIsKeptWhileTheAnswersStayTheSame() async {
    var consented = V1PrivacyConsents.accepted
    consented.aiProcessingConsentAt = Date(timeIntervalSince1970: 1_800_000_000)
    let plan = RecordingPlanClient()
    let store = makeStore(plan: plan, currentConsents: consented)

    store.startFirstWeek()
    guard case .ready(_, let first) = await settledFirstWeek(store) else {
        Issue.record("The first week was not generated")
        return
    }
    store.startFirstWeek()

    #expect(plan.requestedGoalIds.count == 1)
    #expect(store.firstWeekSessions?.map(\.title) == first.map(\.title))
}

/// A changed answer makes the kept week stale: the coach writes it again.
@MainActor
@Test func aChangedAnswerWritesTheFirstWeekAgain() async {
    var consented = V1PrivacyConsents.accepted
    consented.aiProcessingConsentAt = Date(timeIntervalSince1970: 1_800_000_000)
    let plan = RecordingPlanClient()
    let store = makeStore(plan: plan, currentConsents: consented)

    store.startFirstWeek()
    _ = await settledFirstWeek(store)
    store.toggleSport("run")
    store.startFirstWeek()
    #expect(store.firstWeek == .generating)
    _ = await settledFirstWeek(store)

    #expect(plan.requestedGoalIds.count == 2)
    #expect(store.firstWeekSessions != nil)
}

/// The week is in the plan once: a completion that failed and is tried again adds nothing more.
@MainActor
@Test func aRetriedFinishNeverAddsTheWeekTwice() async {
    var consented = V1PrivacyConsents.accepted
    consented.aiProcessingConsentAt = Date(timeIntervalSince1970: 1_800_000_000)
    let plan = RecordingPlanClient()
    let onboarding = FlakyOnboardingClient(failures: 1)
    let store = makeStore(onboarding: onboarding, plan: plan, currentConsents: consented)
    await storeOnInjuries(store)
    await store.skip()
    #expect(store.step == .sources)
    await store.advance()
    _ = await settledFirstWeek(store)

    await store.advance()
    #expect(store.error == "Impossible de terminer l'onboarding. Réessaie.")
    #expect(store.phase == .steps)

    await store.advance()
    #expect(plan.inserted.count == 1)
    #expect(await onboarding.completions == 1)
    #expect(store.phase == .bootstrap)
}

@MainActor
@Test func theIdentityNeedsEveryFieldThenSavesItAndTheBody() async {
    let profile = RecordingProfileClient()
    let names = NameRecorder()
    let store = makeStore(profile: profile, names: names)
    await store.load()
    store.toggleSport("run")
    await store.advance()
    await answerPractice(store) // Où tu en es
    await store.skip()
    #expect(store.step == .identity)
    #expect(!store.canAdvance)

    store.identity.firstName = "  Zoé "
    #expect(!store.canAdvance)
    store.identity.sex = .female
    #expect(!store.canAdvance)
    let birth = Calendar.current.date(byAdding: .year, value: -30, to: .now)!
    store.identity.birthDate = birth
    #expect(store.canAdvance)
    await store.advance()

    // The height has its own page, and holds it until the ruler is moved.
    #expect(store.step == .measures)
    #expect(!store.canAdvance)
    store.identity.heightCm = 168
    await store.advance()

    #expect(store.step == .week)
    await store.flushWrites()
    #expect(await names.names == ["Zoé"])
    await store.flushWrites()
    let patch = await profile.patches.first { $0.fields["sex"] != nil }
    #expect(patch?.fields["sex"] == .string("female"))
    #expect(patch?.fields["heightCm"] == .number(168))
    #expect(patch?.fields["birthDate"] == .string(ProfileFieldFormat.isoDay(birth)!))
}

/// Consents already given: the injuries are written as the step is left.
@Test func anInjuryNeedsItsKindAndItsSideOnly() {
    var knee = OnboardingInjuryDraft(bodyPart: "Genou")
    #expect(!knee.isComplete)
    knee.kind = .pain
    #expect(!knee.isComplete)
    knee.side = .both
    #expect(knee.isComplete)
    // Unrated, the pain is noted at the threshold and its start left open.
    #expect(knee.note().severity == OnboardingInjuryDraft.painThreshold)
    #expect(knee.note().startDate == nil)
    #expect(knee.title == "Douleur genou des deux côtés")

    var back = OnboardingInjuryDraft(bodyPart: "Dos")
    back.kind = .injury
    back.onset = .persistent
    back.pain = 6
    back.impact = "LIMITING"
    #expect(back.isComplete)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let note = back.note(now: now)
    #expect(note.side == "NA")
    #expect(note.severity == 6)
    #expect(note.functionalImpact == "LIMITING")
    #expect(note.startDate == ProfileFieldFormat.isoDay(Calendar.current.date(byAdding: .day, value: -120, to: now)))
}

@Test func aFragileZoneIsWatchedWithoutPainQuestions() {
    var wrist = OnboardingInjuryDraft(bodyPart: "Poignet", side: .right)
    wrist.kind = .fragile
    #expect(wrist.isComplete)
    #expect(wrist.title == "Fragilité poignet droit")
    let note = wrist.note()
    #expect(note.category == "INJURY")
    #expect(note.status == "MONITORING")
    #expect(note.severity == 2)
    #expect(note.startDate == nil)

    var ankle = OnboardingInjuryDraft(bodyPart: "Cheville", side: .left)
    ankle.kind = .injury
    ankle.onset = .recent
    ankle.pain = 8
    ankle.impact = "STOPPED"
    #expect(ankle.warrantsCare)
}

/// Going back and forth over a step sends its answer once: no second goal, no second zone.
@MainActor
@Test func leavingAStepAgainWritesNothingTwice() async {
    let goals = RecordingGoalClient()
    let notes = NoteRecorder()
    let store = makeStore(goals: goals, notes: notes)
    await store.load()
    store.toggleSport("run")
    await store.advance()
    await answerPractice(store) // Où tu en es
    store.chooseGoal(.race)
    await store.advance()
    setRace(store)
    await store.advance()
    #expect(store.step == .identity)
    store.goBack()
    #expect(store.step == .goalDetail)
    await store.advance()
    #expect(store.step == .identity)
    fillIdentity(store)
    await store.advance()
    await store.advance()
    await store.skip()
    #expect(store.step == .injuries)

    var ankle = OnboardingInjuryDraft(bodyPart: "Cheville")
    ankle.kind = .injury
    ankle.onset = .recent
    ankle.pain = 8
    ankle.impact = "LIMITING"
    ankle.side = .left
    store.saveInjury(ankle)
    await store.advance()
    #expect(store.step == .sources)
    await store.flushWrites()
    #expect(await notes.notes.count == 1)

    store.goBack()
    #expect(store.step == .injuries)
    await store.advance()
    #expect(store.step == .sources)
    await store.flushWrites()

    #expect(await goals.created.count == 1)
    #expect(await notes.notes.count == 1)

    // Corrected from the week it stopped: the first answer is taken back, not left beside the new one.
    store.revise(.injuries)
    #expect(store.step == .injuries)
    ankle.pain = 3
    store.saveInjury(ankle)
    await store.advance()
    await store.flushWrites()
    #expect(await notes.notes.count == 2)
    #expect(await notes.withdrawn == ["note-1"])
}

@MainActor
@Test func injuriesAreWrittenAtOnceWhenNoConsentIsOwed() async {
    let notes = NoteRecorder()
    let store = makeStore(notes: notes)
    await storeOnInjuries(store)

    var back = OnboardingInjuryDraft(bodyPart: "Dos")
    back.kind = .pain
    back.onset = .recent
    back.pain = 2
    back.impact = "NONE"
    store.saveInjury(back)
    var ankle = OnboardingInjuryDraft(bodyPart: "Cheville")
    ankle.kind = .injury
    ankle.onset = .recent
    ankle.pain = 8
    ankle.impact = "LIMITING"
    store.saveInjury(ankle)
    #expect(store.injuries.count == 1)
    ankle.side = .left
    store.saveInjury(ankle)
    store.removeInjury("Dos")
    await store.advance()

    #expect(store.step == .sources)
    await store.flushWrites()
    let written = await notes.notes
    #expect(written.map(\.title) == ["Blessure cheville gauche"])
    #expect(written.first?.category == "INJURY")
    #expect(written.first?.side == "LEFT")
    #expect(written.first?.severity == 8)
}

@MainActor
@Test func aReopenedWizardStartsFromWhatWasSaved() async throws {
    let saved = V1AthleteProfile(
        equipment: V1AthleteEquipment(strengthVenue: "gym", owned: ["bike_home_trainer"]),
        practicedSports: V1AthletePracticedSports(sports: ["strength", "bike"]),
        trainingAvailability: V1TrainingAvailability(availableWeekdays: [1, 3])
    )
    let memory = OnboardingStepMemory(userId: "user_reopen", defaults: try freshDefaults("onboarding-reopen"))
    memory.step = .week
    let store = makeStore(profile: RecordingProfileClient(saved), stepMemory: memory)

    await store.load()

    #expect(store.phase == .steps)
    #expect(store.step == .week)
    #expect(store.sports == ["bike", "strength"])
    #expect(store.availability.availableWeekdays == [1, 3])
}

@MainActor
@Test func aFinishedWizardForgetsTheStep() async throws {
    let memory = OnboardingStepMemory(userId: "user_done", defaults: try freshDefaults("onboarding-done"))
    let store = makeStore(stepMemory: memory)
    await storeOnInjuries(store)
    #expect(memory.step == .injuries)

    store.showForDemo(.sources)
    await store.advance()
    await store.finishWithoutFirstWeek()

    #expect(memory.step == nil)
    #expect(store.phase == .bootstrap)
}

@MainActor
@Test func aFailedProfileReadStillOpensTheWizard() async {
    let store = makeStore(profile: RecordingProfileClient(failsRead: true))

    await store.load()

    #expect(store.phase == .steps)
    #expect(store.step == .sports)
    #expect(store.sports.isEmpty)
}

// MARK: - Gate

@MainActor
private func makeGate(
    consents: StubConsentClient = StubConsentClient(),
    profile: RecordingProfileClient = RecordingProfileClient(),
    defaults: UserDefaults,
    draftFile: OnboardingDraftFile? = nil,
    onStore: @escaping @MainActor (Bool) -> Void = { _ in }
) -> AccountGateModel {
    AccountGateModel(consentClient: consents, profileClient: profile, defaults: defaults, onboardingDraft: draftFile) { owed, current, _ in
        onStore(owed)
        return makeStore(consentsOwed: owed, currentConsents: current)
    }
}

@MainActor
@Test func theGateOpensTheWizardForAnOwedAthlete() async throws {
    let defaults = try freshDefaults("account-gate-owed")
    let gate = makeGate(profile: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)), defaults: defaults)

    await gate.resolve(userId: "user_1") { "t" }
    #expect(gate.status == .onboarding)
    #expect(gate.onboardingStore != nil)

    gate.onboardingFinished()
    #expect(gate.status == .ready)
    #expect(gate.onboardingStore == nil)

    // Remembered: a later launch goes straight to the tabs, even offline.
    let relaunch = makeGate(
        consents: StubConsentClient(fails: true),
        profile: RecordingProfileClient(failsRead: true),
        defaults: defaults
    )
    await relaunch.resolve(userId: "user_1") { "t" }
    #expect(relaunch.status == .ready)
}

/// A session refresh resolves the gate again; the open wizard must survive it untouched.
@MainActor
@Test func resolvingAgainKeepsTheOpenWizard() async throws {
    let gate = makeGate(
        profile: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)),
        defaults: try freshDefaults("account-gate-reresolve")
    )
    await gate.resolve(userId: "user_6") { "t" }
    let wizard = try #require(gate.onboardingStore)

    await gate.resolve(userId: "user_6") { "t" }

    #expect(gate.status == .onboarding)
    #expect(gate.onboardingStore === wizard)
}

/// A new account whose first read fails is never let into empty tabs: nothing would reopen
/// the wizard. It is told why and retries.
@MainActor
@Test func aFailedFirstReadHoldsANewAccountUntilRetried() async throws {
    let defaults = try freshDefaults("account-gate-offline")
    let offline = makeGate(
        consents: StubConsentClient(fails: true),
        profile: RecordingProfileClient(failsRead: true),
        defaults: defaults
    )

    await offline.resolve(userId: "user_2") { "t" }
    guard case .unreachable = offline.status else {
        Issue.record("expected unreachable, got \(offline.status)")
        return
    }

    let online = makeGate(profile: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)), defaults: defaults)
    await online.resolve(userId: "user_2") { "t" }
    #expect(online.status == .onboarding)
}

/// Right after sign-up Clerk may hand out no token yet: the gate waits for one instead of
/// opening the tabs without the wizard.
@MainActor
@Test func aTokenNotReadyYetStillOpensTheWizard() async throws {
    let gate = makeGate(
        profile: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)),
        defaults: try freshDefaults("account-gate-token")
    )
    var asks = 0
    await gate.resolve(userId: "user_9") {
        asks += 1
        if asks < 3 { throw SharpitAPIError.unauthorized }
        return "t"
    }
    #expect(asks == 3)
    #expect(gate.status == .onboarding)
}

@Test func theGateRetriesRefusalsButNotBadInput() {
    #expect(AccountGateModel.isWorthRetrying(SharpitAPIError.unauthorized))
    #expect(AccountGateModel.isWorthRetrying(SharpitAPIError.transport))
    #expect(!AccountGateModel.isWorthRetrying(SharpitAPIError.badRequest))
}

/// A new account's very first read can come before its row exists: the profile says nothing
/// about the wizard. The athlete is let in, but « done » is not remembered from it.
@MainActor
@Test func aProfileSilentAboutTheWizardDecidesNothingForNextTime() async throws {
    let defaults = try freshDefaults("account-gate-silent")
    let first = makeGate(profile: RecordingProfileClient(V1AthleteProfile()), defaults: defaults)
    await first.resolve(userId: "user_7") { "t" }
    #expect(first.status == .ready)

    let next = makeGate(profile: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)), defaults: defaults)
    await next.resolve(userId: "user_7") { "t" }
    #expect(next.status == .onboarding)
}

/// A phone that remembered « done » wrongly is put right by the server on the next launch.
@MainActor
@Test func theServerOutranksWhatThePhoneRemembers() async throws {
    let defaults = try freshDefaults("account-gate-remembered")
    defaults.set(true, forKey: "sharpit.onboarding.completed.user_8")
    let gate = makeGate(profile: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)), defaults: defaults)

    await gate.resolve(userId: "user_8") { "t" }

    #expect(gate.status == .onboarding)
}

/// A new account meets the consents inside the wizard, just before its sources — not a wall
/// in front of it.
@MainActor
@Test func aNewAccountConsentsInsideTheWizard() async throws {
    var owed: Bool?
    let gate = makeGate(
        consents: StubConsentClient(V1PrivacyConsents(currentPrivacyVersion: "v0-2026-09")),
        profile: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)),
        defaults: try freshDefaults("account-gate-wall")
    ) { owed = $0 }

    await gate.resolve(userId: "user_3") { "t" }

    #expect(gate.status == .onboarding)
    #expect(owed == true)
    #expect(gate.onboardingStore?.path.contains(.privacy) == true)
}

/// A finished athlete still meets the wall when the documents move to a new version.
@MainActor
@Test func aNewDocumentVersionBringsTheWallBack() async throws {
    let defaults = try freshDefaults("account-gate-version")
    defaults.set(true, forKey: "sharpit.onboarding.completed.user_4")
    var outdated = V1PrivacyConsents.accepted
    outdated.currentPrivacyVersion = "v1-2027-01"
    let gate = makeGate(consents: StubConsentClient(outdated), defaults: defaults)

    await gate.resolve(userId: "user_4") { "t" }

    #expect(gate.status == .consent(.documents))
}

@MainActor
@Test func withdrawingHealthPutsTheWallBack() async throws {
    let gate = makeGate(defaults: try freshDefaults("account-gate-withdraw"))
    await gate.resolve(userId: "user_5") { "t" }
    #expect(gate.status == .ready)

    var withdrawn = V1PrivacyConsents.accepted
    withdrawn.healthDataConsentAt = nil
    gate.consentsChanged(withdrawn)

    #expect(gate.status == .consent(.healthWithdrawn))
}

// MARK: - Consents

@Test func theWallReasonMirrorsTheWeb() {
    #expect(V1PrivacyConsents.accepted.wallReason == nil)
    #expect(V1PrivacyConsents(currentPrivacyVersion: "v0-2026-09").wallReason == .documents)

    var noHealth = V1PrivacyConsents.accepted
    noHealth.healthDataConsentAt = nil
    #expect(noHealth.wallReason == .healthWithdrawn)

    var onlyTerms = V1PrivacyConsents.accepted
    onlyTerms.privacyAcceptedAt = nil
    #expect(onlyTerms.wallReason == .documents)
}

@Test func theWallSendsHealthWithTheDocumentsAndLeavesUntickedOptionsAbsent() {
    #expect(PrivacyConsentUpdate.wall(ai: false).body == [
        "acceptLegal": true,
        "healthDataConsent": true,
    ])
    // The unofficial-sources acknowledgement is never sent from the iPhone: it covers Renpho
    // only, which the app cannot link.
    #expect(PrivacyConsentUpdate.wall(ai: true).body == [
        "acceptLegal": true,
        "healthDataConsent": true,
        "aiProcessingConsent": true,
    ])
}

@Test func acceptAllTicksAppleIntelligenceOnlyWhereItWasOffered() {
    var offered = OnboardingConsents()
    offered.onDeviceSuggestions = false
    offered.acceptAll()
    #expect(offered.onDeviceSuggestions == true)
    var notOffered = OnboardingConsents()
    notOffered.acceptAll()
    #expect(notOffered.onDeviceSuggestions == nil)
}

@Test func theOnboardingAnswerIsWhatTheNoteFormReads() {
    let name = "OnDeviceSuggestions-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    OnDeviceSuggestionsPreference.save(true, defaults: defaults)
    #expect(defaults.string(forKey: OnDeviceSuggestionsPreference.storageKey) == OnDeviceSuggestionsPreference.on.rawValue)
    OnDeviceSuggestionsPreference.save(false, defaults: defaults)
    #expect(defaults.string(forKey: OnDeviceSuggestionsPreference.storageKey) == OnDeviceSuggestionsPreference.off.rawValue)
}

@Test func aWithdrawalIsAnExplicitFalse() {
    var update = PrivacyConsentUpdate()
    update.healthDataConsent = false

    #expect(update.body == ["healthDataConsent": false])
}

@Test func theConsentEnvelopeDecodes() throws {
    let json = Data(#"""
    {
      "termsAcceptedAt": "2026-09-20T08:12:44.120Z",
      "privacyAcceptedAt": "2026-09-20T08:12:44.120Z",
      "privacyVersion": "v0-2026-09",
      "healthDataConsentAt": null,
      "aiProcessingConsentAt": "2026-09-20T08:12:44.120Z",
      "unofficialProvidersAckAt": null,
      "currentPrivacyVersion": "v0-2026-09"
    }
    """#.utf8)

    let consents = try JSONDecoder().decode(V1PrivacyConsents.self, from: json)

    #expect(consents.hasAIConsent)
    #expect(consents.unofficialProvidersAckAt == nil)
    #expect(consents.wallReason == .healthWithdrawn)
}

@MainActor
@Test func aSettingsChangeAdoptsWhatTheServerSaved() async {
    let client = StubConsentClient()
    let store = PrivacySettingsStore(client: client, tokenProvider: { "t" })
    await store.load()
    #expect(store.phase == .loaded)

    var update = PrivacyConsentUpdate()
    update.aiProcessingConsent = true
    let saved = await store.update(update)

    #expect(saved == .accepted)
    #expect(await client.updates == [update])
}

/// The features and the kit are no longer asked (2026-12-20): the week leads to the body, and
/// nothing writes features or equipment — every feature starts on, strength on the body's weight.
@MainActor
@Test func neitherTheFeaturesNorTheKitAreAsked() async {
    let profile = RecordingProfileClient()
    let store = makeStore(profile: profile)
    await storeOnInjuries(store)

    #expect(store.step == .injuries)
    #expect(!store.path.contains(.motivation) && !store.path.contains(.equipment))
    await store.flushWrites()
    let keys = await profile.patches.flatMap(\.fields.keys)
    #expect(!keys.contains("featurePrefs") && !keys.contains("equipment"))
}

/// Free athlete: the week is previewed, « Ajouter » asks for Pro (SHARPIT ADR-097); they can
/// still leave without inserting it.
@MainActor
@Test func aFreeAthleteIsAskedForProThenCanFinishWithoutTheWeek() async {
    var consented = V1PrivacyConsents.accepted
    consented.aiProcessingConsentAt = Date(timeIntervalSince1970: 1_800_000_000)
    let plan = RecordingPlanClient(insertProOnly: true)
    let onboarding = FlakyOnboardingClient(failures: 0)
    let store = makeStore(onboarding: onboarding, plan: plan, currentConsents: consented)
    await storeOnInjuries(store)
    await store.skip()
    await store.advance() // Sources
    _ = await settledFirstWeek(store)
    // The paywall draws the week the coach wrote.
    #expect(store.firstWeekSessions?.isEmpty == false)

    await store.advance()

    #expect(store.error == nil)
    #expect(store.firstWeekNeedsPro)
    #expect(plan.inserted.isEmpty)
    #expect(await onboarding.completions == 0)
    #expect(store.phase == .steps)

    await store.finishWithoutFirstWeek()
    #expect(await onboarding.completions == 1)
    #expect(store.phase == .bootstrap)
}

// MARK: - Before an account (SHARPIT ADR-097)

private func temporaryDraftFile() -> OnboardingDraftFile {
    OnboardingDraftFile(fileURL: FileManager.default.temporaryDirectory
        .appending(path: "OnboardingDraft-\(UUID().uuidString).json"))
}

private func kneePain() -> OnboardingInjuryDraft {
    var knee = OnboardingInjuryDraft(bodyPart: "Genou")
    knee.kind = .pain
    knee.side = .right
    knee.onset = .weeks
    knee.pain = 5
    knee.impact = "MILD"
    return knee
}

/// Sports to injuries, as before sign-up: an endurance sport, a race, week and equipment skipped.
@MainActor
private func answerTheProfileSteps(_ store: OnboardingStore) async {
    await storeOnInjuries(store, race: true)
    store.saveInjury(kneePain())
    await store.advance()
}

@Test func theDraftComesBackAsItWasAndStaysOutOfBackups() throws {
    let file = temporaryDraftFile()
    var draft = OnboardingDraft(step: .goal, answered: [.identity, .sports])
    draft.identity.firstName = "Zoé"
    draft.identity.sex = .female
    draft.sports = ["run"]
    draft.intention.discipline = .run
    draft.intention.formatKey = "RUN_MARATHON"
    draft.intention.raceTitle = "Nice"
    draft.injuries = [kneePain()]

    file.save(draft)

    #expect(file.load() == draft)
    #expect(BackupExclusion.isExcluded(file.fileURL))
    file.clear()
    #expect(file.load() == nil)
}

@MainActor
@Test func beforeAnAccountTheProfileStepsWriteNothingAndThenAskForOne() async {
    let profile = RecordingProfileClient()
    let goals = RecordingGoalClient()
    let notes = NoteRecorder()
    let names = NameRecorder()
    let file = temporaryDraftFile()
    var askedForAccount = 0
    let store = makeStore(
        profile: profile, goals: goals, notes: notes, names: names, consentsOwed: true,
        hasAccount: false, draftFile: file, onAccountNeeded: { askedForAccount += 1 }
    )

    await answerTheProfileSteps(store)

    // The consents come before the account, kept on the iPhone like the rest.
    #expect(store.step == .privacy)
    store.consents.health = true
    await store.advance()

    // No page in between: the consents' button opens the sign-up.
    #expect(askedForAccount == 1)
    #expect(store.step == .privacy)
    await store.flushWrites()
    #expect(await profile.patches.isEmpty)
    #expect(await goals.created.isEmpty)
    #expect(await notes.notes.isEmpty)
    #expect(await names.names.isEmpty)
    let draft = file.load()
    #expect(draft?.identity.firstName == "Zoé")
    #expect(draft?.answered == [.sports, .practice, .goal, .identity, .week, .injuries, .privacy])
    #expect(draft?.injuries == [kneePain()])
    #expect(draft?.consents?.health == true && draft?.consents?.ai == false)
    file.clear()
}

/// The consents chosen before sign-up are the account's first write, then the health data they
/// allow; with no guest athlete (the server refused one) the wizard opens on the sources, then the week.
@MainActor
@Test func theConsentsChosenBeforeSignUpAreSentWithTheAccount() async {
    let file = temporaryDraftFile()
    let before = makeStore(consentsOwed: true, hasAccount: false, draftFile: file)
    await answerTheProfileSteps(before)
    before.consents.acceptAll()
    await before.advance() // Confidentialité: no guest to be had, so the account is asked
    let consents = StubConsentClient()
    let notes = NoteRecorder()
    let plan = RecordingPlanClient()
    let store = makeStore(consents: consents, plan: plan, notes: notes, consentsOwed: true, draftFile: file)

    await store.load()

    #expect(store.step == .sources)
    #expect(!store.canGoBack)
    await store.advance()
    #expect(store.step == .firstWeek)
    #expect(await settledFirstWeek(store) != .unavailable)
    #expect(await notes.notes.map(\.title) == ["Douleur genou droit"])
    #expect(plan.requestedGoalIds.count == 1)
    #expect(file.load() == nil)
}

@MainActor
@Test func theGoalPageShowsNoChoiceUntilTappedAndForgetsItOnTheWayBack() async {
    let store = makeStore()
    await store.load()
    store.toggleSport("run")
    await store.advance()
    await answerPractice(store) // Où tu en es

    // Nothing chosen for the athlete, and no way on without a tap.
    #expect(store.step == .goal && store.chosenGoal == nil)
    #expect(!store.canAdvance)
    await store.advance()
    #expect(store.step == .goal)

    store.chooseGoal(.metric)
    #expect(store.chosenGoal == .metric)
    await store.advance()
    #expect(store.step == .goalDetail)

    store.goBack()
    #expect(store.step == .goal && store.chosenGoal == nil)
}

@Test func aFigureIsChosenFromThePresetsOfTheSportsPracticed() {
    #expect(OnboardingMetricPreset.offered(for: ["run"]).map(\.id) == ["vma"])
    #expect(OnboardingMetricPreset.offered(for: ["triathlon"]).map(\.id) == ["vma", "ftp", "swim100"])
    #expect(OnboardingMetricPreset.offered(for: ["strength"]).count == 4)

    var draft = OnboardingIntentionDraft()
    draft.kind = .metric
    #expect(draft.goalInput == nil)
    let ftp = OnboardingMetricPreset.all[1]
    draft.choose(ftp)
    #expect(draft.metricPreset == ftp)
    #expect(!draft.isValid)
    draft.metricValue = 280
    #expect(draft.goalInput?.title == "FTP" && draft.goalInput?.unit == "W" && draft.goalInput?.targetValue == 280)
    // Another figure asks its value again: 280 means nothing in km/h.
    draft.choose(OnboardingMetricPreset.all[0])
    #expect(draft.metricValue == nil)
    #expect(OnboardingMetricPreset.all.allSatisfy { $0.range.contains($0.resting) })
}

@Test func theWeeksLeftAreReadInAFewWords() {
    let verdicts = [2, 6, 12, 30].map(OnboardingIntentionDraft.preparationVerdict(weeks:))
    #expect(Set(verdicts).count == 4)
}

@MainActor
@Test func aRelaunchBeforeSignUpReopensTheStepReached() async {
    let file = temporaryDraftFile()
    let first = makeStore(consentsOwed: true, hasAccount: false, draftFile: file)
    await storeOnInjuries(first)

    let relaunched = makeStore(consentsOwed: true, hasAccount: false, draftFile: file)
    await relaunched.load()

    #expect(relaunched.step == .injuries)
    #expect(relaunched.identity.firstName == "Zoé")
    #expect(relaunched.sports == ["run"])
    file.clear()
}

@MainActor
@Test func theAccountReplaysTheDraftThenOpensWhereItIsNeeded() async {
    let file = temporaryDraftFile()
    await answerTheProfileSteps(makeStore(consentsOwed: true, hasAccount: false, draftFile: file))
    let profile = RecordingProfileClient()
    let goals = RecordingGoalClient()
    let notes = NoteRecorder()
    let names = NameRecorder()
    let store = makeStore(profile: profile, goals: goals, notes: notes, names: names, consentsOwed: true, draftFile: file)

    await store.load()
    await store.flushWrites()

    #expect(store.step == .privacy)
    #expect(!store.canGoBack)
    #expect(await names.names == ["Zoé"])
    #expect(await profile.patches.count == 4) // sports, practice, identity body, week
    #expect(await goals.created.map(\.title) == ["Triathlon de Nice"])
    // Health data: written with the consents, not before.
    #expect(await notes.notes.isEmpty)
    #expect(file.load() == nil)

    store.consents.acceptAll()
    await store.advance()
    await store.flushWrites()
    #expect(await notes.notes.map(\.title) == ["Douleur genou droit"])
}

@MainActor
@Test func aReplayThatFailsKeepsTheDraftForTheNextTry() async {
    let file = temporaryDraftFile()
    await answerTheProfileSteps(makeStore(consentsOwed: true, hasAccount: false, draftFile: file))
    let store = makeStore(profile: RecordingProfileClient(failsPatch: true), consentsOwed: true, draftFile: file)

    await store.load()
    #expect(!(await store.flushWrites()))

    #expect(store.error != nil)
    #expect(file.load() != nil)
    file.clear()
}

/// Back on the first pre-account step leaves the wizard for the welcome screen.
@MainActor
@Test func backOnTheFirstPreAccountStepLeavesTheWizard() async {
    var left = 0
    let store = makeStore(hasAccount: false, onExit: { left += 1 })
    await store.load()

    #expect(store.step == .sports)
    #expect(store.canGoBack)
    #expect(store.backLeavesWizard)
    store.goBack()
    #expect(left == 1)
}

/// « J'ai déjà un compte » on an onboarded account: the answers on the phone are not theirs.
@MainActor
@Test func anOnboardedAccountDropsTheDraft() async throws {
    let file = temporaryDraftFile()
    file.save(OnboardingDraft(step: .goal, answered: [.identity]))
    let gate = makeGate(
        profile: RecordingProfileClient(V1AthleteProfile(needsOnboarding: false)),
        defaults: try freshDefaults("account-gate-draft"),
        draftFile: file
    )

    await gate.resolve(userId: "user_9") { "t" }

    #expect(gate.status == .ready)
    #expect(file.load() == nil)
}

/// A draft saved on account steps (e.g. from an earlier build) never opens on them without an account.
@MainActor
@Test func preAccountDraftNeverReopensOnAccountSteps() async {
    let file = temporaryDraftFile()
    file.save(OnboardingDraft(step: .sources, answered: [.identity, .injuries]))

    let store = makeStore(consentsOwed: true, hasAccount: false, draftFile: file)
    await store.load()

    #expect(store.step == .privacy)
    file.clear()
}

// MARK: - The guest athlete (docs/adr/0061)

/// Quit on the sources with a guest holding the answers: reopened there, the guest still held.
@MainActor
@Test func aGuestLeftOnItsSourcesReopensThere() async {
    let file = temporaryDraftFile()
    file.save(OnboardingDraft(step: .sources, answered: [.identity, .privacy], guestToken: "sg_guest"))

    let store = makeStore(consentsOwed: true, hasAccount: false, draftFile: file)
    await store.load()

    #expect(store.step == .sources)
    #expect(store.hasGuest)
    file.clear()
}

/// Strava linked before sign-up: its history is pulled for the guest, and the coach waits for it.
@MainActor
@Test func aSourceLinkedByAGuestIsPulledBeforeTheWeek() async {
    let file = temporaryDraftFile()
    file.save(OnboardingDraft(step: .sources, answered: [.identity, .privacy], guestToken: "sg_guest"))
    let sync = PullRecorder()
    let store = makeStore(sync: sync, consentsOwed: true, hasAccount: false, draftFile: file)
    await store.load()

    store.pullLinkedSources()
    #expect(store.isPullingSources)
    await store.waitForSourcePull()

    #expect(!store.isPullingSources)
    #expect(await sync.tokens == ["sg_guest"])
    file.clear()
}

/// Sign-up asked from the sources (a provider needs the account): the account comes back to
/// them, the week still to write.
@MainActor
@Test func anAccountAskedFromTheSourcesComesBackToThem() async {
    let file = temporaryDraftFile()
    var draft = OnboardingDraft(step: .sources, answered: [.identity, .privacy])
    draft.guestClaimed = true
    file.save(draft)
    let plan = RecordingPlanClient()

    let store = makeStore(plan: plan, consentsOwed: true, draftFile: file)
    await store.load()

    #expect(store.step == .sources)
    #expect(plan.requestedGoalIds.isEmpty)
}

/// Before sign-up, once AI is allowed: a guest is opened, the answers are written to it — the
/// consents first — and the coach writes the week. The account is asked on that week.
/// A guest the server could not open — a dropped request, a 5xx — is no reason to ask for the
/// account: the page says so and the same button tries again.
@MainActor
@Test func aGuestThatCannotBeReachedIsSaidAndNeverAsksForTheAccount() async {
    var askedForAccount = 0
    let store = makeStore(
        guest: StubGuest(refusal: .server), consentsOwed: true,
        hasAccount: false, draftFile: temporaryDraftFile(), onAccountNeeded: { askedForAccount += 1 }
    )
    await answerTheProfileSteps(store)

    store.consents.acceptAll()
    await store.advance()

    #expect(askedForAccount == 0)
    #expect(store.step == .privacy)
    #expect(store.error != nil)
    #expect(!store.hasGuest)
}

/// A write the guest refuses would be refused to the account as well: the page says it and keeps
/// the guest, and no sign-up rises over the error.
@MainActor
@Test func aWriteTheGuestRefusesIsSaidAndNeverAsksForTheAccount() async {
    var askedForAccount = 0
    let store = makeStore(
        goals: RecordingGoalClient(refuses: true), guest: StubGuest(token: "sg_guest"), consentsOwed: true,
        hasAccount: false, draftFile: temporaryDraftFile(), onAccountNeeded: { askedForAccount += 1 }
    )
    await answerTheProfileSteps(store)

    store.consents.acceptAll()
    await store.advance()

    #expect(askedForAccount == 0)
    #expect(store.step == .privacy)
    #expect(store.error != nil)
    #expect(store.hasGuest)
}

@MainActor
@Test func theWeekIsWrittenForAGuestBeforeTheAccountIsAsked() async {
    let goals = RecordingGoalClient()
    let consents = StubConsentClient()
    let names = NameRecorder()
    let plan = RecordingPlanClient()
    let guest = StubGuest(token: "sg_guest")
    let file = temporaryDraftFile()
    var askedForAccount = 0
    let store = makeStore(
        goals: goals, consents: consents, plan: plan, names: names, guest: guest, consentsOwed: true,
        hasAccount: false, draftFile: file, onAccountNeeded: { askedForAccount += 1 }
    )
    await answerTheProfileSteps(store)

    store.consents.acceptAll()
    await store.advance()

    // The guest holds the sources too: Apple Santé is sent to it before the coach writes.
    #expect(store.step == .sources)
    #expect(store.hasGuest)
    var settled = 0
    store.settleSources = { settled += 1 }
    await store.advance()
    #expect(store.step == .firstWeek)
    #expect(askedForAccount == 0)
    #expect(await guest.opened == 1)
    #expect(await consents.updates == [.wall(ai: true)])
    #expect(await goals.created.count == 1)
    // The first name lives on the Clerk user, which a guest is not.
    #expect(await names.names.isEmpty)
    guard case .ready = await settledFirstWeek(store) else {
        Issue.record("The guest's week was not written")
        return
    }
    // The coach waited for the history a source was still sending.
    #expect(settled == 1)

    await store.advance()

    #expect(askedForAccount == 1)
    #expect(plan.inserted.isEmpty)
    let draft = file.load()
    #expect(draft?.guestToken == "sg_guest")
    #expect(draft?.keptWeek?.sessions.count == 2)
    #expect(draft?.weekDecided == true)
    #expect(draft?.createdGoalId != nil)
    file.clear()
}

/// The account took the guest's profile: nothing is created twice, the kept week goes in the
/// plan without a second tap, and the wizard is over: the sources were seen before the week.
@MainActor
@Test func theAccountAddsTheGuestsWeekAndCreatesNothingTwice() async {
    let file = temporaryDraftFile()
    let before = makeStore(guest: StubGuest(token: "sg_guest"), consentsOwed: true, hasAccount: false, draftFile: file)
    await answerTheProfileSteps(before)
    before.consents.acceptAll()
    await before.advance()
    await before.advance() // Sources
    _ = await settledFirstWeek(before)
    await before.advance()
    // What the gate does on a successful claim.
    var claimed = file.load() ?? OnboardingDraft()
    claimed.guestToken = nil
    claimed.guestClaimed = true
    file.save(claimed)
    let goals = RecordingGoalClient()
    let names = NameRecorder()
    let plan = RecordingPlanClient()
    let store = makeStore(goals: goals, plan: plan, names: names, consentsOwed: true, draftFile: file)

    await store.load()
    for _ in 0..<500 where store.phase != .bootstrap {
        try? await Task.sleep(for: .milliseconds(2))
    }

    #expect(store.phase == .bootstrap)
    #expect(plan.inserted.count == 1)
    #expect(plan.requestedGoalIds.isEmpty)
    #expect(await goals.created.isEmpty)
    #expect(await names.names == ["Zoé"])
    #expect(file.load() == nil)
}

/// No AI consent: the guest still holds the sources, the week's page says no week is written,
/// and only then is the account asked.
@MainActor
@Test func withoutTheAIConsentTheSourcesStillComeBeforeTheAccount() async {
    let guest = StubGuest(token: "sg_guest")
    var askedForAccount = 0
    let store = makeStore(
        guest: guest, consentsOwed: true, hasAccount: false, draftFile: temporaryDraftFile(),
        onAccountNeeded: { askedForAccount += 1 }
    )
    await answerTheProfileSteps(store)

    store.consents.health = true
    await store.advance()

    #expect(await guest.opened == 1)
    #expect(askedForAccount == 0)
    #expect(store.step == .sources)

    await store.advance()
    #expect(store.step == .firstWeek)
    #expect(store.firstWeek == .unavailable)
    await store.advance()
    #expect(askedForAccount == 1)
}

@MainActor
@Test func theGateHandsTheGuestToTheAccountBeforeAnyRead() async throws {
    let file = temporaryDraftFile()
    var draft = OnboardingDraft(step: .firstWeek, answered: [.identity])
    draft.guestToken = "sg_guest"
    draft.createdGoalId = "goal_1"
    file.save(draft)
    let guest = StubGuest()
    let gate = AccountGateModel(
        consentClient: StubConsentClient(), profileClient: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)),
        guestClient: guest, defaults: try freshDefaults("gate-guest-claimed"), onboardingDraft: file
    ) { owed, current, _ in makeStore(consentsOwed: owed, currentConsents: current) }

    await gate.resolve(userId: "user_1") { "t" }

    #expect(await guest.claimed == ["sg_guest"])
    #expect(file.load()?.guestToken == nil)
    #expect(file.load()?.guestClaimed == true)
    #expect(file.load()?.createdGoalId == "goal_1")
    file.clear()
}

/// An identity that already has a profile keeps it: the draft forgets the guest, so the
/// answers are replayed whole onto the account.
@MainActor
@Test func aRefusedClaimForgetsTheGuest() async throws {
    let file = temporaryDraftFile()
    var draft = OnboardingDraft(step: .firstWeek, answered: [.identity])
    draft.guestToken = "sg_guest"
    draft.createdGoalId = "goal_1"
    draft.weekDecided = true
    file.save(draft)
    let gate = AccountGateModel(
        consentClient: StubConsentClient(), profileClient: RecordingProfileClient(V1AthleteProfile(needsOnboarding: true)),
        guestClient: StubGuest(claim: .refused), defaults: try freshDefaults("gate-guest-refused"), onboardingDraft: file
    ) { owed, current, _ in makeStore(consentsOwed: owed, currentConsents: current) }

    await gate.resolve(userId: "user_1") { "t" }

    let kept = file.load()
    #expect(kept?.guestToken == nil)
    #expect(kept?.guestClaimed == nil)
    #expect(kept?.createdGoalId == nil)
    // The week and what was decided about it stay: the athlete has seen it.
    #expect(kept?.weekDecided == true)
    #expect(kept?.answered == [.identity])
    file.clear()
}

@MainActor
@Test func theTypedWeightFollowsTheHealthConsent() async {
    let weights = WeightRecorder()
    let store = makeStore(weights: weights, consentsOwed: true)
    await answerTheProfileSteps(store)
    store.identity.weightKg = 68
    #expect(await weights.saved.isEmpty)

    store.consents.health = true
    await store.advance()
    await store.flushWrites()

    #expect(await weights.saved == [68])
}

@MainActor
@Test func aResetErasesWhatTheIPhoneKeptAndLeavesTheWizard() async {
    let file = temporaryDraftFile()
    let memory = OnboardingStepMemory(userId: "u", defaults: UserDefaults(suiteName: UUID().uuidString)!)
    var left = 0
    let store = makeStore(consentsOwed: true, stepMemory: memory, hasAccount: false, draftFile: file, onExit: { left += 1 })
    await answerTheProfileSteps(store)
    #expect(file.load() != nil)

    store.resetJourney()

    #expect(left == 1)
    #expect(store.step == store.path[0])
    #expect(store.identity.firstName.isEmpty)
    #expect(store.injuries.isEmpty)
    #expect(file.load() == nil)
    #expect(memory.step == nil)
}

/// Back on the first step with an account leaves via onExit (e.g. signing out to the welcome screen).
@MainActor
@Test func backOnFirstStepWithAccountLeavesToWelcome() async {
    var left = 0
    let store = makeStore(hasAccount: true, onExit: { left += 1 })
    await store.load()

    #expect(store.step == .sports)
    #expect(store.canGoBack)
    #expect(store.backLeavesWizard)
    store.goBack()
    #expect(left == 1)
}

@MainActor
@Test func healthGroundsWaitForTheConsentThenGoOutAsOneSet() async {
    let grounds = GroundRecorder()
    let store = makeStore(grounds: grounds, consentsOwed: true)
    await storeOnInjuries(store)

    store.saveHealthGround(HealthGroundInput(key: "asthma", stage: "controlled"))
    store.saveHealthGround(HealthGroundInput(key: "asthma", stage: "uncontrolled"))
    store.saveHealthGround(HealthGroundInput(key: "osteoporosis", stage: "osteopenia"))
    #expect(store.healthGrounds.count == 2)
    await store.advance()
    #expect(store.step == .privacy)
    await store.flushWrites()
    #expect(await grounds.sets.isEmpty)

    store.consents.acceptAll()
    await store.advance()
    await store.flushWrites()
    #expect(await grounds.sets == [[
        HealthGroundInput(key: "asthma", stage: "uncontrolled"),
        HealthGroundInput(key: "osteoporosis", stage: "osteopenia"),
    ]])
}

@Test func theGroundsMirrorTheServerStagesAndOfferTheCycleToWomenOnly() {
    #expect(HealthGroundCatalog.entries(for: .female).contains { $0.key == "menstrual_cycle" })
    #expect(!HealthGroundCatalog.entries(for: .male).contains { $0.key == "menstrual_cycle" })
    #expect(!HealthGroundCatalog.entries(for: nil).contains { $0.key == "pregnancy" })
    #expect(HealthGroundCatalog.needsClearance(HealthGroundInput(key: "osteoporosis", stage: "vertebral_fracture")))
    #expect(!HealthGroundCatalog.needsClearance(HealthGroundInput(key: "osteoporosis", stage: "osteopenia")))
    for stage in HealthGroundCatalog.clearanceStages {
        let parts = stage.split(separator: ".").map(String.init)
        #expect(HealthGroundCatalog.entry(parts[0])?.stage(parts[1]) != nil)
    }
}

@Test func theWeekSpreadLeavesADayBetweenEffortsWhereItCan() {
    #expect(V1TrainingAvailability.spread(3) == [2, 4, 6])
    #expect(V1TrainingAvailability.spread(4) == [1, 3, 5, 0])
    #expect((0...8).allSatisfy { V1TrainingAvailability.spread($0).count == min(max($0, 0), 7) })
}

/// SHARPIT ADR-152: the onboarding asks intensity and days; the structured week the profile holds
/// (hours, days' shapes) is not its to erase.
@MainActor
@Test func choosingTheCountKeepsTheStructuredWeek() {
    let store = makeStore()
    store.availability.earliestStart = "07:30"
    store.availability.setDayPlan(V1DayPlan(length: .long), for: 1)

    store.setSessionsPerWeek(4)

    #expect(store.availability.intensity == .hard)
    #expect(store.availability.earliestStart == "07:30")
    #expect(store.availability.dayPlan(1)?.length == .long)
}

/// The app killed on the privacy step: the zones were waiting for the consent in memory only,
/// and the goal's id with them. The account's draft brings both back, and sends nothing twice.
@MainActor
@Test func aQuitBeforeTheConsentLosesNoZoneAndCreatesNoSecondGoal() async throws {
    let draft = temporaryDraftFile()
    let kept = temporaryDraftFile()
    await answerTheProfileSteps(makeStore(consentsOwed: true, hasAccount: false, draftFile: draft))
    let goals = RecordingGoalClient()
    let notes = NoteRecorder()
    let defaults = try freshDefaults("onboarding-quit-before-consent")
    let first = makeStore(
        goals: goals, notes: notes, consentsOwed: true,
        stepMemory: OnboardingStepMemory(userId: "user_quit", defaults: defaults),
        draftFile: draft, accountDraftFile: kept
    )
    await first.load()
    await first.flushWrites()
    #expect(first.step == .privacy)

    let relaunched = makeStore(
        goals: goals, notes: notes, consentsOwed: true,
        stepMemory: OnboardingStepMemory(userId: "user_quit", defaults: defaults),
        draftFile: draft, accountDraftFile: kept
    )
    await relaunched.load()
    #expect(relaunched.step == .privacy)
    #expect(relaunched.injuries == [kneePain()])
    #expect(relaunched.intention.raceTitle == "Triathlon de Nice")

    relaunched.consents.acceptAll()
    await relaunched.advance()
    await relaunched.flushWrites()

    #expect(await notes.notes.map(\.title) == ["Douleur genou droit"])
    #expect(await goals.created.count == 1)
    kept.clear()
}

@MainActor
@Test func anotherAccountNeverReadsAnAccountsDraft() {
    let mine = OnboardingDraftFile.account("user_a")
    let theirs = OnboardingDraftFile.account("user_b")
    mine.save(OnboardingDraft(injuries: [kneePain()]))

    #expect(theirs.load() == nil)
    OnboardingDraftFile.eraseAccountDrafts()
    #expect(mine.load() == nil)
}

/// Quit on the week's page and reopened: the week written is shown, the coach is not asked again.
@MainActor
@Test func aWrittenWeekSurvivesARelaunch() async {
    let file = temporaryDraftFile()
    let before = makeStore(guest: StubGuest(token: "sg_guest"), consentsOwed: true, hasAccount: false, draftFile: file)
    await answerTheProfileSteps(before)
    before.consents.acceptAll()
    await before.advance()
    await before.advance() // Sources
    _ = await settledFirstWeek(before)
    #expect(file.load()?.generatedWeek?.sessions.count == 2)

    let plan = RecordingPlanClient()
    let reopened = makeStore(plan: plan, consentsOwed: true, hasAccount: false, draftFile: file)

    #expect(reopened.step == .firstWeek)
    #expect(reopened.firstWeekSessions?.count == 2)
    #expect(plan.requestedGoalIds.isEmpty)
    file.clear()
}

/// What the app does not model (the coach's prescriptions) stays with a session kept on disk.
@Test func aKeptSessionKeepsWhatTheServerSent() throws {
    let sent = Data(#"{"date":"2026-12-15","type":"RUN","title":"Seuil","key":true,"prescription":{"blocks":3}}"#.utf8)
    let session = try JSONDecoder().decode(V1GeneratedSession.self, from: sent)
    let read = try JSONDecoder().decode(V1GeneratedSession.self, from: JSONEncoder().encode(session))

    #expect(read == session)
    #expect(read.insertBody == session.insertBody)
    #expect(read.isKey)
}

/// Back from the week's page and forward again with nothing changed: the same week, no second ask.
@MainActor
@Test func aWeekLeftAndComeBackToIsNotWrittenAgain() async {
    let plan = RecordingPlanClient()
    let store = makeStore(plan: plan, guest: StubGuest(token: "sg_guest"), consentsOwed: true, hasAccount: false)
    await answerTheProfileSteps(store)
    store.consents.acceptAll()
    await store.advance()
    await store.advance() // Sources
    _ = await settledFirstWeek(store)
    #expect(plan.requestedGoalIds.count == 1)

    // All the way back, then forward again, each page left as it was answered.
    var guardrail = 0
    while store.step != .sports, guardrail < 20 { store.goBack(); guardrail += 1 }
    #expect(store.step == .sports)
    guardrail = 0
    while store.step != .firstWeek, guardrail < 20 {
        if store.step == .goal { store.chooseGoal(store.intention.kind) }
        let before = store.step
        // A page the path's helper skipped is skipped again.
        if store.canAdvance { await store.advance() } else { await store.skip() }
        if store.step == before { Issue.record("stuck on \(before), canAdvance \(store.canAdvance), busy \(store.isBusy), week \(store.firstWeek)"); break }
        guardrail += 1
    }
    _ = await settledFirstWeek(store)

    #expect(store.step == .firstWeek)
    #expect(plan.requestedGoalIds.count == 1)
}

/// The sheet never asks the side: the finger gave it, and the other side touched makes it both.
@Test func aZoneTouchedOnItsOtherSideBecomesBoth() {
    typealias Draft = OnboardingInjuryDraft
    #expect(Draft.sideAfterTouch(declared: .left, touched: .right) == .both)
    #expect(Draft.sideAfterTouch(declared: .left, touched: .left) == .left)
    #expect(Draft.sideAfterTouch(declared: .both, touched: .left) == .both)
    #expect(Draft.sideAfterTouch(declared: nil, touched: nil) == nil)
}

/// A guest the account could not take: the answers are replayed, the week already seen stays.
@Test func aRefusedGuestKeepsTheWeekAlreadyWritten() {
    var draft = OnboardingDraft()
    draft.guestToken = "guest"
    draft.createdGoalId = "goal"
    draft.weekDecided = true
    draft.generatedWeek = OnboardingKeptWeek(summary: "Semaine", sessions: [])
    draft.forgetGuest()
    #expect(draft.guestToken == nil)
    #expect(draft.createdGoalId == nil)
    #expect(draft.weekDecided == true)
    #expect(draft.generatedWeek?.summary == "Semaine")
}

/// Apple Santé switched on for the guest stays on for the account that claimed it, owed the
/// year; an account that already answered keeps its own answer, and the guest's keys are gone.
@Test func theAccountTakesTheGuestsAppleHealthSwitch() throws {
    typealias Source = AppleHealthSource
    let defaults = try freshDefaults("guest-health-switch")
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    defaults.set(true, forKey: Source.enabledKey(userId: Source.guestUserId))
    defaults.set(now, forKey: Source.markerKey(.workouts, userId: Source.guestUserId))

    Source.handGuestSwitch(to: "user_new", defaults: defaults, now: now)

    #expect(defaults.bool(forKey: Source.enabledKey(userId: "user_new")))
    let from = try #require(defaults.object(forKey: Source.markerKey(.workouts, userId: "user_new")) as? Date)
    #expect(now.timeIntervalSince(from) > Double(Source.historyDays - 1) * 86_400)
    #expect(defaults.object(forKey: Source.enabledKey(userId: Source.guestUserId)) == nil)
    #expect(defaults.object(forKey: Source.markerKey(.workouts, userId: Source.guestUserId)) == nil)

    defaults.set(true, forKey: Source.enabledKey(userId: Source.guestUserId))
    defaults.set(false, forKey: Source.enabledKey(userId: "user_off"))
    Source.handGuestSwitch(to: "user_off", defaults: defaults, now: now)
    #expect(!defaults.bool(forKey: Source.enabledKey(userId: "user_off")))
    #expect(Source.firstRunHistoryDays == 42)
}


// MARK: - Où tu en es (SHARPIT-WEBAPP ADR-218)

@Test func aTriathleteIsAskedAboutAllThreeSportsAndStrengthAloneAboutNone() {
    #expect(OnboardingPractice.sports(for: ["triathlon"]) == ["run", "bike", "swim"])
    #expect(OnboardingPractice.sports(for: ["swim", "strength"]) == ["swim"])
    #expect(OnboardingPractice.sports(for: ["strength", "mobility"]).isEmpty)
}

@MainActor
@Test func thePracticeStepHoldsUntilEverySportIsAnsweredThenSendsTheWebShape() async {
    let profile = RecordingProfileClient()
    let store = makeStore(profile: profile)
    await store.load()
    store.toggleSport("run")
    store.toggleSport("bike")
    await store.advance()
    #expect(store.step == .practice)

    store.setPractice("run") { $0.span = .never; $0.continuousMin = 0 }
    #expect(!store.canAdvance)
    store.setPractice("bike") { $0.span = .overThreeYears; $0.sessionsPerWeek = 3; $0.continuousMin = 120 }
    #expect(store.canAdvance)
    await store.advance()
    #expect(store.step == .goal)

    await store.flushWrites()
    let sent = await profile.patches.first { $0.fields["trainingBackground"] != nil }?.fields["trainingBackground"]
    #expect(sent == .object([
        "version": .number(1),
        "sports": .object([
            "run": .object(["span": .string("never"), "sessionsPerWeek": .number(0), "continuousMin": .number(0)]),
            "bike": .object(["span": .string("over_3_years"), "sessionsPerWeek": .number(3), "continuousMin": .number(120)]),
        ]),
    ]))
}

@MainActor
@Test func strengthAloneSkipsThePracticeStep() async {
    let store = makeStore()
    await store.load()
    store.toggleSport("strength")
    #expect(!store.path.contains(.practice))
}

/// The journey's length, pinned (2026-12-20): a runner keeping fit walks nine pages, a
/// triathlete aiming at a race with the consents owed eleven — two fewer than before for both.
@MainActor
@Test func theJourneyIsAsShortAsItCanBe() async {
    let runner = makeStore()
    await runner.load()
    runner.toggleSport("run")
    runner.intention.kind = .habit
    #expect(runner.path == [.sports, .practice, .goal, .identity, .measures, .week, .injuries, .sources, .firstWeek])

    let triathlete = makeStore(consentsOwed: true)
    await triathlete.load()
    triathlete.toggleSport("triathlon")
    triathlete.chooseGoal(.race)
    #expect(triathlete.path.count == 11)
}

// MARK: - Où tu en es, one sentence a sport (docs/adr/0084)

@Test func aSportsSentenceSaysEveryAnswerAndAsksTheRest() {
    var answer = OnboardingPractice()
    #expect(answer.words(.span, sport: "run") == "depuis quand ?")
    answer.set(.span, index: 3, sport: "run")
    answer.set(.week, index: 3, sport: "run")
    answer.set(.length, index: 5, sport: "run")
    #expect(answer.words(.span, sport: "run") == "Depuis 1 à 3 ans")
    #expect(answer.words(.week, sport: "run") == "3 fois par semaine")
    #expect(answer.words(.length, sport: "run") == "je tiens 45\u{00A0}min sans marcher")
    #expect(OnboardingPractice.lengthClause(0, sport: "swim") == "je ne nage pas encore sans pause")
    #expect(OnboardingPractice.lengthClause(90, sport: "bike") == "ma plus longue sortie fait 1\u{00A0}h\u{00A0}30")
    #expect(OnboardingPractice.weekClause(5) == "5 fois ou plus par semaine")
    #expect(OnboardingPractice.options(.length, sport: "bike").count == OnboardingPractice.lengths(for: "bike").count)
}

/// The page opens on the first word unanswered; a pick stays on its word while the finger
/// slides, and the release moves on to the next word left, the next sport included.
@MainActor
@Test func theDockedStaircaseWalksTheWordsLeftToAnswer() async {
    let store = makeStore()
    await store.load()
    store.toggleSport("run")
    store.toggleSport("swim")
    await store.advance()
    #expect(store.step == .practice)

    store.focusFirstPracticeWord()
    #expect(store.practiceFocus == PracticeFocus(sport: "run", field: .span))
    store.pickPractice(1)
    store.pickPractice(3)
    #expect(store.practiceFocus == PracticeFocus(sport: "run", field: .span))
    #expect(store.practice["run"]?.span == .oneToThreeYears)
    store.advancePracticeFocus()
    #expect(store.practiceFocus == PracticeFocus(sport: "run", field: .week))

    // A word touched out of order is answered there; the walk then picks up what is left.
    store.practiceFocus = PracticeFocus(sport: "run", field: .length)
    store.pickPractice(4)
    store.advancePracticeFocus()
    #expect(store.practiceFocus == PracticeFocus(sport: "swim", field: .span))
    #expect(!store.canAdvance)

    store.pickPractice(0)
    store.advancePracticeFocus()
    store.pickPractice(0)
    store.advancePracticeFocus()
    store.pickPractice(0)
    store.advancePracticeFocus()
    // Only the run's week is left: the walk goes back to it.
    #expect(store.practiceFocus == PracticeFocus(sport: "run", field: .week))
    #expect(store.canAdvance)
}
