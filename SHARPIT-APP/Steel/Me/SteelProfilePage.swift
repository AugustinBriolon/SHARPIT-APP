import ClerkKit
import SwiftUI

/// Who the athlete is, as sentences to correct.
struct SteelProfilePage: View {
    let store: SteelMeStore

    private enum Word { case first, last, birth, height }

    @State private var asking: Word?
    @State private var first = ""
    @State private var last = ""
    @State private var isOpeningAccount = false
    @State private var error: String?
    @Environment(Clerk.self) private var clerk

    var body: some View {
        let athlete = store.athlete
        SteelLeaf(small: String(localized: "Ton profil")) {
            SteelWordFlow {
                SteelSentence(String(localized: "Tu t’appelles"), size: 26)
                name(first.isEmpty ? String(localized: "ton prénom ?") : first, .first, String(localized: "Ton prénom"), $first)
                name(last.isEmpty ? String(localized: "ton nom ?") : last + ",", .last, String(localized: "Ton nom"), $last)
                SteelSentence(String(localized: "tu es"), size: 26)
                GlassMenu(SteelFirstYou.words(athlete.sex).trimmingCharacters(in: [","]), size: 26, choices: [AthleteSex.female, .male, .other].map { sex in
                    SteelChoice(title: SteelFirstYou.words(sex).trimmingCharacters(in: [","]).capitalizedStart, isChosen: athlete.sex == sex) { store.set { $0.setSex(sex) } }
                })
                SteelSentence(athlete.sex == .female ? String(localized: "née le") : String(localized: "né le"), size: 26)
                GlassWord(athlete.birthDate.map { $0.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.wide).year().locale(AppLanguage.locale)) + "," } ?? String(localized: "quel jour ?"), size: 26) { asking = .birth }
                    .steelPopover(isPresented: isAsking(.birth), width: 320) {
                        DatePicker("Date de naissance", selection: birth, in: ...Date.now, displayedComponents: .date).datePickerStyle(.wheel).labelsHidden().padding(8)
                            .environment(\.locale, AppLanguage.locale).environment(\.timeZone, .gmt)
                    }
                SteelSentence(String(localized: "tu mesures"), size: 26)
                GlassWord(athlete.heightCm.map { SteelMeasures.words(height: $0) + "." } ?? String(localized: "combien ?"), size: 26) { asking = .height }
                    .steelRule(String(localized: "Ta taille"), value: Binding(get: { athlete.heightCm ?? 172 }, set: { height in store.slide { $0.set(.heightCm, int: height) } }), in: 120...220, isPresented: isAsking(.height))
            }
            .disabled(!store.isRead)
            .padding(.top, SharpitSpacing.sm)
            Text("Le sexe, la taille et l'âge servent à l'âge biologique et aux normes de fréquence cardiaque.").steelProse().padding(.top, SharpitSpacing.lg)
            if let error { Text(error).font(SteelType.label).padding(.top, SharpitSpacing.md) }
            SteelHead(title: String(localized: "Connexion")).padding(.top, SharpitSpacing.xl)
            Button { isOpeningAccount = true } label: {
                SteelItem(clerk.user?.primaryEmailAddress?.emailAddress ?? String(localized: "Ton compte"), note: String(localized: "E-mail, mot de passe et photo"), mark: .init(mark: .symbol("person.crop.circle.fill"), size: 28))
            }
            .buttonStyle(.plain)
            .padding(.top, SharpitSpacing.xxs)
        }
        .onAppear { (first, last) = (clerk.user?.firstName ?? "", clerk.user?.lastName ?? "") }
        .onChange(of: asking) { before, _ in if before == .first || before == .last { saveName() } }
        .onDisappear { store.settle() }
        .sheet(isPresented: $isOpeningAccount) { SharpitUserProfileSheet() }
        .task { if !store.isRead { await store.profile.load() } }
    }

    private func isAsking(_ word: Word) -> Binding<Bool> { Binding(get: { asking == word }, set: { if !$0, asking == word { asking = nil } }) }

    private func name(_ shown: String, _ word: Word, _ prompt: String, _ text: Binding<String>) -> some View {
        GlassWord(shown, size: 26) { asking = word }.steelPopover(isPresented: isAsking(word)) { SteelTextPanel(prompt: prompt, text: text) }
    }

    private var birth: Binding<Date> {
        Binding(get: { store.athlete.birthDate ?? SteelAge.birth(atAge: 35) }, set: { day in store.slide { $0.set(.birthDate, string: ProfileFieldFormat.isoDay(day)) } })
    }

    /// The name lives on the account, not on the profile.
    private func saveName() {
        let (first, last) = (first.trimmingCharacters(in: .whitespaces), last.trimmingCharacters(in: .whitespaces))
        guard let user = clerk.user, first != user.firstName ?? "" || last != user.lastName ?? "" else { return }
        error = nil
        Task {
            do { _ = try await user.update(.init(firstName: first, lastName: last)) } catch { self.error = String(localized: "Nom non enregistré. Réessaie.") }
        }
    }
}
