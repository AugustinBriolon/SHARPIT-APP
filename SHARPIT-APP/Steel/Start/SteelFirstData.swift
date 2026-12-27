import SwiftUI

/// The consents, before anything leaves the iPhone. Their words are the shipped ones: what is agreed to
/// does not change with the design.
struct SteelFirstData: View {
    @Binding var consents: OnboardingConsents
    @Environment(\.noteKindSuggester) private var suggester

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelQuestion(title: String(localized: "Tes données restent à toi."))
            VStack(spacing: 16) {
                SteelConsentLine(
                    isOn: $consents.health, name: String(localized: "Mes données de santé"),
                    note: String(localized: "Sommeil, récupération, fatigue : sans elles, le coach ne peut rien décider."), tag: String(localized: "Nécessaire"),
                    symbol: "heart.fill", ink: .rose
                )
                SteelConsentLine(
                    isOn: $consents.ai, name: String(localized: "Le coach IA"),
                    note: String(localized: "Rédige tes séances, tes bilans et ta première semaine."), tag: String(localized: "Recommandé"),
                    symbol: "bubble.left.fill", ink: .indigo
                )
                if consents.onDeviceSuggestions != nil {
                    SteelConsentLine(
                        isOn: Binding(get: { consents.onDeviceSuggestions ?? false }, set: { consents.onDeviceSuggestions = $0 }),
                        name: OnDeviceSuggestionsCopy.title, note: OnDeviceSuggestionsCopy.steelDetail, tag: String(localized: "Optionnel"), symbol: "iphone", ink: .moss
                    )
                }
            }
            .padding(.top, 26)
            Text("Jamais vendues, jamais de pub. ").font(SteelType.font(16, weight: .medium)).padding(.top, 26)
            Text("Tes données servent ton entraînement, et tu les supprimes avec ton compte dans Paramètres.").steelProse()
            Text("En continuant, tu acceptes :").steelProse().padding(.top, 18)
            SteelLegalLinks()
            Text(PrivacyCopy.healthDisclaimer).font(SteelType.note).foregroundStyle(SharpitColor.slate).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
        // Offered only where the model runs: elsewhere the line would promise nothing.
        .onAppear { if consents.onDeviceSuggestions == nil, suggester.isAvailable { consents.onDeviceSuggestions = false } }
    }
}

/// One thing agreed to, or not.
struct SteelConsentLine: View {
    @Binding var isOn: Bool
    let name: String
    let note: String
    var tag: String?
    let symbol: String
    let ink: SteelInk

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(alignment: .top, spacing: 14) {
                SteelEngraving(mark: .symbol(symbol), ink: ink, isLit: isOn, size: 30).frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(SteelType.font(16, weight: .medium)).tracking(-0.4)
                    Text(note).font(SteelType.note).foregroundStyle(SharpitColor.slate)
                    if let tag { Text(tag).font(SteelType.font(14, weight: .medium, relativeTo: .footnote)) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.steel)
    }
}

/// The two documents, read without leaving the page.
struct SteelLegalLinks: View {
    @State private var opened: LegalDocument?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(LegalDocument.allCases) { document in
                Button { opened = document } label: { Text(document.title).underline().font(SteelType.label).frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain)
            }
        }
        .sheet(item: $opened) { LegalDocumentSheet(document: $0) }
    }
}

extension Text {
    func steelProse() -> some View { font(SteelType.label).lineSpacing(2).foregroundStyle(SharpitColor.foreground.opacity(0.84)).fixedSize(horizontal: false, vertical: true) }
}

/// What feeds the plan. Linking nothing is an answer too.
struct SteelFirstSources: View {
    let store: OnboardingStore
    let links: SteelLinks

    var body: some View {
        let needsAccount = !store.hasAccount && !store.hasGuest
        VStack(alignment: .leading, spacing: 0) {
            SteelQuestion(title: String(localized: "Relie tes applis"), note: String(localized: "Montre, Strava, Apple Santé : le coach lit tes six dernières semaines avant d'écrire la tienne."))
            VStack(spacing: 6) {
                ForEach(SteelLinks.order) { source in
                    // The iPhone's calendar belongs to an account; the rest may feed a guest.
                    SteelLinkRow(links: links, source: source, before: needsAccount || (source == .appleCalendar && !store.hasAccount) ? { store.requestAccount() } : nil)
                }
            }
            .padding(.top, 24)
            Text(store.hasAccount
                ? String(localized: "Tout est optionnel, et se règle aussi plus tard.")
                : String(localized: "Tout est optionnel. Le Calendrier Apple demande un compte."))
                .font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true).padding(.top, 20)
        }
        .task { if store.hasAccount || store.hasGuest { await links.load() } }
    }
}
