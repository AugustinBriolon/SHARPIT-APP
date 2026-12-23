import ClerkKit
import SwiftData
import SwiftUI

/// Who the athlete is and how the app is set, in one sentence and a few doors.
struct SteelMePage: View {
    let store: SteelMeStore
    let back: String
    let open: SteelOpener

    @State private var leaf: SettingsRoute?
    @State private var isLeaving = false
    @Namespace private var doors
    @AppStorage(AppearancePreference.storageKey) private var appearance: AppearancePreference = .system
    #if DEBUG
    @AppStorage(SteelPreview.key) private var showsSteel = SteelPreview.isOnAtFirst
    @State private var isShowingPieces = false
    #endif
    @Environment(Clerk.self) private var clerk
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let athlete = store.athlete
        let sports = PracticedSportCatalog.ordered(athlete.practicedSports?.sports ?? [])
        SteelLeaf(small: String(localized: "Toi"), back: back, openCoach: { open(.coach) }) {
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
            #if DEBUG
            pieces
            #endif
            Text("SharpIt \(AppVersion.display)").font(SteelType.caption).opacity(0.7).padding(.top, 18)
        }
        .fullScreenCover(item: $leaf) { route in
            SteelMeLeafPage(store: store, route: route, back: String(localized: "Toi"), open: open).navigationTransition(.zoom(sourceID: route, in: doors))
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
            .matchedTransitionSource(id: route, in: doors)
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
            SteelAsk(lead: String(localized: "L’acier est"), word: Self.words(appearance) + ".", choices: AppearancePreference.allCases.map { option in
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
                Text("Ferme puis rouvre SharpIt pour passer à cette langue.").font(SteelType.note).opacity(0.82).fixedSize(horizontal: false, vertical: true)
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

    #if DEBUG
    private var pieces: some View {
        VStack(spacing: 0) {
            SteelHead(title: String(localized: "Pendant les travaux")).padding(.top, 28)
            Toggle(isOn: $showsSteel) { Text("Nouveau design").font(SteelType.row).tracking(-0.4) }.toggleStyle(.steel).frame(minHeight: 52)
            Button { isShowingPieces = true } label: { SteelItem(String(localized: "Les pièces du nouveau design")) }.buttonStyle(.plain)
        }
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
    let back: String
    let open: SteelOpener
    @Environment(ProStore.self) private var pro: ProStore?

    var body: some View {
        switch route {
        case .account: SteelProfilePage(store: store, back: back)
        case .thresholds: SteelThresholdsPage(store: store, back: back, planned: { open(.planChanged) })
        case .equipment: SteelKitPage(store: store, back: back)
        case .availability: SteelFreePage(store: store, back: back)
        case .sources: SteelSourcesPage(store: store, back: back)
        case .notifications: SteelNoticesPage(store: store, back: back)
        case .features: SteelFollowedPage(store: store, back: back)
        case .privacy: SteelDataPage(store: store, back: back)
        case .feedback: SteelOpinionPage(back: back, tokenProvider: store.tokenProvider)
        case .pro: if let pro { SteelStandingPage(store: pro, back: back) } else { SteelLeaf(small: "SharpIt Pro", back: back) { SteelSentence(String(localized: "SharpIt Pro est indisponible pour le moment."), size: 26).padding(.top, 8) } }
        // They live elsewhere in the app, or on « Toi » itself: the shell opens them there.
        case .goals, .coachMemory, .ownFoods, .density, .language: SteelMePage(store: store, back: back, open: open)
        }
    }
}
