#if DEBUG
import Foundation
import SwiftUI

/// The first-login wizard on in-memory services, for building and checking it by hand in the
/// simulator without an account or a server. Debug builds only: launched with the
/// `-SharpitOnboardingDemo` argument (`SharpitApp`).
enum OnboardingDemo {
    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-SharpitOnboardingDemo")
    }
}

struct OnboardingDemoHost: View {
    @State private var finished = false
    // Held, not built in `body`: a redraw handed the view a fresh store stuck on loading.
    @State private var store = OnboardingDemoHost.store()

    /// The wizard's store on made-up services, for either design.
    static func store() -> OnboardingStore {
        OnboardingStore(
            services: OnboardingServices(
                profile: DemoProfileClient(),
                goals: DemoGoalClient(),
                onboarding: DemoOnboardingClient(),
                consents: DemoConsentClient(),
                plan: DemoPlanClient(),
                physicalNotes: DemoPhysicalNoteClient(),
                healthGrounds: DemoHealthGroundClient(),
                bodyWeight: DemoBodyWeightClient(),
                guest: DemoGuestClient(),
                sync: DemoSyncClient(),
                saveFirstName: { _ in await demoLatency() }
            ),
            consentsOwed: true,
            firstName: String(localized: "Zoé"),
            // `-SharpitOnboardingGuest YES` walks the pages as before sign-up, on a guest athlete.
            hasAccount: !UserDefaults.standard.bool(forKey: "SharpitOnboardingGuest"),
            tokenProvider: { "demo" }
        )
    }

    var body: some View {
        if finished {
            ContentUnavailableView(
                String(localized: "Onboarding terminé"),
                systemImage: "checkmark.circle",
                description: Text("Relance l'app pour le refaire.")
            )
        } else {
            OnboardingView(
                store: store,
                appleHealth: AppleHealthSource(reader: HealthKitReader(), client: SharpitClient()),
                tokenProvider: { "demo" }
            ) {
                finished = true
            }
            .onAppear {
                // `-SharpitOnboardingStep 4` opens on that step (the launch argument is a default).
                let asked = UserDefaults.standard.object(forKey: "SharpitOnboardingStep") as? Int ?? Int(UserDefaults.standard.string(forKey: "SharpitOnboardingStep") ?? "")
                // `-SharpitOnboardingGoal metric` opens the goal's detail on the figure.
                let goal = UserDefaults.standard.string(forKey: "SharpitOnboardingGoal").flatMap(OnboardingIntentionKind.init(rawValue:))
                if let step = asked.flatMap(OnboardingStep.init(rawValue:)) { store.showForDemo(step, goal: goal) }
            }
        }
    }
}

/// A beat of network, so busy states show as they do for real.
private func demoLatency() async {
    try? await Task.sleep(for: .milliseconds(600))
}

private struct DemoGuestClient: OnboardingGuestServing {
    func openGuest() async throws -> String {
        await demoLatency()
        return "demo"
    }

    func claim(guestToken: String, token: String) async throws -> GuestClaim { .claimed }
}

private struct DemoHealthGroundClient: HealthGroundWriting {
    func replaceHealthGrounds(_ grounds: [HealthGroundInput], token: String) async throws {
        await demoLatency()
    }
}

private struct DemoBodyWeightClient: BodyWeightWriting {
    func saveWeight(kilograms: Double, on day: Date, token: String) async throws {
        await demoLatency()
    }
}

private struct DemoProfileClient: AthleteProfileServing {
    func athleteProfile(token: String) async throws -> V1AthleteProfile {
        await demoLatency()
        return try JSONDecoder().decode(V1AthleteProfile.self, from: Data("{}".utf8))
    }

    func patchAthleteProfile(_ patch: AthleteProfilePatch, token: String) async throws -> V1AthleteProfile {
        await demoLatency()
        return try JSONDecoder().decode(V1AthleteProfile.self, from: Data("{}".utf8))
    }

    func thresholdHistory(token: String) async throws -> [V1ThresholdSnapshot] { [] }
}

private struct DemoGoalClient: GoalServing {
    func goals(token: String) async throws -> [V1Goal] { [] }

    func createGoal(_ input: CreateGoalInput, token: String) async throws -> V1Goal {
        await demoLatency()
        return V1Goal(title: input.title, kind: input.kind)
    }

