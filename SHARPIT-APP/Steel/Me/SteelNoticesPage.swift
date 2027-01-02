import SwiftUI
import UIKit

/// When SharpIt speaks first: an hour in a sentence, then what is worth a word.
struct SteelNoticesPage: View {
    let store: SteelMeStore

    @State private var isAskingHour = false
    @State private var coachReply = CoachReplyLiveActivityPreference.isEnabled
    @State private var strength = GuidedStrengthRestLiveActivityPreference.isEnabled
    @State private var sensor = GuidedHeartRatePreference.isEnabled
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let notices = store.notices
        SteelLeaf(small: String(localized: "Je te préviens")) {
            sentence(notices).padding(.top, SharpitSpacing.xs)
            Toggle(isOn: Binding(get: { store.isNotified }, set: turn)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Sur cet appareil").font(SteelType.font(16, weight: .medium)).tracking(-0.4)
                    if store.permission == .denied { Text("Refusé dans les réglages d’iOS : touche pour les ouvrir.").font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.steel).frame(minHeight: 58).padding(.top, SharpitSpacing.md)
            Group {
                part(String(localized: "Ta journée"), [
                    .init("morningVerdict", String(localized: "Ce que tu fais aujourd’hui"), "sun.horizon.fill", .gold, notices.morningVerdict),
                    .init("targetStrain", String(localized: "Tu as assez fait"), "target", .copper, notices.targetStrain),
                    .init("syncAlerts", String(localized: "Une source s’arrête"), "link", .azure, notices.syncAlerts),
                ])
                part(String(localized: "Tes séances"), [
                    .init("sessionReminder", String(localized: "Une heure avant"), "figure.run", .copper, notices.sessionReminder, .session),
                    .init("sessionDone", String(localized: "Séance reçue"), "checkmark.seal.fill", .moss, notices.sessionDone),
                    .init("missedSession", String(localized: "Séance manquée"), "arrow.uturn.forward", .plum, notices.missedSession),
                    .init("weeklyReview", String(localized: "Bilan du dimanche"), "chart.bar.fill", .indigo, notices.weeklyReview),
                    .init("thresholdProposal", String(localized: "Un seuil a bougé"), "gauge.with.needle", .rose, notices.thresholdProposal),
                ])
                part(String(localized: "Ton corps"), [.init("windDown", String(localized: "L’heure de dormir, veille de séance"), "moon.fill", .indigo, notices.windDown, .night)] + (store.features.isOn(.journal) ? [
                    .init("hydrationReminder", String(localized: "Boire, à 10 h"), "drop.fill", .azure, notices.hydrationReminder, .journal),
                    .init("caffeineReminder", String(localized: "Dernier café, à 16 h"), "cup.and.saucer.fill", .copper, notices.caffeineReminder, .journal),
                ] : []))
            }
            .disabled(!store.isRead)
            .opacity(store.isNotified ? 1 : 0.5)
            SteelHead(title: String(localized: "Écran verrouillé")).padding(.top, SharpitSpacing.lg).padding(.bottom, 2)
            line(String(localized: "La réponse du coach"), "bubble.left.fill", .indigo, coachReply) { coachReply = $0; CoachReplyLiveActivityPreference.setEnabled($0) }
            line(String(localized: "Ta séance de renfo"), "timer", .plum, strength) { strength = $0; GuidedStrengthRestLiveActivityPreference.setEnabled($0) }
            SteelHead(title: String(localized: "Pendant le renfo")).padding(.top, SharpitSpacing.lg).padding(.bottom, 2)
            line(String(localized: "Capteur FC Bluetooth"), "heart.fill", .rose, sensor) { sensor = $0; GuidedHeartRatePreference.setEnabled($0) }
        }
        .task {
            await store.readPermission()
            if !store.isRead { await store.profile.load() }
        }
        // Back from iOS's own settings, where a refusal is lifted.
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await store.readPermission() } } }
        .onDisappear { store.settle() }
    }

    @ViewBuilder
    private func sentence(_ notices: V1NotificationPrefs) -> some View {
        if !store.isNotified {
            SteelSentence(String(localized: "Je ne te préviens de rien."), size: 26)
        } else if notices.morningVerdict {
            let hour = SteelWindow.hours(notices.morningTime ?? MorningTime.earliest) ?? 5.5
            SteelWordFlow {
                SteelSentence(String(localized: "Chaque matin, pas avant"), size: 26)
                GlassWord(SteelWords.clock(hour) + ".", size: 26) { isAskingHour = true }
                    .steelRule(
                        String(localized: "Heure du verdict"),
                        value: Binding(get: { Int((hour * 4).rounded()) }, set: { quarter in store.slide { $0.setNotificationPrefs(["morningTime": .string(SteelWindow.wire(Double(quarter) / 4))]) } }),
                        in: 16...48, unit: .clock(15), isPresented: $isAskingHour
                    )
            }
        } else {
            SteelSentence(String(localized: "Je te préviens quand il faut."), size: 26)
        }
    }

    private struct Notice: Identifiable {
        let id: String
        let name: String
        let symbol: String
        let ink: SteelInk
        let isOn: Bool
        let reminder: SteelMeStore.Reminder?

        init(_ id: String, _ name: String, _ symbol: String, _ ink: SteelInk, _ isOn: Bool, _ reminder: SteelMeStore.Reminder? = nil) {
            (self.id, self.name, self.symbol, self.ink, self.isOn, self.reminder) = (id, name, symbol, ink, isOn, reminder)
        }
    }

    private func part(_ title: String, _ notices: [Notice]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: title).padding(.top, SharpitSpacing.lg).padding(.bottom, 2)
            ForEach(notices) { notice in
                line(notice.name, notice.symbol, notice.ink, notice.isOn) { store.setNotice(notice.id, .bool($0), reminder: notice.reminder) }
            }
        }
    }

    private func line(_ name: String, _ symbol: String, _ ink: SteelInk, _ isOn: Bool, turn: @escaping @MainActor @Sendable (Bool) -> Void) -> some View {
        SteelTurnLine(name: name, symbol: symbol, ink: ink, isOn: isOn, turn: turn)
    }

    private func turn(_ isOn: Bool) {
        // Refused in iOS, only iOS can give it back.
        if isOn, store.permission == .denied {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            return
        }
        Task { await store.setNotified(isOn) }
    }
}

