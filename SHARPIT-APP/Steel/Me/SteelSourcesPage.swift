import EventKit
import SwiftUI

/// What feeds SharpIt, which of them speaks first, and the assistants that may read it.
struct SteelSourcesPage: View {
    let store: SteelMeStore

    @State private var leaving: ManagedSource?
    @State private var revoking: V1ConnectedAssistant?
    @State private var inviting: ProviderLogo.Provider?
    @State private var isPulling = false
    @State private var hasCopied = false
    @State private var iPhoneCalendars: [(id: String, name: String)] = []
    @State private var iPhoneCalendar: String?

    var body: some View {
        let links = store.links
        SteelLeaf(small: String(localized: "Tes sources")) {
            SteelWordFlow {
                SteelSentence(sentence, size: 26)
                if links.isUnread {
                    GlassWord(String(localized: "réessayer ?"), size: 26) { Task { await links.load() } }
                } else {
                    GlassWord(isPulling ? String(localized: "je relis…") : String(localized: "tout relire ?"), size: 26) { pull() }.disabled(isPulling)
                }
            }
            .padding(.top, 8)
            if let error = links.error { Text(error).font(SteelType.label).fixedSize(horizontal: false, vertical: true).padding(.top, 10) }
            VStack(spacing: 6) {
                ForEach(SteelLinks.order) { source in SteelLinkRow(links: links, source: source, letGo: { leaving = source }) }
            }
            // Unread is not « nothing linked ».
            .disabled(links.status == nil && !links.isUnread)
            .padding(.top, 18)
            roles
            VStack(alignment: .leading, spacing: 0) { calendars }.padding(.top, 14)
            helpers
        }
        .alert(leaving?.disconnectTitle ?? "", isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }), presenting: leaving) { source in
            Button(source.disconnectLabel, role: .destructive) {
                Task {
                    await links.turn(source, on: false) { _, _ in throw CancellationError() }
                    await store.roles.load()
                }
            }
            Button("Annuler", role: .cancel) {}
        } message: { Text($0.disconnectMessage) }
        .confirmsAssistantRevocation($revoking, store: store.assistants)
        .task {
            async let sources: Void = SharpitLastAnswer.load(links) { await links.load() }
            async let roles: Void = SharpitLastAnswer.load(store.roles) { await store.roles.load() }
            async let assistants: Void = store.assistants.load()
            _ = await (sources, roles, assistants)
            await readCalendars()
        }
        .onChange(of: links.all) { Task { await store.roles.load(); await readCalendars() } }
    }

    private var sentence: String {
        if store.links.isUnread { return String(localized: "Je n’arrive pas à les lire,") }
        let count = store.links.all.count
        return count == 0 ? String(localized: "Rien ne me parle encore,") : count == 1 ? String(localized: "Une source me parle,") : String(localized: "\(count) sources me parlent,")
    }

    private func pull() {
        isPulling = true
        Task {
            await store.links.pull()
            await store.links.load()
            isPulling = false
        }
    }

    // MARK: - Who speaks first

    @ViewBuilder
    private var roles: some View {
        if store.roles.phase == .loaded, ConnectionsReadout.offersPriorities(connectedCount: store.roles.connected.count) {
            SteelHead(title: String(localized: "Pour chaque donnée, qui parle d’abord")).padding(.top, 30).padding(.bottom, 2)
            ForEach(store.roles.classes) { sourceClass in
                let connected = sourceClass.providers.filter { store.roles.isConnected($0.id) }
                SteelMenu(choices: connected.map { provider in
                    let role = store.roles.role(of: provider.id, in: sourceClass.id)
                    return SteelChoice(title: provider.name, effect: SourcePrioritiesView.effect(of: role, in: sourceClass.id), children: store.roles.roles(for: provider.id, in: sourceClass.id).map { option in
                        SteelChoice(title: SourcePrioritiesView.name(of: option), effect: SourcePrioritiesView.effect(of: option, in: sourceClass.id), isChosen: option == role) { Task { await store.choose(option, for: provider.id, in: sourceClass) } }
                    })
                }) { SteelItem(sourceClass.label, order(connected, in: sourceClass.id)) }
            }
        } else if case .failed(let message) = store.roles.phase {
            SteelWordFlow {
                SteelSentence(message, size: 17)
                GlassWord(String(localized: "réessayer ?"), size: 17) { Task { await store.roles.load() } }
            }
            .padding(.top, 24)
        }
    }

    private func order(_ providers: [V1SourceClass.Provider], in classId: String) -> String {
        let first = providers.filter { store.roles.role(of: $0.id, in: classId) == .primary }
        let then = providers.filter { store.roles.role(of: $0.id, in: classId) == .backup }
        return SteelMeWords.order((first + then).map(\.name))
    }

    /// The calendar each agenda writes the sessions in.
    @ViewBuilder
    private var calendars: some View {
        if store.links.isLinked(.google) {
            if case .failed(.needsReconnect(let message)) = store.google.phase {
                Text(message).steelProse().padding(.top, 10)
            } else if !store.google.calendars.isEmpty {
                SteelMenu(choices: store.google.calendars.map { calendar in SteelChoice(title: calendar.summary, isChosen: calendar.isTarget) { Task { _ = await store.google.select(calendar) } } }) {
                    SteelItem(String(localized: "Calendrier Google"), store.google.calendars.first(where: \.isTarget)?.summary ?? String(localized: "choisir"), note: String(localized: "Où j’écris tes séances"))
                }
            }
        }
        if store.links.isLinked(.appleCalendar), !iPhoneCalendars.isEmpty {
            SteelMenu(choices: iPhoneCalendars.map { calendar in
                SteelChoice(title: calendar.name, isChosen: calendar.id == iPhoneCalendar) {
                    AppleCalendarSync.shared.writeCalendarIdentifier = calendar.id
                    iPhoneCalendar = calendar.id
                }
            }) { SteelItem(String(localized: "Calendrier de l'iPhone"), iPhoneCalendars.first { $0.id == iPhoneCalendar }?.name ?? "SharpIt", note: String(localized: "Où j’écris tes séances")) }
        }
    }

    private func readCalendars() async {
        if store.links.isLinked(.google) { await store.google.load() }
        guard store.links.isLinked(.appleCalendar), await AppleCalendarSync.shared.requestAccess() else { return }
        iPhoneCalendars = AppleCalendarSync.shared.writableCalendars().map { ($0.calendarIdentifier, $0.title) }
        iPhoneCalendar = AppleCalendarSync.shared.writeCalendarIdentifier
    }

    // MARK: - Assistants

    private var helpers: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelHead(title: String(localized: "Tes assistants")).padding(.top, 30).padding(.bottom, 2)
            ForEach(store.assistants.assistants) { assistant in
                HStack(spacing: 14) {
                    if let logo = ConnectedAssistantReadout.logo(assistant) { ProviderLogo(provider: logo).frame(width: 36) } else { SteelEngraving(mark: .symbol("link"), size: 28).frame(width: 36) }
                    Toggle(isOn: Binding(get: { true }, set: { _ in revoking = assistant })) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(assistant.name).font(SteelType.row).tracking(-0.4)
                            Text(ConnectedAssistantReadout.lastUsed(assistant)).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .toggleStyle(.steel)
                }
                .frame(minHeight: 60).disabled(store.assistants.revokingId != nil)
            }
            // Unread, an assistant that reads today would be offered as new.
            if store.assistants.phase == .failed {
                SteelWordFlow {
                    SteelSentence(String(localized: "Je n’arrive pas à les lire,"), size: 17)
                    GlassWord(String(localized: "réessayer ?"), size: 17) { Task { await store.assistants.load() } }
                }
                .padding(.top, 10)
            }
            ForEach(store.assistants.phase == .loaded ? ConnectedAssistantReadout.invitations(connected: store.assistants.assistants) : [], id: \.self) { provider in
                let name = ConnectedAssistantReadout.name(of: provider)
                HStack(spacing: 14) {
                    ProviderLogo(provider: provider).frame(width: 36)
                    Text(name).font(SteelType.row).tracking(-0.4)
                    Spacer(minLength: 8)
                    Button { (inviting, hasCopied) = (provider, false) } label: {
                        Text("Relier").font(SteelType.font(16, weight: .medium)).padding(.horizontal, 18).frame(minHeight: 44).contentShape(.capsule)
                    }
                    .buttonStyle(.plain).steelGlass().accessibilityLabel("Relier \(name)")
                    .steelPopover(isPresented: Binding(get: { inviting == provider }, set: { if !$0, inviting == provider { inviting = nil } })) { invitation(name) }
                }
                .frame(minHeight: 60)
            }
            if let error = store.assistants.revokeError { Text(error).font(SteelType.label).fixedSize(horizontal: false, vertical: true).padding(.top, 8) }
        }
    }

    /// Said before the address is copied: what the assistant will read (App Review 5.1.2).
    private func invitation(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Colle l'adresse du connecteur dans les réglages de \(name).").font(SteelType.font(16, weight: .medium))
            Text("Il pourra lire tes séances, ton plan et tes données de santé, hors analyses de sang. Ce qu'il en fait suit sa propre politique de confidentialité.").font(SteelType.note)
            Button(hasCopied ? "Adresse copiée" : "Copier l'adresse") {
                UIPasteboard.general.string = ConnectedAssistantReadout.connectorAddress
                hasCopied = true
            }
            .buttonStyle(.steelCold)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(18)
    }
}
