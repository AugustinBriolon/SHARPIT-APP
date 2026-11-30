import SwiftUI

/// « Comment faire »: how a movement is done — where to start, the steps, the breathing and the
/// two mistakes to watch — written once per bundled motion, so it serves every exercise the motion
/// draws (`exercise-guides.json`, French and English, our own text).
nonisolated struct ExerciseHowTo: Decodable, Equatable, Sendable {
    let setup: String
    let steps: [String]
    let breathing: String
    let mistakes: [String]
}

enum ExerciseHowToLibrary {
    /// Motion name → language code (« fr », « en ») → its text.
    nonisolated static let file: [String: [String: ExerciseHowTo]] = {
        let url = Bundle.main.url(forResource: "exercise-guides", withExtension: "json")
            ?? Bundle.allBundles.lazy.compactMap { $0.url(forResource: "exercise-guides", withExtension: "json") }.first
        guard let url, let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: [String: ExerciseHowTo]].self, from: data)
        else { return [:] }
        return decoded
    }()

    /// The text for an exercise, in the language the app speaks; English when that one is missing.
    static func howTo(catalogId: String? = nil, name: String? = nil, language: AppLanguage = .current) -> ExerciseHowTo? {
        guard let key = ExerciseMotionLibrary.key(catalogId: catalogId, name: name), let found = guideKey(key), let texts = file[found] else { return nil }
        return texts[language.rawValue] ?? texts[AppLanguage.english.rawValue]
    }

    /// The text a motion reads: its own, else its movement's (« -band », « -one-arm »,
    /// « -alternating » dropped), else the same movement with a bar (« thruster-dumbbell »).
    static func guideKey(_ key: String) -> String? {
        let base = baseMotion(key)
        let candidates = [key, base, base.hasSuffix("-dumbbell") ? String(base.dropLast("-dumbbell".count)) : base]
        return candidates.first { file[$0] != nil }
    }

    /// A variant shares its movement's text: « dumbbell-curl-alternating-band » reads « dumbbell-curl »,
    /// « dumbbell-row-one-arm-kettlebell » « dumbbell-row ».
    static func baseMotion(_ key: String) -> String {
        let suffixes = ["-band", "-one-arm", "-alternating", "-cable", "-kettlebell", "-barbell", "-bodyweight"]
        var key = key
        while let suffix = suffixes.first(where: { key.hasSuffix($0) }) {
            key.removeLast(suffix.count)
        }
        return key
    }
}

/// The text under the demonstration: the start position, the numbered steps, the breathing, then
/// « À éviter ». Ink on the sheet, numbers in slate: a reading, not a control.
struct ExerciseHowToContent: View {
    let howTo: ExerciseHowTo

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.md) {
            Text(howTo.setup)
                .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                .foregroundStyle(SharpitColor.foreground)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: SharpitSpacing.sm) {
                ForEach(Array(howTo.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                        Text("\(index + 1)")
                            .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .callout, digits: true))
                            .foregroundStyle(SharpitColor.slate)
                            .frame(minWidth: 16, alignment: .leading)
                        Text(step)
                            .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                            .foregroundStyle(SharpitColor.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            line(title: String(localized: "Respiration"), text: howTo.breathing)

            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                Text("À éviter")
                    .font(SharpitTypography.system(size: 15, weight: .semibold, relativeTo: .callout))
                    .foregroundStyle(SharpitColor.foreground)
                ForEach(howTo.mistakes, id: \.self) { mistake in
                    HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                        Text("–").foregroundStyle(SharpitColor.slate).accessibilityHidden(true)
                        Text(mistake)
                            .foregroundStyle(SharpitColor.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
                }
            }
        }
    }

    private func line(title: String, text: String) -> some View {
        (Text(title + " ").fontWeight(.semibold) + Text(text))
            .font(SharpitTypography.system(size: 16, weight: .regular, relativeTo: .callout))
            .foregroundStyle(SharpitColor.foreground)
            .fixedSize(horizontal: false, vertical: true)
    }
}
