import Foundation
import Observation

/// The first-login wizard: what the athlete picked on each step, the write that leaves it, and
/// the first week the coach plans at the end.
///
/// Each step is saved as the athlete leaves it, so quitting half-way keeps what was answered;
/// the step reached is remembered too (`stepMemory`), so a relaunch reopens where it was. The
/// consents are a step of their own, just before the sources, when they are owed. Once they
/// allow AI, the first week is generated in the background while the athlete links their
/// sources, and it waits for them on the last step. The wizard is finished only by
/// `/api/v1/onboarding/complete` — never by the app deciding it.
///
/// Before an account exists the profile steps write nothing: what each would write is noted in
/// an `OnboardingDraft` on the phone. Once the consents allow AI, a guest athlete is opened
/// (`docs/adr/0061`), the noted steps are written to it and the coach writes the week; the
/// account is asked on that week (`onAccountNeeded`), takes the guest's profile, and the
/// wizard carries on with the sources. Without a guest — no AI consent, or the server refused
/// one — the account is asked first and its wizard replays the draft through the same writes.
@MainActor
@Observable
final class OnboardingStore {
    enum Phase: Equatable {
        /// Reading the profile, so a wizard reopened after a quit starts from what was saved.
        case loading
        case steps
        /// Finished server-side: the short beat before Résumé.
        case bootstrap
    }

    /// The first week, generated in the background once the consents allow AI.
    enum FirstWeek: Equatable {
        case idle
        /// No AI consent: nothing is generated, and the step says so.
        case unavailable
        case generating
        case ready(summary: String, sessions: [V1GeneratedSession])
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    private(set) var step: OnboardingStep = OnboardingStep.order[0]
    /// Which way the last move went, so a step slides in from the side the athlete is heading.
    private(set) var isMovingForward = true
    /// Set while a write is in flight, so the actions refuse a second tap.
    private(set) var isBusy = false
    private(set) var error: String?
    private(set) var firstWeek: FirstWeek = .idle
    /// When the coach was asked: the wait's lines are ticked from it, so the page left and come
    /// back to resumes where the wait stands instead of playing again.
    private(set) var firstWeekStartedAt: Date?
    /// The sessions the coach has written so far, shown as they arrive.
    private(set) var firstWeekDrafts: [V1GeneratedSession] = []
    /// Sessions the server's safety check rejected: never offered, only counted and explained.
    private(set) var firstWeekSetAside: [(session: V1GeneratedSession, reason: String?)] = []
    /// Free athlete: the week is ready to see, but « Ajouter » needs SharpIt Pro (ADR-097).
    private(set) var firstWeekNeedsPro = false

    /// The week the coach wrote, once it is ready to show.
    var firstWeekSessions: [V1GeneratedSession]? {
        if case .ready(_, let sessions) = firstWeek { return sessions }
        return nil
    }

    var identity = OnboardingIdentityDraft()
    /// Catalog order, as the web stores it.
    var sports: [String] = []
    /// What the athlete does in each endurance sport, keyed by the server's sport id (ADR-218).
    var practice: [String: OnboardingPractice] = [:]
    var availability = V1TrainingAvailability()
    var intention = OnboardingIntentionDraft()
    /// The goal tapped on this visit of its page: nothing is chosen until the athlete taps, and
    /// coming back to the page clears it (the athlete's call, 2026-12-13).
    private(set) var chosenGoal: OnboardingIntentionKind?
    /// True while the week shown is the one the page proposed, untouched: skipping drops it.
    private var weekIsProposal = false
    var consents = OnboardingConsents()
    /// One per zone, in the order the athlete touched them.
    private(set) var injuries: [OnboardingInjuryDraft] = []
    /// Health grounds (SHARPIT ADR-124): conditions with no zone, each with its stage.
    private(set) var healthGrounds: [HealthGroundInput] = []

    /// The steps this athlete walks: the privacy one only when the consents are owed, the
    /// account one only before sign-up, the goal's detail only when the goal has one.
    var path: [OnboardingStep] {
        OnboardingStep.order.filter { step in
            switch step {
            case .privacy: consentsOwed
            // No page asks for the account any more: the sign-up drawer opens from the last
            // page before it (the athlete's call, 2026-12-13). The case stays for stored raw values.
            case .account: false
            case .goalDetail: intention.kind != .habit
            // Strength or mobility alone: no endurance sport to place the athlete in.
            case .practice: !practiceSports.isEmpty
            default: true
            }
        }
    }

    private let consentsOwed: Bool

    private var createdGoalId: String?
    /// The goal as it was last sent: the step left again unchanged creates nothing more.
    private var sentIntention: OnboardingIntentionDraft?
    /// The zones the server already holds: leaving the step again, or a retry, sends only new ones.
    private var writtenInjuries: [OnboardingInjuryDraft] = []
    private var writtenNoteIds: [String: String] = [:]
    /// Health grounds were sent: taking the last one away is to be sent as well.
    private var sentHealthGrounds = false
    /// Not kept across a quit: the route replaces the day's weight, so sending it twice is harmless.
    private var writtenWeightKg: Int?
    /// Set once the week is in the plan, so a retried finish never adds it twice.
    private var addedFirstWeek = false
    private var hasAIConsent: Bool
    private var generation: Task<Void, Never>?

    /// False for the wizard before sign-up: nothing goes to the server, the draft holds it all.
    let hasAccount: Bool
    /// The steps a guest athlete holds before sign-up (`docs/adr/0066`): the sources, so the coach
    /// reads a history, then the week. Without a guest they wait for the account.
    static let guestSteps: Set<OnboardingStep> = [.sources, .firstWeek]
    /// True once a guest athlete holds the answers: Apple Santé can be sent to it.
    var hasGuest: Bool { guestToken != nil }
    /// Awaited before the coach is asked: the history a source is still sending.
    var settleSources: (() async -> Void)?
    /// A source linked on the Sources page is being pulled; the coach waits for it.
    private(set) var isPullingSources = false
    private var pullsSourcesAgain = false
    /// The guest athlete's token, before sign-up: the steps are written to it, the week for it.
    private var guestToken: String?
    /// Left before sign-up: the week to add once the account exists, and whether its page is done.
    private var keptWeek: OnboardingKeptWeek?
    private var weekDecided = false

