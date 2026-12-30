import Observation
import SwiftUI

/// The conditions declared, read once and written back whole: each change is shown at once, sent in its turn,
/// and taken back when it could not be.
@MainActor
@Observable
final class SteelHealthStore {
    enum Phase: Equatable { case reading, read, failed(String) }

    private(set) var phase: Phase = .reading
    private(set) var grounds: [HealthGroundInput] = []

    private let client: any HealthGroundServing
    private let tokenProvider: () async throws -> String
    private var writing: Task<Void, Never>?

    init(client: any HealthGroundServing = HealthGroundClient(), tokenProvider: @escaping () async throws -> String) {
        (self.client, self.tokenProvider) = (client, tokenProvider)
    }

    func load() async {
        do {
            grounds = try await client.healthGrounds(token: try await tokenProvider())
            phase = .read
        } catch is CancellationError {
        } catch {
            if phase != .read { phase = .failed(SharpitErrorGuidance.message(for: error, subject: String(localized: "Ta santé"))) }
        }
    }

    func save(_ ground: HealthGroundInput) {
        var next = grounds
        if let index = next.firstIndex(where: { $0.key == ground.key }) { next[index] = ground } else { next.append(ground) }
        write(next)
    }

    func remove(_ key: String) { write(grounds.filter { $0.key != key }) }

    /// Nothing is written over a list that was never read.
    private func write(_ next: [HealthGroundInput]) {
        guard phase == .read, next != grounds || next.contains(where: { $0.renewed == true }) else { return }
        let before = grounds, sent = next
        grounds = sent
        let earlier = writing
        writing = Task {
            await earlier?.value
            do {
                try await SharpitRetry.run { try await client.replaceHealthGrounds(sent, token: try await tokenProvider()) }
                // Said once: the next change to another condition does not answer for this one.
                if grounds == sent { grounds = sent.map { HealthGroundInput(key: $0.key, stage: $0.stage, details: $0.details) } }
            } catch {
                if grounds == sent { grounds = before }
                SharpitWriteFailures.shared.report(String(localized: "Ta santé n’a pas pu être enregistrée. Réessaie dans un instant."))
            }
        }
    }

    func settle() async { await writing?.value }
}

/// « Ta santé »: what the athlete declared, corrected at any time.
struct SteelHealthPage: View {
    let sex: AthleteSex?
    @State private var store: SteelHealthStore

    init(sex: AthleteSex?, store: SteelHealthStore) {
        self.sex = sex
        _store = State(initialValue: store)
    }

    var body: some View {
        SteelLeaf(small: String(localized: "Ta santé")) {
            switch store.phase {
            case .reading: SteelSentence(String(localized: "Je lis ta santé"), size: 26).padding(.top, SharpitSpacing.xs)
            case .failed(let message):
                SteelSentence(String(localized: "Je n’arrive pas à la lire."), size: 26).padding(.top, SharpitSpacing.xs)
                Text(message).font(SteelType.label).foregroundStyle(SharpitColor.slate).padding(.top, SharpitSpacing.sm)
                SteelSoftButton(String(localized: "Réessayer"), symbol: "arrow.clockwise") { Task { await store.load() } }.padding(.top, SharpitSpacing.md)
            case .read:
                SteelSentence(store.grounds.isEmpty ? String(localized: "Rien de déclaré.") : String(localized: "Ton plan en tient compte."), size: 26).padding(.top, SharpitSpacing.xs)
                SteelHealthGrounds(grounds: store.grounds, sex: sex, save: store.save, remove: store.remove).padding(.top, SharpitSpacing.md)
                if store.grounds.contains(where: { ["cardiovascular", "pregnancy"].contains($0.key) }) {
                    Text("Un médecin t’a vu après un signe d’alerte ? Touche ta réponse de nouveau : les séances reprennent.")
                        .font(SteelType.note).foregroundStyle(SharpitColor.slate).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.lg)
                }
                Text(PrivacyCopy.healthDisclaimer).font(SteelType.note).foregroundStyle(SharpitColor.slate).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, SharpitSpacing.lg)
            }
        }
        .task { await store.load() }
    }
}