/// A line with its sign and its switch.
struct SteelTurnLine: View {
    let name: String
    var note: String?
    let symbol: String
    let ink: SteelInk
    let isOn: Bool
    let turn: @MainActor @Sendable (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: turn)) {
            HStack(spacing: 14) {
                SteelEngraving(mark: .symbol(symbol), ink: ink, isLit: isOn, size: 30).frame(width: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(SteelType.row).tracking(-0.4)
                    if let note { Text(note).font(SteelType.font(14, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.steel)
        .frame(minHeight: note == nil ? 52 : 66)
    }
}

/// What the athlete follows: what is off leaves the app, and nothing of it is erased.
struct SteelFollowedPage: View {
    let store: SteelMeStore

    var body: some View {
        SteelLeaf(small: String(localized: "Ce que tu suis")) {
            SteelSentence(String(localized: "Éteint, ça disparaît. Rien n’est effacé."), size: 26).padding(.top, SharpitSpacing.xs)
            VStack(spacing: 0) {
                line(.nutrition, String(localized: "Tes repas"), String(localized: "Ton carburant du jour et son widget"), "fork.knife", .gold)
                line(.journal, String(localized: "Ton journal"), String(localized: "Ta journée racontée, et ses rappels"), "book.closed.fill", .plum)
                line(.health, String(localized: "Ton poids"), String(localized: "Le widget de l’écran d’accueil"), "scalemass.fill", .rose)
                line(.regularity, String(localized: "Ta régularité"), String(localized: "Le widget de l’écran d’accueil"), "calendar", .moss)
            }
            .padding(.top, SharpitSpacing.md)
            Text("Un widget déjà posé sur l'écran d'accueil indique qu'il est masqué ; retire-le depuis l'écran d'accueil.").steelProse().padding(.top, SharpitSpacing.lg)
        }
        .task { await store.features.load(tokenProvider: store.tokenProvider) }
    }

    private func line(_ feature: SharpitFeature, _ name: String, _ note: String, _ symbol: String, _ ink: SteelInk) -> some View {
        SteelTurnLine(name: name, note: note, symbol: symbol, ink: ink, isOn: store.features.isOn(feature)) { isOn in
            Task { await store.features.set(feature, on: isOn, tokenProvider: store.tokenProvider) }
        }
    }
}
