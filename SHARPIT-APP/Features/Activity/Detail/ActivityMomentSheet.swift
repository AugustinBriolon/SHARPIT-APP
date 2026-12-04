import SwiftUI

/// What a session's head no longer says (the athlete's call, 2026-12-04): the head reads the day and
/// the hour, and this drawer the rest of when and where — the end, the place, the temperature, the
/// weather noted in words. Each line an SF Symbol in slate beside its name and value: data, not
/// things, so no emoji (`docs/adr/0044`, amended).
enum ActivityMomentReadout {
    struct Row: Equatable, Identifiable {
        let symbol: String
        let label: String
        let value: String
        var id: String { label }
    }

    static func rows(date: Date, durationSec: Double?, weather: V1ActivityWeather?, calendar: Calendar = .current) -> [Row] {
        var rows = [
            Row(symbol: "calendar", label: String(localized: "Jour"), value: day(date)),
            Row(symbol: "clock", label: String(localized: "Début"), value: clock(date, calendar: calendar)),
        ]
        if let durationSec, durationSec > 0 {
            rows.append(Row(
                symbol: "flag.checkered",
                label: String(localized: "Fin"),
                value: clock(date.addingTimeInterval(durationSec), calendar: calendar)
            ))
        }
        if let city = weather?.city {
            rows.append(Row(symbol: "mappin.and.ellipse", label: String(localized: "Lieu"), value: city))
        }
        if let temperature = weather?.temperature {
            rows.append(Row(
                symbol: "thermometer.medium",
                label: String(localized: "Température"),
                value: "\(Int(temperature.rounded()))\u{00A0}°C"
            ))
        }
        if let note = weather?.note, !note.isEmpty {
            rows.append(Row(symbol: "cloud.sun", label: String(localized: "Météo"), value: note))
        }
        return rows
    }

    /// Whether the drawer holds more than the head already says: the end, the place or the weather.
    static func hasMore(durationSec: Double?, weather: V1ActivityWeather?) -> Bool {
        rows(date: .now, durationSec: durationSec, weather: weather).count > 2
    }

    private static func day(_ date: Date) -> String {
        date.sharpitFormatted(.dateTime.weekday(.wide).day().month(.wide).year()).capitalizedFirst
    }

    private static func clock(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return "\(parts.hour ?? 0) h \(String(format: "%02d", parts.minute ?? 0))"
    }
}

/// The drawer itself: a titled sheet at its content's height, lines between hairlines.
struct ActivityMomentSheet: View {
    let rows: [ActivityMomentReadout.Row]
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 320

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CliniqueSheetTitle(String(localized: "Détails de la séance"))
                .padding(.bottom, 18)
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { CliniqueDivider() }
                HStack(spacing: SharpitSpacing.sm) {
                    Image(systemName: row.symbol)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(SharpitColor.slate)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    Text(row.label)
                        .font(SharpitTypography.body)
                        .foregroundStyle(SharpitColor.slate)
                    Spacer(minLength: SharpitSpacing.sm)
                    Text(row.value)
                        .font(SharpitTypography.system(size: 16, weight: .semibold, relativeTo: .callout, digits: true))
                        .foregroundStyle(SharpitColor.foreground)
                        .multilineTextAlignment(.trailing)
                }
                .padding(.vertical, 13)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .background(SharpitColor.card)
        .cliniqueSheetCross { dismiss() }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .sharpitSheet()
    }
}
