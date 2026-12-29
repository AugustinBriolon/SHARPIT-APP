import SwiftUI

/// A session that was not read ahead: the system's own wheel, and only once the wait is one.
struct SteelDonePending: View {
    @State private var isLong = false

    var body: some View {
        ProgressView()
            .controlSize(.large)
            .opacity(isLong ? 1 : 0)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical) { height, _ in height * 0.7 }
            .task {
                try? await Task.sleep(for: .milliseconds(350))
                isLong = true
            }
            .accessibilityLabel("Lecture de ta séance")
    }
}

/// How close to the plan it was, on a small ring, and what makes it so.
struct SteelScore: View {
    let score: Int
    let why: String?

    var body: some View {
        HStack(spacing: 14) {
            SteelScoreRing(score: score)
            VStack(alignment: .leading, spacing: 2) {
                Text("Conformité au plan").font(SteelType.row)
                if let why { Text(why).font(SteelType.note).foregroundStyle(SharpitColor.slate).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Conformité, \(score) sur 100")
        .accessibilityValue(why ?? "")
    }
}

/// The score alone, for a page as for a row.
struct SteelScoreRing: View {
    let score: Int
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            Circle().stroke(SharpitColor.divider, lineWidth: size / 11)
            Circle().trim(from: 0, to: Double(score) / 100).stroke(SteelColor.fill, style: StrokeStyle(lineWidth: size / 11, lineCap: .round)).rotationEffect(.degrees(-90))
            Text(verbatim: "\(score)").font(SteelType.fixed(size * 0.33, weight: .semibold))
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("Conformité \(score)")
    }
}
