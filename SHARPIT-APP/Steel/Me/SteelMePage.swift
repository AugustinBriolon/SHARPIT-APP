import ClerkKit
import SwiftData
import SwiftUI

/// Who the athlete is and how the app is set, in one sentence and a few doors.
struct SteelMePage: View {
    let store: SteelMeStore
    let open: SteelOpener

    @State private var leaf: SettingsRoute?
    @State private var isLeaving = false
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .system
    @SteelShown() private var showsSteel
    #if DEBUG
    @State private var isShowingPieces = false
    #endif
    @Environment(Clerk.self) private var clerk
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let athlete = store.athlete
        let sports = PracticedSportCatalog.ordered(athlete.practicedSports?.sports ?? [])
        SteelLeaf(small: String(localized: "Toi")) {
            SteelWordFlow {
                GlassWord((SteelMeWords.body(birth: athlete.birthDate, height: athlete.heightCm) ?? String(localized: "Ton profil")) + (sports.isEmpty ? "." : ","), size: 26) { leaf = .account }
                if let words = SteelMeWords.sports(sports) { GlassWord(words + ".", size: 26) { leaf = .equipment } }
            }
            .padding(.top, 10)
            VStack(spacing: 0) {
                door(.account, String(localized: "Ton profil"), clerk.user?.firstName ?? "", "person.fill")
                if !PracticedSportCatalog.isStrengthOnly(sports) {
                    door(.thresholds, String(localized: "Tes seuils"), athlete.runThresholdPaceSecPerKm.map { String(localized: "\(ProfileFieldFormat.pace($0)) au km") } ?? "", "gauge.with.needle")
                }
                door(.availability, String(localized: "Tes disponibilités"), days(athlete), "calendar")
                door(.equipment, String(localized: "Tes sports et ton matériel"), kit(athlete), "dumbbell.fill")
                away(String(localized: "Tes objectifs"), "flag.checkered") { open(.goals) }
                away(String(localized: "Ce que je retiens"), "brain") { open(.memory) }
                if store.features.isOn(.nutrition) { away(String(localized: "Tes aliments"), "fork.knife") { open(.ownFoods) } }
            }
            .padding(.top, 22)
            SteelHead(title: String(localized: "L’app")).padding(.top, 26)
            VStack(spacing: 0) {
                door(.sources, String(localized: "Tes sources"), linked, "link")
                door(.notifications, String(localized: "Je te préviens"), notified, "bell.fill")
                door(.features, String(localized: "Ce que tu suis"), followed, "eye.fill")
            }
            look.padding(.top, 24)
            SteelHead(title: String(localized: "Ton compte")).padding(.top, 28)
            VStack(spacing: 0) {
                door(.pro, "SharpIt Pro", pro?.isPro == true ? String(localized: "actif") : "", "sparkles")
                door(.privacy, String(localized: "Tes données"), "", "hand.raised.fill")
                door(.feedback, String(localized: "Donner un avis"), "", "square.and.pencil")
                away(String(localized: "Se déconnecter"), "rectangle.portrait.and.arrow.right") { isLeaving = true }
            }
            if _showsSteel.isOffered { design }
            #if DEBUG
            pieces
            #endif
            Text("SharpIt \(AppVersion.display)").font(SteelType.caption).foregroundStyle(SharpitColor.slate).padding(.top, 18)
        }
        .steelPush(item: $leaf) { route in
            SteelMeLeafPage(store: store, route: route, open: open)
        }
        .alert("Se déconnecter ?", isPresented: $isLeaving) {
            Button("Se déconnecter", role: .destructive) {
                LocalAccountData.erase(context: modelContext)
                Task { try? await clerk.auth.signOut() }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Les données gardées sur cet iPhone sont effacées. Elles reviennent à ta prochaine connexion.")
        }
        .task { await store.load() }
    }

    // MARK: - Doors

    private func door(_ route: SettingsRoute, _ name: String, _ value: String, _ symbol: String) -> some View {
        Button { leaf = route } label: { SteelItem(name, value, mark: .init(mark: .symbol(symbol), size: 26)) }
            .buttonStyle(.plain)
    }

    /// What lives elsewhere in the app: this page leaves for it.
    private func away(_ name: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { SteelItem(name, mark: .init(mark: .symbol(symbol), size: 26)) }.buttonStyle(.plain)
    }

    private func days(_ athlete: V1AthleteProfile) -> String {
        let count = athlete.trainingAvailability?.availableWeekdays.count ?? 0
        return count == 0 ? "" : count == 1 ? String(localized: "1 jour") : String(localized: "\(count) jours")
    }

