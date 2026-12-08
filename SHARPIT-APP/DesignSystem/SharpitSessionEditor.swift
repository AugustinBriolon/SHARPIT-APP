import SwiftUI

// A session's edit page is the session's own page, written in place (`docs/adr/0051`): its sport's
// tile and title at the head, the day and the hour as chips under it, the figures between hairlines,
// then what the session is made of. Shared by a planned session and a done one.

/// The head: the sport's tile — a menu of sports, its chevron badge saying it opens one — beside the
/// title typed in place, and the chips under it (day, hour, « Clé »), wrapping when they do not fit.
struct SessionEditHeader<Chips: View>: View {
    let sports: [V1ActivityType]
    @Binding var sport: V1ActivityType
    @Binding var title: String
    var onSportChange: ((V1ActivityType) -> Void)?
    @ViewBuilder let chips: () -> Chips

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Menu {
                Picker("Sport", selection: Binding(get: { sport }, set: { new in
                    if let onSportChange { onSportChange(new) } else { sport = new }
                })) {
                    ForEach(sports, id: \.self) { sport in
                        Label { Text(sport.label) } icon: { Image(sharpitSymbol: sport.symbolName) }.tag(sport)
                    }
                }
            } label: {
                CliniqueSportTile(symbol: sport.symbolName, size: 56, sport: sport)
                    .contentTransition(.symbolEffect(.replace))
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(SharpitColor.primaryForeground)
                            .frame(width: 22, height: 22)
                            .background(SharpitColor.primary, in: Circle())
                            .offset(x: 4, y: 4)
                    }
            }
            .accessibilityLabel("Sport")
            .accessibilityValue(sport.label)
            .accessibilityHint("Changer de sport")

            VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
                TextField(sport.label, text: $title, axis: .vertical)
                    .font(SharpitTypography.system(size: 22, weight: .semibold, relativeTo: .title2))
                    .tracking(-0.4)
                    .foregroundStyle(SharpitColor.foreground)
                    .lineLimit(1...3)
                    .padding(.bottom, 2)
                    .overlay(alignment: .bottom) {
                        SessionEditDashLine()
                            .stroke(SharpitColor.outline, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .frame(height: 1)
                    }
                    .accessibilityLabel("Titre")
                SharpitFlowLayout(spacing: 6) { chips() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The dashed rule under a title typed in place.
nonisolated private struct SessionEditDashLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
    }
}

/// A chip under the title: an outlined capsule with its icon and its value; dashed while empty
/// (« + Heure »), tinted when it is on (« Clé »). Icons, not emojis: a chip is a field's value,
/// and an emoji names a thing (`docs/adr/0044`, amended 2026-12-04).
struct SessionEditChip: View {
    enum Style { case value, empty, on }

    let text: String
    var symbol: String? = nil
    var style: Style = .value
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(SharpitColor.slate)
                        .accessibilityHidden(true)
                }
                Text(text)
                    .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline, digits: true))
                    .foregroundStyle(style == .empty ? SharpitColor.slate : SharpitColor.foreground)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(style == .on ? SharpitColor.pillarCoach.opacity(0.12) : SharpitColor.card, in: Capsule())
            .overlay(
                Capsule().strokeBorder(
                    style == .on ? SharpitColor.pillarCoach.opacity(0.45) : SharpitColor.outline,
                    style: StrokeStyle(lineWidth: 1, dash: style == .empty ? [4, 3] : [])
                )
            )
            .padding(.vertical, (SharpitSpacing.minimumTouchTarget - 32) / 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityAddTraits(style == .on ? .isSelected : [])
    }
}

/// A figure's label: a small SF Symbol, then the word, both in slate — the system's way of naming a
/// datum, as Fitness and Health do. Emojis stay for what is a thing (a feeling, a food).
struct SessionEditLabel: View {
    let symbol: String
    let text: String

    init(_ symbol: String, _ text: String) {
        self.symbol = symbol
        self.text = text
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .accessibilityHidden(true)
            Text(text)
        }
        .font(SharpitTypography.meta)
        .foregroundStyle(SharpitColor.slate)
    }
}

