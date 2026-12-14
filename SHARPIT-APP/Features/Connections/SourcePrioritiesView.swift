import SwiftUI

/// Paramètres › Connexions › Tes sources: per data class, what each connected source does for
/// it — « Principale » (fait foi), « En renfort » (comble les trous) or « Ignorée » (SHARPIT
/// ADR-054). One menu per source, the whole line its target: the switch, the « Principale » pill
/// and the « Source principale » menu each said part of it (the athlete's call, 2026-12-14).
struct SourcePrioritiesView: View {
    @State private var store: SourcePrefsStore
    private let googleClient: any GoogleCalendarsServing
    private let tokenProvider: () async throws -> String
    @State private var googleWriteTargetName: String?
    @State private var googleWriteTargetHint: String?
    @State private var appleWriteCalendarName: String?
    private let appleCalendar: AppleCalendarSource?

    init(
        client: any SourcePrefsServing = SharpitClient(),
        googleClient: any GoogleCalendarsServing = GoogleCalendarsClient(),
        tokenProvider: @escaping () async throws -> String,
        appleCalendar: AppleCalendarSource? = nil
    ) {
        _store = State(initialValue: SourcePrefsStore(client: client, tokenProvider: tokenProvider))
        self.googleClient = googleClient
        self.tokenProvider = tokenProvider
        self.appleCalendar = appleCalendar
    }

    var body: some View {
        Group {
            switch store.phase {
            case .failed(let message):
                SharpitStateMessage.failed(message) { Task { await store.load() } }
            case .loading, .loaded:
                list
            }
        }
        .navigationTitle("Tes sources")
        .navigationBarTitleDisplayMode(.large)
        .task {
            await store.load()
            resyncAppleCalendarLink()
            await refreshGoogleWriteTarget()
            await refreshAppleWriteCalendarName()
        }
    }

    private var list: some View {
        List {
            ForEach(store.classes) { sourceClass in
                Section {
                    ForEach(sourceClass.providers.filter { store.isConnected($0.id) }) { provider in
                        row(provider, in: sourceClass)
                        writeCalendarRow(provider, in: sourceClass)
                    }
                } header: {
                    SharpitEyebrow(sourceClass.label).unredacted()
                } footer: {
                    SharpitListFooter(sourceClass.description).unredacted()
                }
                .sharpitListRows()
            }
        }
        .sharpitGroupedList()
        .redacted(reason: store.phase == .loading ? .placeholder : [])
        .animation(SharpitMotion.selection, value: store.prefs)
    }

    /// A source: its name, what it does in words, and its role as the menu's label. The whole line
    /// opens the menu.
    private func row(_ provider: V1SourceClass.Provider, in sourceClass: V1SourceClass) -> some View {
        let role = store.role(of: provider.id, in: sourceClass.id)
        let selection = Binding(
            get: { role },
            set: { chosen in Task { await choose(chosen, for: provider, in: sourceClass) } }
        )
        return Menu {
            Picker(String(localized: "Rôle de \(provider.name)"), selection: selection) {
                ForEach(store.roles(for: provider.id, in: sourceClass.id), id: \.self) { option in
                    Text(Self.name(of: option)).tag(option)
                }
            }
        } label: {
            HStack(spacing: SharpitSpacing.sm) {
                if let logo = ProviderLogo.Provider(integrationId: provider.id) {
                    ProviderLogo(provider: logo)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(provider.name)
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout))
                        .foregroundStyle(SharpitColor.foreground)
                    Text(Self.effect(of: role, in: sourceClass.id))
                        .font(SharpitTypography.meta)
                        .foregroundStyle(SharpitColor.slate)
                }
                Spacer(minLength: SharpitSpacing.xs)
                HStack(spacing: 4) {
                    Text(Self.name(of: role))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .font(SharpitTypography.system(size: 15, weight: role == .primary ? .semibold : .regular, relativeTo: .callout))
                .foregroundStyle(role == .primary ? SharpitColor.foreground : SharpitColor.slate)
            }
            .padding(.vertical, SharpitSpacing.xxs)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(provider.name), \(Self.name(of: role))")
        .accessibilityValue(Self.effect(of: role, in: sourceClass.id))
    }

    static func name(of role: SourcePrefsStore.Role) -> String {
        switch role {
        case .primary: String(localized: "Principale")
        case .backup: String(localized: "En renfort")
        case .ignored: String(localized: "Ignorée")
        }
    }

    /// The role said as what it does; an agenda's primary receives the sessions instead.
    static func effect(of role: SourcePrefsStore.Role, in classId: String) -> String {
        let isCalendar = classId == "calendar"
        switch role {
        case .primary: return isCalendar ? String(localized: "Reçoit tes séances") : String(localized: "Fait foi")
        case .backup: return isCalendar ? String(localized: "Créneaux lus") : String(localized: "Comble les trous")
        case .ignored: return String(localized: "Non lue")
        }
    }