    private let services: OnboardingServices
    private let tokenProvider: () async throws -> String
    private let stepMemory: OnboardingStepMemory?
    private let draftFile: OnboardingDraftFile?
    /// The account's own copy of the answers and of what was written, until the wizard is done.
    private let accountDraftFile: OnboardingDraftFile?

    /// A draft left on a step the account owes reopens on the last page before the sign-up.
    private static func lastBeforeAccount(_ kept: OnboardingStep, in path: [OnboardingStep]) -> OnboardingStep {
        guard guestSteps.contains(kept) || !path.contains(kept) else { return kept }
        return path.last { !guestSteps.contains($0) } ?? OnboardingStep.order[0]
    }
    private let onAccountNeeded: (() -> Void)?
    /// Leaves the pre-account wizard for the welcome screen (back on the first step).
    private let onExit: (() -> Void)?
    /// The steps left before sign-up whose write the account replays.
    private var answered: Set<OnboardingStep> = []
    /// Where a replayed wizard opens: the profile steps behind it are already written, so the
    /// athlete does not go back to them (a goal would be created twice).
    private var replayFloor: OnboardingStep?

    init(
        services: OnboardingServices,
        consentsOwed: Bool = false,
        currentConsents: V1PrivacyConsents? = nil,
        stepMemory: OnboardingStepMemory? = nil,
        firstName: String? = nil,
        hasAccount: Bool = true,
        draftFile: OnboardingDraftFile? = nil,
        accountDraftFile: OnboardingDraftFile? = nil,
        onAccountNeeded: (() -> Void)? = nil,
        onExit: (() -> Void)? = nil,
        tokenProvider: @escaping () async throws -> String
    ) {
        self.services = services
        self.tokenProvider = tokenProvider
        self.stepMemory = stepMemory
        self.hasAccount = hasAccount
        self.draftFile = draftFile
        self.accountDraftFile = accountDraftFile
        self.onAccountNeeded = onAccountNeeded
        self.onExit = onExit
        self.consentsOwed = consentsOwed
        hasAIConsent = currentConsents?.hasAIConsent ?? false
        consents.ai = currentConsents?.hasAIConsent ?? false
        identity.firstName = firstName ?? ""
        // Pre-account: no network read — open on the steps at once (no launch-mark flash).
        if !hasAccount {
            phase = .steps
            if let draft = draftFile?.load() {
                adopt(draft)
                reopenBeforeAccount(on: draft)
            }
        }
    }

    /// A draft reopened before sign-up: on its sources or its week when a guest holds the
    /// answers (a week not kept is written again), otherwise on the last page before the account.
    private func reopenBeforeAccount(on draft: OnboardingDraft) {
        if let token = draft.guestToken, Self.guestSteps.contains(draft.step) {
            guestToken = token
            adoptSent(from: draft)
            hasAIConsent = consents.ai
            step = draft.step
            if step == .firstWeek { startFirstWeek() }
        } else {
            step = Self.lastBeforeAccount(draft.step, in: path)
        }
    }

    /// What a draft says is already on the server, so nothing is created twice.
    private func adoptSent(from draft: OnboardingDraft) {
        createdGoalId = draft.createdGoalId
        sentIntention = draft.sentIntention
        writtenInjuries = draft.writtenInjuries ?? []
        writtenNoteIds = draft.writtenNoteIds ?? [:]
        sentHealthGrounds = draft.sentHealthGrounds ?? false
    }

    /// A source was just linked: its history is pulled now, so the week is written from it. A
    /// second source linked meanwhile gets a pull of its own once the first is back.
    func pullLinkedSources() {
        guard !isPullingSources else {
            pullsSourcesAgain = true
            return
        }
        isPullingSources = true
        Task { [weak self] in
            repeat {
                guard let self else { return }
                self.pullsSourcesAgain = false
                if let token = try? await self.token() {
                    _ = try? await self.services.sync.sync(token: token)
                }
            } while self?.pullsSourcesAgain == true
            self?.isPullingSources = false
        }
    }

