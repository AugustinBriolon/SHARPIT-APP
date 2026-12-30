import Foundation
import Testing

/// Drawn to a measure of their own: the bar that folds into the system's, the pictures to share, the made-up data.
private let ownDrawing = ["SteelCoachBar", "SteelSharePage", "SteelDoneShare", "Demo"]

/// Where the pages of the app break a rule written as a pattern, the drawings that keep their own measure left out.
private func offenders(of literal: String, in folder: String = "SHARPIT-APP/Steel") throws -> [String] {
    let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: folder)
    let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }
        .filter { file in file.pathExtension == "swift" && !ownDrawing.contains { file.lastPathComponent.contains($0) } }
    #expect(files.count > 50)
    return try files.flatMap { file in
        try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated()
            .filter { $0.element.range(of: literal, options: .regularExpression) != nil && !$0.element.contains("// aligned:") }
            .map { "\(file.lastPathComponent):\($0.offset + 1)" }
    }
}

/// Gaps and corners come from `SharpitSpacing` and `SharpitRadius` (`Steel/CLAUDE.md`, « Gaps and corners »).
@Test func steelGapsAndCornersComeFromTheDesignSystem() throws {
    let found = try offenders(of: #"\.padding\(\.top, (6|8|[12][0-9]|3[0-6])\)|cornerRadius: [1-9][0-9]"#)
    #expect(found.isEmpty, "Take the value from SharpitSpacing or SharpitRadius: \(found)")
}

/// Six sizes of text, and a figure alone on its page from 40 up (`docs/adr/0111`).
@Test func textHasSixSizes() throws {
    let ramp = "(?!(12|14|16|19|26|34|[4-9][0-9]|1[0-9]{2})\\b)[1-9][0-9]"
    let found = try offenders(of: "(SteelType\\.(font|fixed)\\(|SharpitTypography\\.system\\(size: |(SteelSentence|GlassWord|GlassMenu|SteelAsk|SteelWhy)\\(.*size: )\(ramp)", in: "SHARPIT-APP")
    #expect(found.isEmpty, "Text is 12, 14, 16, 19, 26 or 34: \(found)")
}