    private func kit(_ athlete: V1AthleteProfile) -> String {
        let count = athlete.equipment?.owned.count ?? 0
        return count == 0 ? "" : count == 1 ? String(localized: "1 objet") : String(localized: "\(count) objets")
    }

    private var linked: String {
        let count = store.links.all.count
        return count == 0 ? String(localized: "aucune") : count == 1 ? String(localized: "1 reliée") : String(localized: "\(count) reliées")
    }

    private var notified: String {
        guard store.isNotified else { return String(localized: "jamais") }
        return store.notices.morningVerdict ? String(localized: "le matin") : String(localized: "quand il faut")
    }

    private var followed: String {
        let off = SharpitFeature.allCases.filter { !store.features.isOn($0) }.count
        return off == 0 ? String(localized: "tout") : String(localized: "\(SharpitFeature.allCases.count - off) sur \(SharpitFeature.allCases.count)")
    }

    // MARK: - How it looks and speaks

    private var look: some View {
        VStack(alignment: .leading, spacing: 6) {
            SteelAsk(lead: String(localized: "L’apparence est"), word: Self.words(appearance) + ".", choices: AppearancePreference.allCases.map { option in
                SteelChoice(title: Self.words(option).capitalizedStart, isChosen: option == appearance) { appearance = option }
            }, size: 24)
            SteelAsk(lead: String(localized: "Je te parle"), word: store.displayMode.isExpert ? String(localized: "avec les sigles.") : String(localized: "en mots simples."), choices: [
                SteelChoice(title: String(localized: "En mots simples"), effect: String(localized: "« Ta forme », « ta fatigue »"), isChosen: !store.displayMode.isExpert) { store.read(asExpert: false) },
                SteelChoice(title: String(localized: "Avec les sigles"), effect: String(localized: "« VFC », « TSS », « FTP »"), isChosen: store.displayMode.isExpert) { store.read(asExpert: true) },
            ], size: 24)
            SteelAsk(lead: String(localized: "Et"), word: Self.words(store.languageChosen) + ".", choices: AppLanguage.allCases.map { language in
                SteelChoice(title: language.displayName, isChosen: language == store.languageChosen) { withAnimation(.snappy) { store.speak(language) } }
            }, size: 24)
            if store.languageChosen != AppLanguage.chosenAtLaunch {
                Text("Ferme puis rouvre SharpIt pour passer à cette langue.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private static func words(_ appearance: AppearancePreference) -> String {
        switch appearance {
        case .system: String(localized: "comme ton iPhone")
        case .light: String(localized: "clair")
        case .dark: String(localized: "sombre")
        }
    }

    private static func words(_ language: AppLanguage) -> String {
        switch language {
        case .system: String(localized: "comme ton iPhone")
        case .french: String(localized: "en français")
        case .english: String(localized: "en anglais")
        }
    }

    /// The way back to the shipped design, as long as both are there (`docs/adr/0089`).
    private var design: some View {
        VStack(spacing: 0) {
            SteelHead(title: String(localized: "Pendant les travaux")).padding(.top, 28)
            Toggle(isOn: $showsSteel) { Text("Nouveau design").font(SteelType.row).tracking(-0.4) }.toggleStyle(.steel).frame(minHeight: 52)
        }
    }

    #if DEBUG
    private var pieces: some View {
        Button { isShowingPieces = true } label: { SteelItem(String(localized: "Les pièces du nouveau design")) }
        .buttonStyle(.plain)
        .sheet(isPresented: $isShowingPieces) { SteelGallery() }
    }
    #endif
}

extension SettingsRoute: Identifiable {
    var id: Self { self }
}

/// A page of « Toi », opened from it or straight from a link.
struct SteelMeLeafPage: View {
    let store: SteelMeStore
    let route: SettingsRoute
    let open: SteelOpener
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        switch route {
        case .account: SteelProfilePage(store: store)
        case .thresholds: SteelThresholdsPage(store: store, planned: { open(.planChanged) })
        case .equipment: SteelKitPage(store: store)
        case .availability: SteelFreePage(store: store)
        case .sources: SteelSourcesPage(store: store)
        case .notifications: SteelNoticesPage(store: store)
        case .features: SteelFollowedPage(store: store)
        case .privacy: SteelDataPage(store: store)
        case .feedback: SteelOpinionPage(tokenProvider: store.tokenProvider)
        case .pro: if let pro { SteelStandingPage(store: pro) } else { SteelLeaf(small: "SharpIt Pro") { SteelSentence(String(localized: "SharpIt Pro est indisponible pour le moment."), size: 26).padding(.top, 8) } }
        // They live elsewhere in the app, or on « Toi » itself: the shell opens them there.
        case .goals, .coachMemory, .ownFoods, .density, .language: SteelMePage(store: store, open: open)
        }
    }
}
