import SwiftUI

/// What a change moves in a session: what, before, after. The after in ink, the before slate.
/// Shared by the morning's proposal and by « Ce qui a changé » once it is accepted.
struct SessionChangeTable: View {
    let rows: [V1SessionChangeRow]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { CliniqueDivider() }
                line(row)
            }
        }
    }

    private func line(_ row: V1SessionChangeRow) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm))
        return layout {
            Text(row.label)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .frame(width: typeSize.isAccessibilitySize ? nil : 64, alignment: .leading)
            Text(row.from)
                .font(SharpitTypography.meta)
                .foregroundStyle(SharpitColor.slate)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.to)
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "\(row.label) : avant \(row.from), après \(row.to)"))
    }
}

/// What the body said: each figure, the athlete's own range under it, and whether it is inside.
struct BodySignalList: View {
    let signals: [V1BodySignal]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(signals, id: \.label) { signal in
                HStack(alignment: .firstTextBaseline, spacing: SharpitSpacing.sm) {
                    Image(systemName: BodySignalReadout.symbol(signal.status))
                        .font(SharpitTypography.meta)
                        .foregroundStyle(signal.status == .good ? SharpitColor.slate : SharpitColor.foreground)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(signal.label)
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.foreground)
                        Text("Repère : \(signal.reference)")
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                    }
                    Spacer(minLength: SharpitSpacing.sm)
                    Text(signal.value)
                        .font(SharpitTypography.bodyEmphasis)
                        .foregroundStyle(SharpitColor.foreground)
                        .multilineTextAlignment(.trailing)
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(BodySignalReadout.spoken(signal))
            }
        }
    }
}

nonisolated enum BodySignalReadout {
    static func symbol(_ status: V1BodySignal.Status) -> String {
        switch status {
        case .good: "checkmark"
        case .low: "arrow.down"
        case .high: "arrow.up"
        }
    }

    static func spoken(_ signal: V1BodySignal) -> String {
        let place = signal.status == .good
            ? String(localized: "dans ton repère")
            : String(localized: "hors de ton repère")
        return String(localized: "\(signal.label) : \(signal.value), \(place), \(signal.reference)")
    }
}