    func toggleAchieved(id: String, achieved: Bool, token: String) async throws -> V1Goal {
        V1Goal(id: id, title: "", kind: .race)
    }

    func deleteGoal(id: String, token: String) async throws {}
}

private struct DemoOnboardingClient: OnboardingServing {
    func completeOnboarding(token: String) async throws {
        await demoLatency()
    }
}

private struct DemoConsentClient: PrivacyConsentServing {
    func consents(token: String) async throws -> V1PrivacyConsents {
        V1PrivacyConsents(currentPrivacyVersion: "demo")
    }

    func updateConsents(_ update: PrivacyConsentUpdate, token: String) async throws -> V1PrivacyConsents {
        await demoLatency()
        return V1PrivacyConsents(currentPrivacyVersion: "demo")
    }
}

/// Writes four sessions across the coming week, one every second, as the server streams them.
private struct DemoPlanClient: CoachPlanServing {
    func generateWeek(
        days: Int,
        goalId: String?,
        focus: String?,
        startDate: Date?,
        token: String,
        onDraft: @escaping @Sendable ([V1GeneratedSession]) -> Void
    ) async throws -> V1GeneratedPlan {
        let day = { (offset: Int) in TrainingDayId.today(now: Calendar.current.date(byAdding: .day, value: offset, to: .now)!) }
        let sessions = [
            V1GeneratedSession(date: day(1), type: .run, intensity: "ENDURANCE", title: String(localized: "Footing en endurance"), description: "", durationMin: 45, load: 40),
            V1GeneratedSession(
                date: day(3), type: .run, intensity: "THRESHOLD", title: String(localized: "Seuil 3 × 8 min"),
                description: String(localized: "3 × 8 min au seuil, 2 min de trot entre les blocs."), durationMin: 55, load: 62,
                rationale: String(localized: "Ta forme le permet : une séance clé cette semaine, sur terrain plat pour ménager le genou."),
                breakdown: V1PlannedSessionBreakdown(steps: [
                    V1PlannedSessionStep(key: "0-0", label: String(localized: "Échauffement"), detail: String(localized: "15 min"), target: "5:20–5:50 /km", group: "0", kind: "warmup", seconds: 900),
                    V1PlannedSessionStep(key: "1-0", label: String(localized: "Bloc"), detail: String(localized: "8 min"), target: "4:02–4:10 /km", group: "1", repeatCount: 3, kind: "interval", seconds: 480),
                    V1PlannedSessionStep(key: "1-1", label: String(localized: "Récup"), detail: String(localized: "2 min"), target: nil, group: "1", repeatCount: 3, kind: "recovery", seconds: 120),
                    V1PlannedSessionStep(key: "2-0", label: String(localized: "Retour au calme"), detail: String(localized: "10 min"), target: "5:30–6:00 /km", group: "2", kind: "cooldown", seconds: 600),
                ]),
                isKey: true
            ),
            V1GeneratedSession(date: day(4), type: .strength, intensity: "MODERATE", title: String(localized: "Renforcement tronc et hanches"), description: "", durationMin: 30, load: 20),
            V1GeneratedSession(date: day(6), type: .run, intensity: "ENDURANCE", title: String(localized: "Sortie longue"), description: "", durationMin: 80, load: 70),
        ]
        try await Task.sleep(for: .seconds(2))
        for count in 1...sessions.count {
            onDraft(Array(sessions.prefix(count)))
            try await Task.sleep(for: .seconds(1))
        }
        return V1GeneratedPlan(summary: String(localized: "Une semaine d'installation : du volume facile, une séance de qualité."), sessions: sessions)
    }


    func insertWeek(_ sessions: [V1GeneratedSession], goalId: String?, token: String) async throws {
        await demoLatency()
    }
}

private struct DemoPhysicalNoteClient: PhysicalNoteCreating {
    func createNote(_ input: CreatePhysicalNoteInput, token: String) async throws {}
}
#endif

/// The demo links no source: a pull brings nothing back.
private struct DemoSyncClient: SyncServing {
    func syncStatus(token: String) async throws -> V1SyncStatus { V1SyncStatus(lastSyncAt: nil, providers: []) }
    func sync(token: String) async throws -> V1SyncStatus { V1SyncStatus(lastSyncAt: nil, providers: []) }
}
