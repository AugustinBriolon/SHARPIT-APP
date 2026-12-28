import AuthenticationServices
import SwiftUI

/// One source: its owner's mark, what it brings, and « Relier » until it is linked, a switch after.
struct SteelLinkRow: View {
    let links: SteelLinks
    let source: ManagedSource
    /// Nil links it here; else what is asked first (an account).
    var before: (() -> Void)?
    /// Asked before a source is let go; nil lets it go at once.
    var letGo: (() -> Void)?

    @Environment(\.webAuthenticationSession) private var session

    var body: some View {
        let isLinked = links.isLinked(source)
        HStack(spacing: 14) {
            ProviderLogo(provider: source.logo).frame(width: 36)
            if links.busy == source {
                words
                Spacer(minLength: 8)
                ProgressView().frame(width: 60, height: 44)
            } else if isLinked {
                Toggle(isOn: Binding(get: { true }, set: { _ in if let letGo { letGo() } else { turn(false) } })) { words }.toggleStyle(.steel)
            } else {
                words
                Spacer(minLength: 8)
                // Its permission has run out: linked again, or let go for good.
                if let letGo, links.hasLapsed(source) {
                    SteelMenu(choices: [
                        SteelChoice(title: String(localized: "Relier"), symbol: "link") { turn(true) }, SteelChoice(title: source.disconnectLabel, isDestructive: true, action: letGo),
                    ]) { label }
                    .steelGlass().accessibilityLabel("Relier \(source.name)")
                } else {
                    Button { if let before { before() } else { turn(true) } } label: { label }
                        .buttonStyle(.plain).steelGlass()
                        .accessibilityLabel("Relier \(source.name)")
                }
            }
        }
        .frame(minHeight: 60)
        .disabled(links.busy != nil || (source == .appleHealth && !links.appleHealth.isAvailable))
    }

    private var label: some View {
        Text("Relier").font(SteelType.font(16, weight: .medium)).padding(.horizontal, 18).frame(minHeight: 44).contentShape(.capsule)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(source.name).font(SteelType.row).tracking(-0.4)
            Text(note).font(SteelType.font(13, relativeTo: .subheadline)).foregroundStyle(SharpitColor.slate)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var note: String {
        if source == .appleHealth, !links.appleHealth.isAvailable { return String(localized: "Indisponible sur cet appareil") }
        if source == .appleHealth, links.appleHealth.isStarting { return String(localized: "Je lis tes dernières semaines…") }
        return links.problem(with: source) ?? source.steelPurpose
    }

    private func turn(_ on: Bool) {
        let authenticate = session.providerOAuthConnect
        Task { await links.turn(source, on: on, authenticate: authenticate) }
    }
}

extension ManagedSource {
    /// What it brings, in three words at most.
    var steelPurpose: String {
        switch self {
        case .garmin: String(localized: "Séances, sommeil, cœur")
        case .appleHealth: String(localized: "Séances, nuits, poids")
        case .strava: String(localized: "Tes sorties")
        case .withings: String(localized: "Ton poids")
        case .google, .appleCalendar: String(localized: "Tes créneaux pris")
        }
    }
}