    /// A role chosen: switched on or off through the same path as before (the iPhone's calendar
    /// asks its own access), then the lead moved where the role says.
    private func choose(_ role: SourcePrefsStore.Role, for provider: V1SourceClass.Provider, in sourceClass: V1SourceClass) async {
        let classId = sourceClass.id
        let current = store.role(of: provider.id, in: classId)
        guard role != current else { return }
        switch role {
        case .ignored:
            await setProviderEnabled(false, provider: provider, in: classId)
        case .primary:
            if current == .ignored { await setProviderEnabled(true, provider: provider, in: classId) }
            await store.setPrimary(provider.id, in: classId)
        case .backup:
            if current == .ignored { await setProviderEnabled(true, provider: provider, in: classId) }
            guard store.role(of: provider.id, in: classId) == .primary,
                  let nextId = store.successor(of: provider.id, in: classId),
                  let next = sourceClass.providers.first(where: { $0.id == nextId }) else { return }
            if !store.isEnabled(nextId, in: classId) { await setProviderEnabled(true, provider: next, in: classId) }
            await store.setPrimary(nextId, in: classId)
        }
    }

    /// Its own row: inside the provider row, beside its button and switch, the link was a hard target.
    @ViewBuilder
    private func writeCalendarRow(_ provider: V1SourceClass.Provider, in sourceClass: V1SourceClass) -> some View {
        if showsGoogleWriteCalendarPicker(in: sourceClass, provider: provider) {
            NavigationLink {
                GoogleCalendarPickerView(tokenProvider: tokenProvider, client: googleClient) {
                    Task { await refreshGoogleWriteTarget() }
                }
            } label: {
                writeCalendarLabel(
                    String(localized: "Calendrier Google"),
                    value: googleWriteCalendarSubtitle,
                    isProblem: googleWriteTargetHint != nil
                )
            }
        } else if showsAppleWriteCalendarPicker(in: sourceClass, provider: provider) {
            NavigationLink {
                AppleCalendarPickerView {
                    Task { await refreshAppleWriteCalendarName() }
                }
            } label: {
                writeCalendarLabel(String(localized: "Calendrier de l'iPhone"), value: appleWriteCalendarSubtitle, isProblem: false)
            }
        }
    }

    private func writeCalendarLabel(_ title: String, value: String, isProblem: Bool) -> some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(isProblem ? SharpitColor.signalRisk : SharpitColor.slate)
        } label: {
            Text(title)
                .foregroundStyle(SharpitColor.foreground)
        }
        .font(SharpitTypography.meta)
    }

    private func showsGoogleWriteCalendarPicker(
        in sourceClass: V1SourceClass,
        provider: V1SourceClass.Provider
    ) -> Bool {
        sourceClass.id == "calendar" && provider.id == "google" && store.isConnected("google")
    }

    private func showsAppleWriteCalendarPicker(
        in sourceClass: V1SourceClass,
        provider: V1SourceClass.Provider
    ) -> Bool {
        sourceClass.id == "calendar"
            && provider.id == AppleCalendarSync.providerId
            && store.isConnected(AppleCalendarSync.providerId)
    }

    private var googleWriteCalendarSubtitle: String {
        googleWriteTargetHint ?? googleWriteTargetName ?? String(localized: "Choisir un calendrier")
    }

    private var appleWriteCalendarSubtitle: String {
        appleWriteCalendarName ?? String(localized: "Choisir un calendrier")
    }

    private func resyncAppleCalendarLink() {
        // A failed read knows no source: taken as « not linked », it unlinked the calendar here.
        guard store.phase == .loaded else { return }
        appleCalendar?.syncLinkedFromServer(store.isConnected(AppleCalendarSync.providerId))
    }

    private func setProviderEnabled(_ on: Bool, provider: V1SourceClass.Provider, in classId: String) async {
        let isAppleCalendar = provider.id == AppleCalendarSync.providerId && classId == "calendar"
        if isAppleCalendar {
            if on {
                if let appleCalendar {
                    await appleCalendar.enable(token: tokenProvider)
                    guard appleCalendar.isLinked else { return }
                } else {
                    _ = await AppleCalendarSync.shared.enable()
                }
                store.patchConnected(AppleCalendarSync.providerId, linked: true)
            } else {
                if let appleCalendar {
                    await appleCalendar.disable(token: tokenProvider)
                    guard !appleCalendar.isLinked else { return }
                } else {
                    AppleCalendarSync.shared.disable()
                }
                store.patchConnected(AppleCalendarSync.providerId, linked: false)
            }
        }
        await store.setEnabled(provider.id, in: classId, on)
        if isAppleCalendar { return }
        resyncAppleCalendarLink()
    }

    private func refreshAppleWriteCalendarName() async {
        guard store.isConnected(AppleCalendarSync.providerId) else {
            appleWriteCalendarName = nil
            return
        }
        let sync = AppleCalendarSync.shared
        if await sync.requestAccess() {
            appleWriteCalendarName = sync.selectedWriteCalendarTitle()
        } else if let id = sync.writeCalendarIdentifier {
            appleWriteCalendarName = id
        } else {
            appleWriteCalendarName = nil
        }
    }

    private func refreshGoogleWriteTarget() async {
        guard store.isConnected("google") else {
            googleWriteTargetName = nil
            googleWriteTargetHint = nil
            return
        }
        do {
            let token = try await tokenProvider()
            let calendars = try await googleClient.googleCalendars(token: token)
            googleWriteTargetName = calendars.first(where: \.isTarget)?.summary
            googleWriteTargetHint = nil
        } catch is CancellationError {
            return
        } catch let error as URLError where error.code == .cancelled {
            return
        } catch SharpitAPIError.googleNeedsReconnect(let message) {
            googleWriteTargetName = nil
            googleWriteTargetHint = message
        } catch {
            if googleWriteTargetName == nil {
                googleWriteTargetHint = String(localized: "Impossible de charger le calendrier")
            }
        }
    }
}
