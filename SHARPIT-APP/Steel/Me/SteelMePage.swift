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
            head(athlete).padding(.top, 10)
            VStack(spacing: 0) {
                if !PracticedSportCatalog.isStrengthOnly(sports) {
                    door(.thresholds, String(localized: "Tes seuils"), "gauge.with.needle", .copper) {
                        SteelItemValue(text: athlete.runThresholdPaceSecPerKm.map { String(localized: "\(ProfileFieldFormat.pace($0)) au km") } ?? "")
                    }
                }
                door(.availability, String(localized: "Tes disponibilités"), "calendar", .azure, says: days(athlete)) {
                    SteelWeekDots(isFree: V1TrainingAvailability.weekdaysMondayFirst.map { athlete.trainingAvailability?.openWeekdays.contains($0) == true })
                }
                door(.equipment, String(localized: "Tes sports et ton matériel"), "dumbbell.fill", .plum, says: SteelMeWords.sports(sports) ?? "") {
                    SteelStack(ids: sports, most: 3) { SteelSportSign(sport: $0) }
                }
                door(.health, String(localized: "Ta santé"), "heart.fill", .rose) { EmptyView() }
                away(String(localized: "Tes objectifs"), "flag.checkered", .indigo) { open(.goals) }
                away(String(localized: "Ce que je retiens"), "brain.fill", .rose) { open(.memory) }
                if store.features.isOn(.nutrition) { away(String(localized: "Tes aliments"), "fork.knife", .flame) { open(.ownFoods) } }
            }
            .padding(.top, 26)
            SteelHead(title: String(localized: "L’app")).padding(.top, 28)
            VStack(spacing: 0) {
                door(.sources, String(localized: "Tes sources"), "link", .sky, says: linked) {
                    SteelStack(ids: sources.map(\.rawValue)) { id in
                        if let source = ManagedSource(rawValue: id) { ProviderLogo(provider: source.logo).scaleEffect(0.62).frame(maxWidth: .infinity, maxHeight: .infinity).background(SharpitColor.tile) }
                    }
                }
                door(.notifications, String(localized: "Je te préviens"), "bell.fill", .gold) { SteelItemValue(text: notified) }
                door(.features, String(localized: "Ce que tu suis"), "eye.fill", .moss, says: followed) {
                    SteelStack(ids: SharpitFeature.allCases.filter { store.features.isOn($0) }.map(\.rawValue)) { id in
                        if let feature = SharpitFeature(rawValue: id) {
                            let sign = Self.sign(feature)
                            Image(systemName: sign.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).background(sign.ink.color)
                        }
                    }
                }
                look
            }
            if store.languageChosen != AppLanguage.chosenAtLaunch {
                Text("Ferme puis rouvre SharpIt pour passer à cette langue.").font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            SteelHead(title: String(localized: "Ton compte")).padding(.top, 28)
            VStack(spacing: 0) {
                door(.pro, "SharpIt Pro", "sparkles", .indigo) { SteelItemValue(text: pro?.isPro == true ? String(localized: "actif") : "") }
                door(.privacy, String(localized: "Tes données"), "hand.raised.fill", .azure) { EmptyView() }
                door(.feedback, String(localized: "Donner un avis"), "square.and.pencil", .moss) { EmptyView() }
                away(String(localized: "Se déconnecter"), "rectangle.portrait.and.arrow.right", .slate) { isLeaving = true }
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

    /// Who: the face, the name, the age and the height. Touched, those are corrected: the card never shows
    /// what the page behind it does not hold.
    private func head(_ athlete: V1AthleteProfile) -> some View {
        Button { leaf = .account } label: {
            HStack(spacing: 16) {
                AccountAvatar(size: 84)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(clerk.user?.firstName ?? String(localized: "Ton profil")).font(SteelType.font(26, weight: .semibold, relativeTo: .title)).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.7)
                        if pro?.isPro == true {
                            Text(verbatim: "Pro").font(SteelType.fixed(12, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(SteelInk.indigo.color, in: .capsule)
                        }
                    }
                    if let body = SteelMeWords.body(birth: athlete.birthDate, height: athlete.heightCm) { Text(body).font(SteelType.label).foregroundStyle(SharpitColor.slate) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(SharpitColor.slate)
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .steelGlass(in: .rect(cornerRadius: 28))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Ouvre ton profil")
    }

    private func door(_ route: SettingsRoute, _ name: String, _ symbol: String, _ ink: SteelInk, says: String = "", @ViewBuilder value: () -> some View) -> some View {
        Button { leaf = route } label: { SteelItem(name: name, mark: .init(mark: .symbol(symbol), ink: ink, isLit: true, size: 26), trailing: value) }
            .buttonStyle(.plain)
            .accessibilityValue(says)
    }

    /// What lives elsewhere in the app: this page leaves for it.
    private func away(_ name: String, _ symbol: String, _ ink: SteelInk, action: @escaping () -> Void) -> some View {
        Button(action: action) { SteelItem(name, mark: .init(mark: .symbol(symbol), ink: ink, isLit: true, size: 26)) }.buttonStyle(.plain)
    }

    private var sources: [ManagedSource] { ManagedSource.allCases.filter(store.links.isLinked) }

    private static func sign(_ feature: SharpitFeature) -> (symbol: String, ink: SteelInk) {
        switch feature {
        case .journal: ("book.closed.fill", .gold)
        case .nutrition: ("fork.knife", .flame)
        case .health: ("heart.fill", .rose)
        case .regularity: ("calendar", .azure)
        }
    }

    private func days(_ athlete: V1AthleteProfile) -> String {
        let count = athlete.trainingAvailability?.openWeekdays.count ?? 0
        return count == 0 ? "" : count == 1 ? String(localized: "1 jour") : String(localized: "\(count) jours")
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

    @ViewBuilder
    private var look: some View {
        let isExpert = store.displayMode.isExpert
        setting(String(localized: "Apparence"), "circle.lefthalf.filled", .slate, value: Self.words(appearance), choices: AppearancePreference.allCases.map { option in
            SteelChoice(title: Self.words(option), isChosen: option == appearance) { appearance = option }
        })
        // What changes is shown by its own words, not described.
        setting(
            String(localized: "Vocabulaire"), "textformat", .plum, value: isExpert ? String(localized: "Technique") : String(localized: "Simple"),
            note: isExpert ? String(localized: "VFC, TSS, FTP") : String(localized: "Ta forme, ta fatigue"),
            choices: [
                SteelChoice(title: String(localized: "Simple"), effect: String(localized: "« Ta forme », « ta fatigue »"), isChosen: !isExpert) { store.read(asExpert: false) },
                SteelChoice(title: String(localized: "Technique"), effect: String(localized: "« VFC », « TSS », « FTP »"), isChosen: isExpert) { store.read(asExpert: true) },
            ]
        )
        setting(String(localized: "Langue"), "globe", .azure, value: store.languageChosen == .system ? String(localized: "Celle de l’iPhone") : store.languageChosen.displayName, choices: AppLanguage.allCases.map { language in
            SteelChoice(title: language.displayName, isChosen: language == store.languageChosen) { withAnimation(.snappy) { store.speak(language) } }
        })
    }

    /// Chosen on the spot: its name, what is chosen, and the others behind it.
    private func setting(_ name: String, _ symbol: String, _ ink: SteelInk, value: String, note: String? = nil, choices: [SteelChoice]) -> some View {
        SteelMenu(choices: choices) {
            SteelItem(name: name, note: note, mark: .init(mark: .symbol(symbol), ink: ink, isLit: true, size: 26)) {
                HStack(spacing: 6) {
                    SteelItemValue(text: value)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(SharpitColor.slate)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private static func words(_ appearance: AppearancePreference) -> String {
        switch appearance {
        case .system: String(localized: "Celle de l’iPhone")
        case .light: String(localized: "Clair")
        case .dark: String(localized: "Sombre")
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
        case .health: SteelHealthPage(sex: store.athlete.sex, store: SteelHealthStore(client: store.healthGrounds, tokenProvider: store.tokenProvider))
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