/// The duration: read big, a tap on it opens hours and minutes, − and + move it by five minutes —
/// small changes at the finger, a long session in one turn of the wheels.
struct SessionEditDurationRow: View {
    @Binding var minutes: Int?
    var range: ClosedRange<Int> = 5...600
    var fallback = 45
    @State private var isPicking = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: SharpitSpacing.xs))
            : AnyLayout(HStackLayout(alignment: .center, spacing: SharpitSpacing.sm))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                SessionEditLabel("stopwatch", String(localized: "Durée"))
                Button { isPicking = true } label: {
                    Text(minutes.map(PlannedSessionFormat.duration) ?? String(localized: "Non précisée"))
                        .font(SharpitTypography.system(size: 26, weight: .semibold, relativeTo: .title, digits: true))
                        .foregroundStyle(minutes == nil ? SharpitColor.slate : SharpitColor.foreground)
                        .contentTransition(.numericText())
                }
                .buttonStyle(.sharpitPressable)
                .accessibilityLabel("Durée")
                .accessibilityValue(minutes.map(PlannedSessionFormat.duration) ?? String(localized: "Non précisée"))
                .accessibilityHint("Choisir les heures et les minutes")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: SharpitSpacing.xs) {
                SharpitStepButton(symbol: "minus", label: String(localized: "Moins 5 minutes")) { step(by: -5) }
                SharpitStepButton(symbol: "plus", label: String(localized: "Plus 5 minutes")) { step(by: 5) }
            }
        }
        .padding(.vertical, 12)
        .sheet(isPresented: $isPicking) {
            SessionDurationPicker(minutes: Binding(get: { minutes ?? fallback }, set: { minutes = $0 }), range: range)
        }
    }

    private func step(by delta: Int) {
        let next = (minutes ?? fallback) + delta
        minutes = min(max(next, range.lowerBound), range.upperBound)
    }
}

/// Hours and minutes on two wheels, the minutes by five.
private struct SessionDurationPicker: View {
    @Binding var minutes: Int
    let range: ClosedRange<Int>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                Picker("Heures", selection: Binding(get: { minutes / 60 }, set: { set(hours: $0, minutes: minutes % 60) })) {
                    ForEach(0...(range.upperBound / 60), id: \.self) { Text(String(localized: "\($0) h")).tag($0) }
                }
                Picker("Minutes", selection: Binding(get: { minutes % 60 / 5 * 5 }, set: { set(hours: minutes / 60, minutes: $0) })) {
                    ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { Text(String(localized: "\($0) min")).tag($0) }
                }
            }
            .pickerStyle(.wheel)
            .padding(.horizontal, SharpitSpacing.pageInset)
            .navigationTitle("Durée")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
        .presentationDetents([.height(300)])
        .sharpitSheet()
    }

    private func set(hours: Int, minutes extra: Int) {
        minutes = min(max(hours * 60 + extra, range.lowerBound), range.upperBound)
    }
}

/// The day, and the hour when the session has one, picked on the system's calendar and wheels.
struct SessionEditDaySheet: View {
    @Binding var day: Date
    var range: PartialRangeThrough<Date>?
    var components: DatePickerComponents = .date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if components.contains(.date) {
                    picker.datePickerStyle(.graphical)
                } else {
                    picker.datePickerStyle(.wheel)
                }
            }
            .labelsHidden()
            .tint(SharpitColor.primary)
            .padding(.horizontal, SharpitSpacing.pageInset)
            .environment(\.locale, AppLanguage.locale)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
        .presentationDetents(components.contains(.date) ? [.medium, .large] : [.height(300)])
        .sharpitSheet()
    }

    @ViewBuilder
    private var picker: some View {
        if let range {
            DatePicker("Quand", selection: $day, in: range, displayedComponents: components)
        } else {
            DatePicker("Quand", selection: $day, displayedComponents: components)
        }
    }
}

/// A figure typed in place, in a cell of the grid: its label, the number big, its unit after it.
/// Read only and slate when the page works it out (the pace from the time and the distance).
struct SessionEditFigureField: View {
    let label: SessionEditLabel
    @Binding var text: String
    var unit: String?
    var placeholder = "—"
    var keyboard: UIKeyboardType = .decimalPad
    var isDerived = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            label
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if isDerived {
                    Text(text.isEmpty ? placeholder : text)
                        .foregroundStyle(SharpitColor.slate)
                } else {
                    TextField(placeholder, text: $text)
                        .font(SharpitTypography.system(size: 24, weight: .semibold, relativeTo: .title2, digits: true))
                        .sharpitKeyboard(keyboard)
                        .foregroundStyle(SharpitColor.foreground)
                        .fixedSize(horizontal: !text.isEmpty, vertical: false)
                }
                if let unit, !text.isEmpty {
                    Text(unit)
                        .font(SharpitTypography.system(size: 15, weight: .regular, relativeTo: .subheadline))
                        .foregroundStyle(SharpitColor.slate)
                }
            }
            .font(SharpitTypography.system(size: 24, weight: .semibold, relativeTo: .title2, digits: true))
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

/// Two cells of the figures side by side, a hairline between them and one under them, as a session's
/// figures read on its page.
struct SessionEditFigurePair<Leading: View, Trailing: View>: View {
    var showsBottomRule = true
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            leading()
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(SharpitColor.divider).frame(width: 1)
            trailing()
                .padding(.leading, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) {
            if showsBottomRule { CliniqueDivider() }
        }
    }
}
