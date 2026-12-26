import Foundation

/// What a blood marker is, what a low or a high one can mean, what training changes to it, and where most
/// adults stand. General information, never a verdict: the lab's own range travels with the result and
/// comes first.
///
/// The adult ranges are the ABIM's table of January 2026 (abim.org, « Laboratory Test Reference Ranges »),
/// put into the units French labs print. `cholesterol_non_hdl` has none there and shows none; the kidneys'
/// estimate (`egfr`) takes that table's lower bound of creatinine clearance.
nonisolated struct BloodMarkerGuide: Decodable, Equatable, Sendable {
    struct Words: Decodable, Equatable, Sendable {
        let what: String
        let low: String
        let high: String
        let training: String?
    }

    struct Norm: Decodable, Equatable, Sendable {
        let low: Double?
        let high: Double?
    }

    let fr: Words
    let en: Words
    let female: Norm?
    let male: Norm?

    var words: Words { AppLanguage.locale.language.languageCode?.identifier == "en" ? en : fr }

    /// The range for this athlete; without a known sex, only one that holds for everyone.
    func norm(for sex: AthleteSex?) -> Norm? {
        switch sex {
        case .female: female
        case .male: male
        default: female == male ? female : nil
        }
    }

    static let all: [String: BloodMarkerGuide] = {
        guard let url = Bundle.main.url(forResource: "BloodMarkerGuide", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: BloodMarkerGuide].self, from: data)) ?? [:]
    }()
}
