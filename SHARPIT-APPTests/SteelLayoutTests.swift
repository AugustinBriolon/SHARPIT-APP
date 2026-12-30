import Foundation
import Testing

/// Drawn to a measure of their own: the bar that folds into the system's, the pictures to share, the made-up data.
private let ownDrawing = ["SteelCoachBar", "SteelSharePage", "SteelDoneShare", "Demo"]

/// Gaps and corners come from `SharpitSpacing` and `SharpitRadius` (`Steel/CLAUDE.md`, « Gaps and corners »).
@Test func steelGapsAndCornersComeFromTheDesignSystem() throws {
    let pages = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "SHARPIT-APP/Steel")
    let files = try #require(FileManager.default.enumerator(at: pages, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }
        .filter { file in file.pathExtension == "swift" && !ownDrawing.contains { file.lastPathComponent.contains($0) } }
    #expect(files.count > 50)
    let literal = #"\.padding\(\.top, (6|8|[12][0-9]|3[0-6])\)|cornerRadius: [1-9][0-9]"#
    var offenders: [String] = []
    for file in files {
        for (index, line) in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated()
        where line.range(of: literal, options: .regularExpression) != nil && !line.contains("// aligned:") {
            offenders.append("\(file.lastPathComponent):\(index + 1)")
        }
    }
    #expect(offenders.isEmpty, "Take the value from SharpitSpacing or SharpitRadius: \(offenders)")
}