    /// The coach reads what the pull brings, but never waits on a slow provider for long.
    func waitForSourcePull(upTo limit: Duration = .seconds(45)) async {
        let deadline = ContinuousClock.now + limit
        while isPullingSources, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    /// The account's token, or the guest's before sign-up.
    func token() async throws -> String {
        if hasAccount { return try await tokenProvider() }
        guard let guestToken else { throw SharpitAPIError.unauthorized }
        return guestToken
    }

    /// The page's title: the goal's detail names what was chosen.
    var title: String {
        step == .goalDetail && intention.kind == .metric ? String(localized: "Ton chiffre") : step.title
    }

    var intro: String { step.intro }

    var canContinueFromSports: Bool { PracticedSportCatalog.isPlannable(sports) }

    /// No race to aim at: the goal step offers a palier only.
    var isStrengthOnly: Bool { PracticedSportCatalog.isStrengthOnly(sports) }

    /// 0…1, for the header's dial.
    var progress: Double {
        guard let index = path.firstIndex(of: step), path.count > 1 else { return 0 }
        return Double(index) / Double(path.count - 1)
    }

    var position: Int { (path.firstIndex(of: step) ?? 0) + 1 }
    /// Previous step, or the welcome screen when the wizard can leave.
    var canGoBack: Bool {
        // Once the week is in the plan, its page is not come back from.
        if step == .firstWeek, addedFirstWeek { return false }
        if let replayFloor, step == replayFloor { return false }
        if previous != nil { return true }
        return onExit != nil
    }

    /// Back on this step leaves the wizard (signs out once an account exists) instead of
    /// going to a previous step — the header asks first.
    var backLeavesWizard: Bool { canGoBack && previous == nil }

    /// Whether the step's primary action can run now.
    var canAdvance: Bool {
        switch step {
        case .identity: identity.missingWho.isEmpty
        case .measures: identity.missingMeasures.isEmpty
        case .motivation, .account: true
        case .goal: chosenGoal != nil
        case .sports: canContinueFromSports
        case .practice: practiceIsAnswered
        case .goalDetail: intention.isValid
        case .privacy: consents.health
        case .firstWeek: firstWeek != .generating
        case .week: canContinueFromWeek
        case .equipment, .injuries, .sources: true
        }
    }

    private var next: OnboardingStep? {
        guard let index = path.firstIndex(of: step), index + 1 < path.count else { return nil }
        return path[index + 1]
    }

    private var previous: OnboardingStep? {
        guard let index = path.firstIndex(of: step), index > 0 else { return nil }
        return path[index - 1]
    }

    // MARK: - Loading

    /// Pre-fills the steps from the profile and reopens the step reached before a quit. A failed
    /// read still opens the wizard, empty: every step writes what it holds.
    #if DEBUG
    /// Opens the wizard on a step, for checking it by hand (`-SharpitOnboardingStep 4`).
    /// A page past the sports opens as for a runner who also rides and lifts, so the pages
    /// that read the sports have something to show; `goal` picks the detail page's kind.
    func showForDemo(_ step: OnboardingStep, goal: OnboardingIntentionKind? = nil) {
        if sports.isEmpty, step != .sports { sports = ["run", "bike", "strength"] }
        if let goal { intention.kind = goal }
        self.step = step
        phase = .steps
        if step == .firstWeek {
            hasAIConsent = true
            startFirstWeek()
        }
    }
    #endif

    func load() async {
        guard phase == .loading else { return }
        defer { phase = .steps }
        if let draft = draftFile?.load() {
            adopt(draft)
            if hasAccount {
                adoptGuestWork(from: draft)
                replay()
            } else {
                reopenBeforeAccount(on: draft)
            }
            return
        }
        guard hasAccount else { return }
        let kept = accountDraftFile?.load()
        if let kept {
            adopt(kept)
            adoptSent(from: kept)
            adoptKeptWeek(kept.keptWeek)
        }
        if let remembered = stepMemory?.step, path.contains(remembered) {
            step = remembered
            if remembered == .firstWeek { startFirstWeek() }
        }
        guard
            let token = try? await tokenProvider(),
            let profile = try? await services.profile.athleteProfile(token: token)
        else { return }
        // The answers kept on the phone are newer than the profile, and hold what it does not
        // (the goal, the zones still waiting for the consent).
        if kept == nil { adopt(profile) }
    }

    private func adopt(_ profile: V1AthleteProfile) {
        identity.sex = profile.sex
        identity.heightCm = profile.heightCm
        identity.birthDate = profile.birthDate
        if let practiced = profile.practicedSports?.sports {
            sports = PracticedSportCatalog.ordered(practiced)
        }
        if let declared = profile.trainingAvailability {
            availability = declared
        }
    }

    private func adopt(_ draft: OnboardingDraft) {
        let accountName = identity.firstName
        identity = draft.identity
        if identity.trimmedFirstName.isEmpty { identity.firstName = accountName }
        sports = draft.sports
        practice = draft.practice ?? [:]
        availability = draft.availability
        intention = draft.intention
        injuries = draft.injuries
        healthGrounds = draft.healthGrounds ?? []
        if let kept = draft.consents { consents = kept }
        answered = draft.answered
        if let week = draft.generatedWeek { show(week) }
    }

    /// What the guest athlete left for the account that took its profile: what is on the server
    /// already, and the week the athlete chose to keep.
    private func adoptGuestWork(from draft: OnboardingDraft) {
        // Only a claimed guest left anything on the server; the week and its choice hold either way.
        if draft.guestClaimed == true { adoptSent(from: draft) }
        weekDecided = draft.weekDecided ?? false
        adoptKeptWeek(draft.keptWeek)
    }

    /// A week kept from an earlier open stands as ready: the same answers never ask the coach twice.
    private func adoptKeptWeek(_ week: OnboardingKeptWeek?) {
        guard let week else { return }
        keptWeek = week
        show(week)
    }

    private func show(_ week: OnboardingKeptWeek) {
        hasAIConsent = true
        firstWeek = .ready(summary: week.summary, sessions: week.sessions)
        firstWeekSetAside = (week.setAside ?? []).map { ($0.session, $0.reason) }
        plannedFor = planInputs
    }

    /// The week on screen, while it still answers what is answered now.
    private var generatedWeek: OnboardingKeptWeek? {
        guard case .ready(let summary, let sessions) = firstWeek, plannedFor == planInputs else { return nil }
        return OnboardingKeptWeek(
            summary: summary, sessions: sessions,
            setAside: firstWeekSetAside.map { OnboardingSetAsideSession(session: $0.session, reason: $0.reason) }
        )
    }

    /// The account's first open after a draft: every answered step is written, in the path's
    /// order — what a claimed guest already holds is sent again unchanged, and nothing noted as
    /// created is created twice — and the wizard opens where it was left: the consents when never
    /// answered, the week when it is still to write or to add, the sources otherwise.
    private func replay() {
        for answeredStep in path where answered.contains(answeredStep) {
            write(answeredStep)
        }
        let consentsAnswered = answered.contains(.privacy) || !path.contains(.privacy)
        // Sign-up asked from the sources (a provider needs the account): back on them, the week
        // still to write. Otherwise the week's page, which was seen before the account.
        let weekSeen = weekDecided || firstWeek != .idle
        let first: OnboardingStep = !consentsAnswered ? .privacy : (weekSeen ? .firstWeek : .sources)
        replayFloor = first
        move(to: first)
        if keptWeek != nil {
            // « Garder ma semaine » was tapped before sign-up: it goes in without a second tap.
            Task { await self.addFirstWeekThenMoveOn() }
        } else if weekDecided {
            // « Plus tard » was tapped before sign-up: nothing is left to ask.
            Task { await self.finish() }
        } else {
            Task { await flushWrites() }
        }
    }

    private var currentDraft: OnboardingDraft {
        var draft = OnboardingDraft(
            step: step, answered: answered, identity: identity,
            sports: sports, availability: availability, intention: intention, injuries: injuries,
            healthGrounds: healthGrounds, consents: consents,
            // A goal still on its way is not noted as sent: reopened, the step sends it again.
            createdGoalId: createdGoalId, sentIntention: createdGoalId == nil ? nil : sentIntention,
            writtenInjuries: writtenInjuries,
            guestToken: guestToken, keptWeek: keptWeek, generatedWeek: generatedWeek, weekDecided: weekDecided ? true : nil
        )
        draft.practice = practice.isEmpty ? nil : practice
        draft.writtenNoteIds = writtenNoteIds.isEmpty ? nil : writtenNoteIds
        draft.sentHealthGrounds = sentHealthGrounds ? true : nil
        return draft
    }

    // MARK: - Editing

    func toggleSport(_ id: String) {
        var next = Set(sports)
        if next.contains(id) { next.remove(id) } else { next.insert(id) }
        sports = PracticedSportCatalog.ordered(next)
        if canContinueFromSports, error != nil { error = nil }
    }

    /// Adds a complete declaration, or replaces the one for the same zone.
    func saveInjury(_ injury: OnboardingInjuryDraft) {
        guard injury.isComplete else { return }
        if let index = injuries.firstIndex(where: { $0.id == injury.id }) {
            injuries[index] = injury
        } else {
            injuries.append(injury)
        }
    }

    func removeInjury(_ bodyPart: String) {
        injuries.removeAll { $0.bodyPart == bodyPart }
    }

    /// Adds a ground, or replaces the stage of the one with the same key.
    func saveHealthGround(_ ground: HealthGroundInput) {
        if let index = healthGrounds.firstIndex(where: { $0.key == ground.key }) {
            healthGrounds[index] = ground
        } else {
            healthGrounds.append(ground)
        }
    }

    func removeHealthGround(_ key: String) {
        healthGrounds.removeAll { $0.key == key }
    }

    /// The page's proposal the first time it is seen: three sessions, spread for recovery.
    /// A week already declared (the profile's, a draft's) is left as it is.
    func proposeWeekIfNeeded() {
        guard availability.targetSessionsPerWeek == nil else { return }
        setSessionsPerWeek(TrainingIntensity.steady.idealSessions)
        if availability.availableWeekdays.isEmpty {
            availability.availableWeekdays = V1TrainingAvailability.ordered(V1TrainingAvailability.spread(sessionsPerWeek))
        }
        weekIsProposal = true
    }

    /// 1…7. The intensity the server stores follows the count; the days are preferences of
    /// their own, so the count may pass them (two sessions a day) or stay under (the coach picks).
    func setSessionsPerWeek(_ count: Int) {
        let sessions = min(max(count, 1), 7)
        // Changed in place: the structured week the profile holds (hours, days' shapes, the
        // gym — SHARPIT ADR-152) is not the onboarding's to erase.
        availability.targetSessionsPerWeek = sessions
        availability.intensity = TrainingIntensity.matching(sessions: sessions)
        weekIsProposal = false
    }

    func toggleWeekday(_ day: Int) {
        var days = availability.availableWeekdays
        if days.contains(day) { days.removeAll { $0 == day } } else { days.append(day) }
        availability.availableWeekdays = V1TrainingAvailability.ordered(days)
        weekIsProposal = false
    }

    var sessionsPerWeek: Int { availability.targetSessionsPerWeek ?? 0 }

    /// The week is told once it has a count and at least one preferred day.
    var canContinueFromWeek: Bool {
        sessionsPerWeek > 0 && !availability.availableWeekdays.isEmpty
    }

    /// One tap on the goal page: the choice shows, and the page is left for what it needs.
    func chooseGoal(_ kind: OnboardingIntentionKind) {
        guard step == .goal, !isBusy else { return }
        intention.kind = kind
        chosenGoal = kind
    }

    // MARK: - Navigation

    func goBack() {
        guard !isBusy, canGoBack else { return }
        if let previous, step != replayFloor {
            move(to: previous)
            return
        }
        onExit?()
    }

    /// The step's primary action: saves what it holds, then moves on. `origin` is the step the
    /// tap was made on: a tap delivered again after the page already moved (a step with nothing
    /// to save moves at once) is dropped instead of skipping the next step.
    func advance(from origin: OnboardingStep? = nil) async {
        guard !isBusy, canAdvance, origin == nil || origin == step else { return }
        switch step {
        // Written once, with the height, from the page after.
        case .identity: moveNext()
        case .sports: leaveSports()
        case .practice: leavePractice()
        // No longer on the path (2026-12-20): a stored step on them moves on.
        case .motivation, .equipment: moveNext()
        case .week: leaveWeek()
        case .goal: leaveGoal()
        case .goalDetail: submitGoal()
        case .measures: leaveIdentity()
        case .account: moveNext()
        case .injuries: leaveInjuries()
        case .privacy: await leavePrivacy()
        case .sources: moveNext()
        case .firstWeek:
            if hasAccount { await addFirstWeekThenMoveOn() } else { leaveGuestWeek(keeping: true) }
        }
    }

    /// The step's Passer. The week still saves: skipping it declares it empty, and the coach then
    /// falls back to the days it observes.
    func skip(from origin: OnboardingStep? = nil) async {
        guard !isBusy, step.allowsSkip, origin == nil || origin == step else { return }
        switch step {
        case .week:
            // The page's own proposal is not an answer: skipped, the week stays undeclared.
            if weekIsProposal {
                availability.targetSessionsPerWeek = nil
                availability.intensity = nil
                availability.availableWeekdays = []
                weekIsProposal = false
            }
            leaveWeek()
        case .goal, .goalDetail:
            // Passer on either page leaves both: no goal is sent.
            answered.remove(.goal)
            if let after = path.drop(while: { $0 != step }).dropFirst().first(where: { $0 != .goalDetail }) {
                move(to: after)
            }
        case .injuries:
            injuries = []
            healthGrounds = []
            leaveInjuries()
        default: break
        }
    }

    /// Leaves the week's page without the generated week: it stays unplanned, the coach can
    /// plan it later.
    func finishWithoutFirstWeek() async {
        guard !isBusy, step == .firstWeek else { return }
        generation?.cancel()
        if hasAccount {
            keptWeek = nil
            weekDecided = true
            await finish()
        } else {
            leaveGuestWeek(keeping: false)
        }
    }

    /// The week's page before sign-up: what the athlete chose is noted, then the account is asked.
    private func leaveGuestWeek(keeping: Bool) {
        if keeping, case .ready(let summary, let sessions) = firstWeek {
            keptWeek = OnboardingKeptWeek(summary: summary, sessions: sessions)
        } else {
            keptWeek = nil
        }
        weekDecided = true
        requestAccount()
    }

    /// Back to an earlier page to correct it: the pages after it are walked again.
    func revise(_ step: OnboardingStep) {
        guard !isBusy, path.contains(step) else { return }
        move(to: step)
    }

    private func moveNext() {
        guard let next else { return }
        move(to: next)
    }

    /// Triggers account creation when an account-requiring action is taken.
    func requestAccount() {
        draftFile?.save(currentDraft)
        onAccountNeeded?()
    }

    /// Leaving a step: written at once with an account, noted for the replay before one.
    private func record(_ left: OnboardingStep) {
        if hasAccount { write(left) } else { answered.insert(left) }
    }

    private func leaveIdentity() {
        record(.identity)
        moveNext()
    }

    private func leaveSports() {
        record(.sports)
        if isStrengthOnly, intention.kind == .race { intention.kind = .metric }
        moveNext()
    }

    /// The endurance sports « Où tu en es » asks about: a triathlete answers all three.
    var practiceSports: [String] { OnboardingPractice.sports(for: sports) }

    var practiceIsAnswered: Bool {
        practiceSports.allSatisfy { practice[$0]?.isAnswered == true }
    }

    func setPractice(_ sport: String, _ change: (inout OnboardingPractice) -> Void) {
        var answer = practice[sport] ?? OnboardingPractice()
        change(&answer)
        practice[sport] = answer
    }

    /// The word the docked staircase answers; the page opens on the first one unanswered.
    var practiceFocus: PracticeFocus?

    /// Every word of the page, sport by sport, in reading order.
    private var practiceWords: [PracticeFocus] {
        practiceSports.flatMap { sport in PracticeField.allCases.map { PracticeFocus(sport: sport, field: $0) } }
    }

    private func isAnswered(_ word: PracticeFocus) -> Bool {
        practice[word.sport]?.isAnswered(word.field, sport: word.sport) == true
    }

    /// Opens the page on the first word left to answer, or the first word when all are.
    func focusFirstPracticeWord() {
        if let focus = practiceFocus, practiceWords.contains(focus) { return }
        practiceFocus = practiceWords.first { !isAnswered($0) } ?? practiceWords.first
    }

    /// Sets the focused word to a step of its staircase, as the finger crosses it.
    func pickPractice(_ index: Int) {
        guard let focus = practiceFocus else { return }
        setPractice(focus.sport) { $0.set(focus.field, index: index, sport: focus.sport) }
    }

    /// Once the finger lifts: on to the next word left to answer, reading on from this one; with
    /// none left, the word stays focused.
    func advancePracticeFocus() {
        guard let focus = practiceFocus, isAnswered(focus) else { return }
        let words = practiceWords
        guard let at = words.firstIndex(of: focus) else { return }
        let ahead = words[(at + 1)...] + words[..<at]
        if let next = ahead.first(where: { !isAnswered($0) }) { practiceFocus = next }
    }

    private func leavePractice() {
        record(.practice)
        moveNext()
    }

    private func leaveWeek() {
        record(.week)
        moveNext()
    }

    /// « Garder la forme » has nothing more to ask: the goal goes from here.
    private func leaveGoal() {
        if intention.kind == .habit { record(.goal) }
        moveNext()
    }

    private func submitGoal() {
        guard intention.goalInput != nil else { return }
        record(.goal)
        moveNext()
    }

    private func leaveInjuries() {
        record(.injuries)
        moveNext()
    }

    /// The write a profile step makes, from what the store holds now.
    private func write(_ left: OnboardingStep) {
        switch left {
        case .identity:
            let draft = identity
            enqueue(key: left, failure: String(localized: "Impossible d'enregistrer ton profil.")) { token in
                // The first name lives on the Clerk user: a guest has none, the account's replay sends it.
                if self.hasAccount { try await self.services.saveFirstName(draft.trimmedFirstName) }
                let patch = draft.profilePatch
                if !patch.fields.isEmpty {
                    _ = try await self.services.profile.patchAthleteProfile(patch, token: token)
                }
            }
        case .motivation, .equipment:
            // No longer asked (2026-12-20): a draft that answered them replays nothing for them.
            break
        case .sports:
            var patch = AthleteProfilePatch()
            patch.setPracticedSports(V1AthletePracticedSports(sports: sports))
            enqueue(key: left, patch, failure: String(localized: "Impossible d'enregistrer tes sports."))
        case .practice:
            // Only the sports still practised: one dropped on the Sports page is not sent.
            var patch = AthleteProfilePatch()
            patch.setTrainingBackground(practice.filter { practiceSports.contains($0.key) })
            enqueue(key: left, patch, failure: String(localized: "Impossible d'enregistrer ton niveau."))
        case .week:
            var patch = AthleteProfilePatch()
            patch.setTrainingAvailability(availability)
            enqueue(key: left, patch, failure: String(localized: "Impossible d'enregistrer ta semaine."))
        case .goal:
            // Back then forward used to create the goal again each time. Sent once; changed, the
            // earlier one is removed first, so the first week never aims at a goal left behind.
            guard intention != sentIntention else { return }
            sentIntention = intention
            let input = intention.goalInput
            enqueue(key: left, failure: String(localized: "Impossible de créer l'objectif.")) { token in
                if let earlier = self.createdGoalId {
                    try await self.services.goals.deleteGoal(id: earlier, token: token)
                    self.createdGoalId = nil
                }
                guard let input else { return }
                let goal = try await self.services.goals.createGoal(input, token: token)
                self.createdGoalId = goal.id
            }
        case .injuries:
            let declared = injuries
            let grounds = healthGrounds
            // Health data: with the consents still owed they stay on the phone, and the privacy
            // step writes them once accepted, before the first week is planned.
            if path.contains(.privacy) {
                break
            } else if !declared.isEmpty || !grounds.isEmpty || identity.weightKg != nil || !writtenInjuries.isEmpty || sentHealthGrounds {
                enqueue(failure: String(localized: "Impossible d'enregistrer tes blessures.")) { token in
                    try await self.write(declared, token: token)
                    try await self.write(grounds, token: token)
                    try await self.writeWeight(token: token)
                }
            }
        case .privacy:
            // The consents go first in the queue, then the health data they allow; the first
            // week waits for both (`startFirstWeek` flushes the queue).
            let waiting = injuries
            let waitingGrounds = healthGrounds
            let update = PrivacyConsentUpdate.wall(ai: consents.ai)
            if let onDevice = consents.onDeviceSuggestions { OnDeviceSuggestionsPreference.save(onDevice) }
            enqueue(failure: String(localized: "Impossible d'enregistrer tes choix de confidentialité.")) { token in
                _ = try await self.services.consents.updateConsents(update, token: token)
                try await self.write(waiting, token: token)
                try await self.write(waitingGrounds, token: token)
                try await self.writeWeight(token: token)
            }
            hasAIConsent = consents.ai
        case .goalDetail, .measures, .account, .sources, .firstWeek:
            break
        }
    }

    private func write(_ declared: [OnboardingInjuryDraft], token: String) async throws {
        // Corrected or removed since it was sent: a 10/10 left behind would still stop the week.
        for old in writtenInjuries where !declared.contains(old) {
            if let id = writtenNoteIds[old.bodyPart] { try await services.physicalNotes.withdrawNote(id: id, token: token) }
            writtenNoteIds[old.bodyPart] = nil
            writtenInjuries.removeAll { $0 == old }
        }
        for injury in declared where !writtenInjuries.contains(injury) {
            writtenNoteIds[injury.bodyPart] = try await services.physicalNotes.recordNote(injury.note(), token: token)
            writtenInjuries.append(injury)
        }
    }

    private func write(_ grounds: [HealthGroundInput], token: String) async throws {
        guard !grounds.isEmpty || sentHealthGrounds else { return }
        try await services.healthGrounds.replaceHealthGrounds(grounds, token: token)
        sentHealthGrounds = !grounds.isEmpty
    }

    /// The weight typed on « Tes mesures », as today's: health data, so it follows the consent.
    private func writeWeight(token: String) async throws {
        guard let weight = identity.weightKg, weight != writtenWeightKg else { return }
        try await services.bodyWeight.saveWeight(kilograms: Double(weight), on: .now, token: token)
        writtenWeightKg = weight
    }

    /// Shaken during the wizard and confirmed: every answer kept on this iPhone is erased — the
    /// drafts, the step reached, the week being written — and the wizard is left for the welcome.
    /// What an account already sent stays noted as sent, so answering again creates no second goal.
    func resetJourney() {
        generation?.cancel()
        let accountName = hasAccount ? identity.firstName : ""
        adopt(OnboardingDraft())
        identity.firstName = accountName
        if !hasAccount { consents = OnboardingConsents() }
        chosenGoal = nil
        weekIsProposal = false
        firstWeek = .idle
        firstWeekDrafts = []
        firstWeekSetAside = []
        error = nil
        replayFloor = nil
        isMovingForward = false
        // A guest left behind is erased by the server after two days.
        guestToken = nil
        keptWeek = nil
        weekDecided = false
        plannedFor = nil
        SharpitMotion.run { step = path[0] }
        stepMemory?.step = nil
        draftFile?.clear()
        accountDraftFile?.clear()
        saveAccountDraft()
        // Out of the wizard, back to the welcome (the athlete's call, 2026-12-14): with an
        // account that is a sign-out, as Back on the first page is.
        onExit?()
    }

    /// The consents are recorded like any step. With an account the week's page follows and the
    /// coach starts writing; before one, a guest athlete is opened for that (`openGuestWeek`).
    private func leavePrivacy() async {
        // The button says it accepts the two documents (`OnboardingPrivacyStep`).
        consents.terms = true
        consents.privacy = true
        record(.privacy)
        if hasAccount { moveNext() } else { await openGuestWeek() }
    }

    /// Before sign-up: a guest athlete is opened, every answer is written to it — the consents
    /// first, on record before anything reads them — and the sources' page opens. Without the AI
    /// consent the guest still holds the sources; the week's page then says no week is written.
    /// The account is asked first only when the server refuses a guest (its limit). A guest that could not be reached — no network, a server error — is
    /// said and the page stays: the athlete was sent to sign-up for a dropped request, which read
    /// as the journey being broken (the athlete's remark, 2026-12-14).
    private func openGuestWeek() async {
        isBusy = true
        error = nil
        defer { isBusy = false }
        if guestToken == nil {
            // A new guest holds nothing: what an earlier one was sent is not noted as sent.
            forgetGuest()
            do {
                guestToken = try await services.guest.openGuest()
            } catch SharpitAPIError.rateLimited {
                requestAccount()
                return
            } catch {
                self.error = message(for: error, failure: String(localized: "Ton profil n'a pas pu être préparé. Réessaie."))
                return
            }
        }
        for answeredStep in path where answered.contains(answeredStep) {
            write(answeredStep)
        }
        // A write the guest refused would be refused to the account too: it is said on the page,
        // and the button sends it again.
        guard await flushWrites() else { return }
        move(to: .sources)
    }

    /// The guest could not be written to: what was noted as sent is not kept, the account's
    /// replay sends everything.
    private func forgetGuest() {
        guestToken = nil
        createdGoalId = nil
        sentIntention = nil
        writtenInjuries = []
        writtenNoteIds = [:]
        sentHealthGrounds = false
        writtenWeightKg = nil
        failedWrites = []
        landed = [:]
        error = nil
    }

    // MARK: - Background writes

    /// A write a step queued, kept to be tried again when it failed.
    private struct QueuedWrite {
        /// The step it writes, when a later write of the same step replaces it whole.
        var key: OnboardingStep?
        var order = 0
        let failure: String
        let work: (String) async throws -> Void
    }
    private var writeCount = 0
    /// The newest write that landed, per step: an older one that failed is not tried again over it.
    private var landed: [OnboardingStep: Int] = [:]

    /// Writes run behind the athlete, in the order the steps were left: a step moves on at
    /// once instead of waiting on the network.
    private var writeQueue: Task<Void, Never>?
    private var failedWrites: [QueuedWrite] = []

    private func enqueue(key: OnboardingStep, _ patch: AthleteProfilePatch, failure: String) {
        enqueue(key: key, failure: failure) { token in
            _ = try await self.services.profile.patchAthleteProfile(patch, token: token)
        }
    }

    private func enqueue(key: OnboardingStep? = nil, failure: String, _ work: @escaping (String) async throws -> Void) {
        writeCount += 1
        let write = QueuedWrite(key: key, order: writeCount, failure: failure, work: work)
        let previous = writeQueue
        writeQueue = Task { [weak self] in
            await previous?.value
            await self?.run(write)
        }
    }

    private func run(_ write: QueuedWrite) async {
        // A newer answer for the same step is already in: sending this one now would put the
        // old value back over it.
        if let key = write.key, let newest = landed[key], newest > write.order { return }
        do {
            try await write.work(try await token())
            if let key = write.key { landed[key] = max(landed[key] ?? 0, write.order) }
            saveAccountDraft()
        } catch {
            failedWrites.append(write)
            self.error = message(for: error, failure: String(localized: "\(write.failure) On réessaie avant de continuer."))
        }
    }

    /// One flush at a time: a second caller (the replay's, then the first week's) waits for the
    /// one under way, which otherwise read an emptied list mid-retry as « everything saved ».
    private var flushing: Task<Bool, Never>?

    /// Waits for every queued write and tries the failed ones once more — before anything
    /// depends on them. True when everything the athlete answered is saved.
    @discardableResult
    func flushWrites() async -> Bool {
        if let flushing { return await flushing.value }
        let flush = Task { await self.drainWrites() }
        flushing = flush
        let saved = await flush.value
        flushing = nil
        return saved
    }

    private func drainWrites() async -> Bool {
        await writeQueue?.value
        guard !failedWrites.isEmpty else {
            // Everything answered before sign-up is on the server now.
            if hasAccount { draftFile?.clear() }
            return true
        }
        let retrying = failedWrites
        failedWrites = []
        for write in retrying {
            await run(write)
        }
        if failedWrites.isEmpty { error = nil }
        return failedWrites.isEmpty
    }

    // MARK: - First week

    /// Everything the coach reads to write the week. The week is kept while these stay the same.
    private struct PlanInputs: Equatable {
        let identity: OnboardingIdentityDraft
        let sports: [String]
        let practice: [String: OnboardingPractice]
        let availability: V1TrainingAvailability
        let intention: OnboardingIntentionDraft
        let injuries: [OnboardingInjuryDraft]
        let healthGrounds: [HealthGroundInput]
        let hasAIConsent: Bool
    }

    private var planInputs: PlanInputs {
        PlanInputs(
            identity: identity, sports: sports, practice: practice,
            availability: availability, intention: intention,
            injuries: injuries, healthGrounds: healthGrounds, hasAIConsent: hasAIConsent
        )
    }

    /// The inputs of the week now held (generating, ready, failed or unavailable).
    private var plannedFor: PlanInputs?

    /// Once per set of answers, and only with the AI consent: the plan generator is an AI route.
    /// Coming back to this point with the same answers keeps the week; a changed answer drops it.
    func startFirstWeek() {
        let inputs = planInputs
        if let plannedFor, plannedFor != inputs, !addedFirstWeek {
            generation?.cancel()
            firstWeek = .idle
            firstWeekDrafts = []
            firstWeekSetAside = []
        }
        guard firstWeek == .idle || isRetryable else { return }
        plannedFor = inputs
        guard hasAIConsent else {
            firstWeek = .unavailable
            return
        }
        firstWeek = .generating
        firstWeekStartedAt = .now
        firstWeekDrafts = []
        generation = Task { [weak self] in
            guard let self else { return }
            // Apple Santé switched on a page ago is still sending: the coach reads it once in.
            await self.settleSources?()
            await self.waitForSourcePull()
            guard !Task.isCancelled else { return }
            // The consents, the goal and the injuries must be in before the coach reads them.
            guard await self.flushWrites() else {
                self.firstWeek = .failed(self.error ?? String(localized: "Tes réponses ne sont pas encore enregistrées. Réessaie."))
                return
            }
            let goalId = self.createdGoalId
            do {
                let token = try await self.token()
                let plan = try await self.services.plan.generateWeek(
                    days: 7,
                    goalId: goalId,
                    focus: nil,
                    startDate: Calendar.current.date(byAdding: .day, value: 1, to: .now),
                    token: token
                ) { [weak self] drafts in
                    Task { @MainActor in self?.noteDrafts(drafts) }
                }
                guard !Task.isCancelled else { return }
                let kept = plan.sessions.indices.filter { plan.insertableIndices.contains($0) }
                self.firstWeekSetAside = plan.sessions.indices
                    .filter { !plan.insertableIndices.contains($0) }
                    .map { (plan.sessions[$0], plan.verdict(at: $0)?.reason) }
                self.firstWeek = kept.isEmpty
                    ? .failed(String(localized: "Le coach n'a proposé aucune séance que tu puisses faire en sécurité. Tu pourras lui demander ta semaine depuis le Plan."))
                    : .ready(summary: plan.summary, sessions: kept.map { plan.sessions[$0] })
                // Written down at once: the app may be quit before the page is left.
                if !self.hasAccount { self.draftFile?.save(self.currentDraft) }
                self.saveAccountDraft()
            } catch is CancellationError {
            } catch {
                // A generation dropped for changed answers must not overwrite the one that replaced it.
                guard !Task.isCancelled else { return }
                self.firstWeek = .failed((error as? CoachPlanError)?.errorDescription
                    ?? SharpitErrorGuidance.message(for: error, subject: String(localized: "Ta première semaine")))
            }
        }
    }

    private var isRetryable: Bool {
        if case .failed = firstWeek { return true }
        return false
    }

    private func noteDrafts(_ drafts: [V1GeneratedSession]) {
        guard firstWeek == .generating else { return }
        firstWeekDrafts = drafts
    }

    /// Puts the week in the plan, then moves on to the sources. Pro refusal keeps the preview
    /// and asks for SharpIt Pro (SHARPIT ADR-097); the athlete can still leave without the week.
    private func addFirstWeekThenMoveOn() async {
        guard case .ready(_, let sessions) = firstWeek, !addedFirstWeek else {
            await finish()
            return
        }
        isBusy = true
        error = nil
        defer { isBusy = false }
        // The goal the week aims at must be on the account before the week is.
        await flushWrites()
        do {
            let token = try await token()
            try await services.plan.insertWeek(sessions, goalId: createdGoalId, token: token)
            addedFirstWeek = true
            firstWeekNeedsPro = false
            keptWeek = nil
            weekDecided = true
            isBusy = false
            await finish()
        } catch SharpitAPIError.proRequired {
            firstWeekNeedsPro = true
        } catch {
            self.error = message(
                for: error,
                failure: String(localized: "Impossible d'ajouter ta semaine au plan. Réessaie.")
            )
        }
    }

    /// Set once a finish was held by a write that still fails: the next tap lets the athlete in.
    private var finishWasHeld = false

    private func finish() async {
        isBusy = true
        let saved = await flushWrites()
        isBusy = false
        if !saved {
            // First time: the error line says it and the athlete may retry. A second tap never
            // keeps them out (a refused write gets the same answer each time): what did not
            // save is said once more, to be set again in Paramètres.
            guard finishWasHeld else {
                finishWasHeld = true
                error = String(localized: "Une réponse n'a pas pu être enregistrée. Touche encore pour continuer sans elle.")
                return
            }
        }
        let unsaved = !saved
        await perform(failure: String(localized: "Impossible de terminer l'onboarding. Réessaie.")) { token in
            try await self.services.onboarding.completeOnboarding(token: token)
        } onSuccess: {
            self.stepMemory?.step = nil
            self.accountDraftFile?.clear()
            self.phase = .bootstrap
            if unsaved {
                SharpitWriteFailures.shared.report(String(localized: "Une réponse de l'onboarding n'a pas été enregistrée : retrouve-la dans Paramètres."))
            }
        }
    }

    private func saveAccountDraft() {
        if hasAccount { accountDraftFile?.save(currentDraft) }
    }

    // MARK: - Writes

    private func move(to target: OnboardingStep) {
        guard hasAccount || guestToken != nil || !Self.guestSteps.contains(target) else {
            draftFile?.save(currentDraft)
            onAccountNeeded?()
            return
        }
        error = nil
        // The goal page opens with nothing chosen, coming back to it included.
        if target == .goal { chosenGoal = nil }
        // The coach writes while the page is read; the same answers never ask twice.
        if target == .firstWeek { startFirstWeek() }
        let forward = (path.firstIndex(of: target) ?? 0) > (path.firstIndex(of: step) ?? 0)
        isMovingForward = forward
        SharpitMotion.run {
            step = target
        }
        stepMemory?.step = target
        if !hasAccount { draftFile?.save(currentDraft) }
        saveAccountDraft()
    }

    private func perform(
        failure: String,
        _ work: (String) async throws -> Void,
        onSuccess: () -> Void
    ) async {
        isBusy = true
        error = nil
        defer { isBusy = false }
        do {
            let token = try await token()
            try await work(token)
            onSuccess()
        } catch {
            self.error = message(for: error, failure: failure)
        }
    }

    private func message(for error: Error, failure: String) -> String {
        switch error as? SharpitAPIError {
        case .unauthorized: String(localized: "Session expirée. Reconnecte-toi.")
        case .transport: SharpitErrorGuidance.offline
        default: failure
        }
    }
}

/// What the wizard talks to, in one place so the gate, the demo and the tests hand it over
/// together.
struct OnboardingServices {
    let profile: any AthleteProfileServing
    let goals: any GoalServing
    let onboarding: any OnboardingServing
    let consents: any PrivacyConsentServing
    let plan: any CoachPlanServing
    let physicalNotes: any PhysicalNoteCreating
    var healthGrounds: any HealthGroundWriting = HealthGroundClient()
    var bodyWeight: any BodyWeightWriting = BodyWeightClient()
    var guest: any OnboardingGuestServing = OnboardingGuestClient()
    var sync: any SyncServing = SharpitClient()
    /// The first name lives on the Clerk account, not the profile.
    let saveFirstName: @Sendable (String) async throws -> Void
}

/// The consents the privacy step asks for: the two documents and health, required together
/// (the server refuses one without the others); AI optional.
nonisolated struct OnboardingConsents: Equatable, Codable, Sendable {
    var terms = false
    var privacy = false
    var health = false
    var ai = false
    /// Apple Intelligence's note suggestions, on this iPhone only (`docs/adr/0054`); nil when the
    /// iPhone cannot run the model, so the line is not shown and nothing is recorded.
    var onDeviceSuggestions: Bool?

    var requiredAccepted: Bool { terms && privacy && health }

    /// The page's « Tout accepter »: every box, the optional ones included, since the first
    /// week needs the AI one.
    mutating func acceptAll() {
        terms = true
        privacy = true
        health = true
        ai = true
        if onDeviceSuggestions != nil { onDeviceSuggestions = true }
    }
}

/// Where the wizard was, per athlete, so a relaunch reopens the same step.
final class OnboardingStepMemory {
    private let defaults: UserDefaults
    private let key: String

    init(userId: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        key = "sharpit.onboarding.step.\(userId)"
    }

    var step: OnboardingStep? {
        get { defaults.object(forKey: key) == nil ? nil : OnboardingStep(rawValue: defaults.integer(forKey: key)) }
        set {
            if let newValue { defaults.set(newValue.rawValue, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
    }
}
