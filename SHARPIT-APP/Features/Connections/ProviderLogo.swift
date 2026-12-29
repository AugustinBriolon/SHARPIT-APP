import SwiftUI
import UIKit

/// A data source's own mark, at the size and corner iOS uses for an app icon in a list row.
///
/// The artwork comes from the asset catalog (`Provider/AppleHealth`, `Provider/Strava`…),
/// the same files Compte → Sources uses on the web — SHARPIT never redraws a brand. Until
/// an asset is added the row shows a neutral tile with a system symbol.
struct ProviderLogo: View {
    enum Provider {
        case appleHealth
        case sharpit
        case strava
        case withings
        case renpho
        case google
        case garmin
        case appleCalendar
        /// The assistants connected through the MCP connector (SHARPIT ADR-167).
        case claude
        case chatGPT

        /// The web's integration id (`strava`, `apple-health`…), for lists the web sends.
        init?(integrationId: String) {
            switch integrationId {
            case "apple-health": self = .appleHealth
            case "apple-calendar": self = .appleCalendar
            case "sharpit": self = .sharpit
            case "strava": self = .strava
            case "withings": self = .withings
            case "renpho": self = .renpho
            case "google": self = .google
            case "garmin": self = .garmin
            default: return nil
            }
        }

        var assetName: String {
            switch self {
            case .appleHealth: "Provider/AppleHealth"
            case .sharpit: "Provider/Sharpit"
            case .strava: "Provider/Strava"
            case .withings: "Provider/Withings"
            case .renpho: "Provider/Renpho"
            case .google: "Provider/Google"
            case .garmin: "Provider/Garmin"
            case .appleCalendar: "Provider/AppleCalendar"
            case .claude: "Provider/Claude"
            case .chatGPT: "Provider/ChatGPT"
            }
        }

        var fallbackSymbol: String {
            switch self {
            case .appleHealth: "heart.fill"
            case .appleCalendar: "calendar"
            case .sharpit: "fork.knife"
            case .strava, .garmin: "figure.run"
            case .withings, .renpho: "scalemass"
            case .google: "calendar"
            case .claude, .chatGPT: "bubble.left.and.text.bubble.right"
            }
        }
    }

    let provider: Provider

    @ScaledMetric private var size: CGFloat

    init(provider: Provider, size: CGFloat = 30) {
        self.provider = provider
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        Group {
            if UIImage(named: provider.assetName) != nil {
                Image(provider.assetName)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: provider.fallbackSymbol)
                    .font(.body)
                    .foregroundStyle(SharpitColor.slate)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(SharpitColor.muted)
            }
        }
        .frame(width: size, height: size)
        // Some marks come without their own ground.
        .background(SharpitColor.card)
        // 22.37% continuous: the corner iOS draws on every app icon.
        .clipShape(RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
                .strokeBorder(SharpitColor.divider, lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }
}
