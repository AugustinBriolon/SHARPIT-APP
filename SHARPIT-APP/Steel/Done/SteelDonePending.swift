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
            ZStack {
                Circle().stroke(SharpitColor.divider, lineWidth: 5)
                Circle().trim(from: 0, to: Double(score) / 100).stroke(SteelColor.fill, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                Text(verbatim: "\(score)").font(SteelType.fixed(18, weight: .semibold))
            }
            .frame(width: 56, height: 56)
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
