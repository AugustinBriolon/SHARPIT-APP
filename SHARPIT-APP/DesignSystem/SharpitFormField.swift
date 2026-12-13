import SwiftUI
import UIKit

/// The quiet label above a field or a row of choices.
struct SharpitFieldLabel: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(SharpitTypography.meta)
            .foregroundStyle(SharpitColor.slate)
    }
}

/// The well every input sits in, in Clinique: the sheet's own white inside a hairline, no fill
/// and no shadow — the label stays outside, above. The line turns ink while the field is answered.
private struct SharpitFieldWell: ViewModifier {
    var isActive: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, SharpitSpacing.sm + 2)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: SharpitSpacing.chipRadius, style: .continuous)
                    .fill(SharpitColor.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SharpitSpacing.chipRadius, style: .continuous)
                    .strokeBorder(isActive ? SharpitColor.primary : SharpitColor.outline, lineWidth: isActive ? 1.5 : 1)
            )
            .animation(SharpitMotion.selection, value: isActive)
    }
}

extension View {
    func sharpitFieldWell(isActive: Bool = false) -> some View {
        modifier(SharpitFieldWell(isActive: isActive))
    }
}

/// A labelled text field: the label above, the text in a soft well.
struct SharpitFormField: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    @FocusState private var isFocused: Bool

    init(_ title: String, placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default) {
        self.title = title
        self.placeholder = placeholder
        _text = text
        self.keyboard = keyboard
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitFieldLabel(title)
            TextField(placeholder, text: $text)
                .font(SharpitTypography.body)
                .foregroundStyle(SharpitColor.foreground)
                .sharpitKeyboard(keyboard)
                .submitLabel(.done)
                .focused($isFocused)
                .sharpitFieldWell(isActive: isFocused)
        }
    }
}

/// One of a few, side by side in a track; the pick is a pill that slides to it.
///
/// `allowsDeselection` lets a second tap on the pick take the answer back to nil, for a
/// question the athlete may leave unanswered (what they did with a session's warm-up).
///
/// The chosen one sits under a glass thumb that follows the finger across the row, as the tab
/// bar's does (the athlete's call, 2026-12-13, `docs/adr/0060`): the one segmented control of the app.
struct SharpitSegmentedChoice<Option: Hashable>: View {
    let options: [Option]
    let label: (Option) -> String
    var symbol: (Option) -> String? = { _ in nil }
    @Binding var selection: Option?
    var allowsDeselection = false

    @Namespace private var thumb
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    var body: some View {
        // At the accessibility sizes the options stack: side by side they broke mid-word.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ForEach(options, id: \.self) { option in
                let isSelected = selection == option
                Button {
                    SharpitMotion.run(SharpitMotion.selection) {
                        selection = allowsDeselection && isSelected ? nil : option
                    }
                } label: {
                    HStack(spacing: SharpitSpacing.xxs + 2) {
                        if let symbol = symbol(option) {
                            Image(systemName: symbol)
                                .symbolVariant(isSelected ? .fill : .none)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        Text(label(option))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(isSelected ? SharpitColor.foreground : SharpitColor.slate)
                    .padding(.horizontal, SharpitSpacing.xs)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background {
                        if isSelected {
                            Color.clear
                                .sharpitGlassControl(in: Capsule(), fallback: SharpitColor.card)
                                .matchedGeometryEffect(id: "thumb", in: thumb)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityHint(allowsDeselection && isSelected ? String(localized: "Touche de nouveau pour retirer ta réponse") : "")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .simultaneousGesture(slide, isEnabled: !typeSize.isAccessibilitySize)
        .padding(4)
        // Flat under the thumb: glass cannot sample glass.
        .background(SharpitColor.tile, in: RoundedRectangle(cornerRadius: typeSize.isAccessibilitySize ? 25 : 100, style: .continuous))
    }

    /// The finger dragged along the row takes the thumb with it, option by option.
    private var slide: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard width > 0, !options.isEmpty else { return }
                let index = min(max(Int(value.location.x / (width / CGFloat(options.count))), 0), options.count - 1)
                guard selection != options[index] else { return }
                SharpitMotion.run(SharpitMotion.selection) { selection = options[index] }
            }
    }
}

/// A value picked on a ruler: the figure large above, the ruler scrolled under a fixed needle,
/// settling on each unit with a tick of haptic — a tape measure rather than a menu.
///
/// A value left unanswered stays nil: the ruler starts at `resting` but records nothing until
/// the athlete touches it — a drag, or a tap on the figure, which turns it into a number field.
struct SharpitRulerPicker: View {
    @Binding var value: Int?
    let range: ClosedRange<Int>
    let unit: String
    /// Where the ruler rests before anything is picked.
    let resting: Int
    var majorEvery = 10

    /// Drives the scroll (where the ruler rests, an accessibility step).
    @State private var position: Int?
    /// Under the needle, read from the scroll's own geometry: the id a paging scroll reports
    /// lagged a unit behind the needle once it settled.
    @State private var centred: Int?
    @State private var isTouched = false
    @State private var isTyping = false
    @State private var typed = ""
    @FocusState private var isFocused: Bool

    /// Distance between two units on the ruler.
    private let pitch: CGFloat = 10

    var body: some View {
        VStack(spacing: SharpitSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if isTyping {
                    // Typed where it is read: the figure itself becomes the field, the old one
                    // its placeholder (the athlete's call, 2026-12-13 — no window over the page).
                    TextField(String(value ?? resting), text: $typed)
                        .sharpitKeyboard(.numberPad)
                        .focused($isFocused)
                        .font(SharpitTypography.heroScore)
                        .foregroundStyle(SharpitColor.foreground)
                        .multilineTextAlignment(.trailing)
                        .fixedSize()
                        .onAppear { isFocused = true }
                        .onChange(of: typed) { _, text in read(text) }
                        .onChange(of: isFocused) { _, focused in
                            if !focused { isTyping = false }
                        }
                } else {
                    // Unanswered, the resting value shows faded: a figure, not a dash, so the
                    // ruler reads before it is touched.
                    Text(String(value ?? resting))
                        .font(SharpitTypography.heroScore)
                        .tracking(SharpitTypography.heroScoreTracking)
                        .foregroundStyle(value == nil ? SharpitColor.slate.opacity(0.45) : SharpitColor.foreground)
                        .contentTransition(.numericText(value: Double(value ?? resting)))
                        .animation(SharpitMotion.selection, value: value)
                }
                Text(unit)
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.slate)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !isTyping else { return }
                typed = ""
                isTyping = true
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    if isFocused {
                        Spacer()
                        Button("OK") { isFocused = false }
                    }
                }
            }

            GeometryReader { proxy in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(Array(range), id: \.self) { mark in
                            tick(mark).frame(width: pitch).id(mark)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, max(0, proxy.size.width / 2 - pitch / 2), for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $position, anchor: .center)
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting {
                        isTouched = true
                        isFocused = false
                        SharpitHaptics.prepare()
                    } else if phase == .idle, isTouched, value == nil, let centred {
                        // Touched and let go where it rested: that is an answer too.
                        value = centred
                    }
                }
                .onScrollGeometryChange(for: Int.self) { geometry in
                    let offset = geometry.contentOffset.x + geometry.contentInsets.leading
                    let index = Int((offset / pitch).rounded())
                    return min(max(range.lowerBound + index, range.lowerBound), range.upperBound)
                } action: { _, mark in
                    centred = mark
                }
                .mask(
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .overlay(alignment: .top) {
                    Capsule()
                        .fill(SharpitColor.primary)
                        .frame(width: 3, height: 40)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 64)
        }
        .onAppear { position = value ?? resting }
        .onChange(of: centred) { _, mark in
            guard isTouched, let mark, mark != value else { return }
            value = mark
            // One notch per unit, a firmer one on the tens.
            SharpitHaptics.play(.notch(major: mark % majorEvery == 0))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(value.map { "\($0) \(unit)" } ?? String(localized: "Non renseigné"))
        .accessibilityAdjustableAction { direction in
            let current = value ?? resting
            let next = direction == .increment ? current + 1 : current - 1
            guard range.contains(next) else { return }
            value = next
            position = next
        }
    }

    /// Each digit typed moves the ruler as soon as the figure is one it holds; the last digit
    /// the range allows closes the keyboard.
    private func read(_ text: String) {
        let digits = String(text.filter(\.isNumber).prefix(String(range.upperBound).count))
        if digits != text { typed = digits }
        guard let number = Int(digits) else { return }
        if range.contains(number) {
            isTouched = true
            value = number
            SharpitMotion.run(SharpitMotion.selection) { position = number }
        }
        if digits.count == String(range.upperBound).count { isFocused = false }
    }

    private func tick(_ mark: Int) -> some View {
        let isMajor = mark % majorEvery == 0
        let isHalf = !isMajor && mark % (majorEvery / 2) == 0
        return VStack(spacing: 0) {
            Capsule()
                .fill(isMajor ? SharpitColor.foreground.opacity(0.55) : SharpitColor.slate.opacity(isHalf ? 0.45 : 0.28))
                .frame(width: isMajor ? 2 : 1.5, height: isMajor ? 30 : (isHalf ? 22 : 14))
            Spacer(minLength: 0)
        }
        .frame(height: 64)
        .overlay(alignment: .bottom) {
            if isMajor {
                Text("\(mark)")
                    .font(SharpitTypography.meta.monospacedDigit())
                    .foregroundStyle(SharpitColor.slate)
                    .fixedSize()
            }
        }
    }
}

/// A value picked on a wheel: three rows in a well, the one between the two ink lines large,
/// its neighbours faded, the unit at the line's end — a scale's dial, where the ruler is a tape
/// measure (the weight's mock-up, validated 2026-12-13). A notch per unit under the finger, a
/// firmer one on the tens; a tap on the figure types it in place. Nil until touched.
struct SharpitWheelPicker: View {
    @Binding var value: Int?
    let range: ClosedRange<Int>
    let unit: String
    /// Where the wheel rests before anything is picked.
    let resting: Int

    @State private var position: Int?
    /// Between the lines, read from the scroll's own geometry (see `SharpitRulerPicker`).
    @State private var centred: Int?
    @State private var isTouched = false
    @State private var isTyping = false
    @State private var typed = ""
    @FocusState private var isFocused: Bool

    /// A row's height, and the band's.
    private let pitch: CGFloat = 56

    private var shown: Int { centred ?? value ?? resting }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SharpitTokens.cardShapeRadius, style: .continuous)
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                ForEach(Array(range), id: \.self) { mark in
                    row(mark).frame(height: pitch).id(mark)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .contentMargins(.vertical, pitch, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $position, anchor: .center)
        .onScrollPhaseChange { _, phase in
            if phase == .interacting {
                isTouched = true
                isFocused = false
                SharpitHaptics.prepare()
            } else if phase == .idle, isTouched, value == nil, let centred {
                value = centred
            }
        }
        .onScrollGeometryChange(for: Int.self) { geometry in
            let offset = geometry.contentOffset.y + geometry.contentInsets.top
            let index = Int((offset / pitch).rounded())
            return min(max(range.lowerBound + index, range.lowerBound), range.upperBound)
        } action: { _, mark in
            centred = mark
        }
        .frame(height: pitch * 3)
        .mask(
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3),
                        .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .overlay { band }
        .background(SharpitColor.card, in: shape)
        .overlay(shape.strokeBorder(SharpitColor.outline, lineWidth: 1))
        .onAppear { position = value ?? resting }
        .onChange(of: centred) { _, mark in
            guard isTouched, let mark, mark != value else { return }
            value = mark
            SharpitHaptics.play(.notch(major: mark % 10 == 0))
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if isFocused {
                    Spacer()
                    Button("OK") { isFocused = false }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(value.map { "\($0) \(unit)" } ?? String(localized: "Non renseigné"))
        .accessibilityAdjustableAction { direction in
            let next = (value ?? resting) + (direction == .increment ? 1 : -1)
            guard range.contains(next) else { return }
            value = next
            position = next
        }
    }

    /// The two ink lines, the unit at their end, and the field while a figure is typed.
    private var band: some View {
        ZStack {
            VStack(spacing: 0) {
                Rectangle().fill(SharpitColor.foreground).frame(height: 1.5)
                Spacer(minLength: 0)
                Rectangle().fill(SharpitColor.foreground).frame(height: 1.5)
            }
            .allowsHitTesting(false)
            Text(unit)
                .font(SharpitTypography.bodyEmphasis)
                .foregroundStyle(SharpitColor.slate)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .allowsHitTesting(false)
            if isTyping {
                TextField(String(shown), text: $typed)
                    .sharpitKeyboard(.numberPad)
                    .focused($isFocused)
                    .font(SharpitTypography.system(size: 40, weight: .semibold, relativeTo: .largeTitle, digits: true))
                    .foregroundStyle(SharpitColor.foreground)
                    .multilineTextAlignment(.center)
                    .onAppear { isFocused = true }
                    .onChange(of: typed) { _, text in read(text) }
                    .onChange(of: isFocused) { _, focused in
                        if !focused { isTyping = false }
                    }
            }
        }
        .frame(height: pitch)
        .padding(.horizontal, SharpitSpacing.md)
    }

    private func row(_ mark: Int) -> some View {
        let distance = abs(mark - shown)
        return Text(String(mark))
            .font(SharpitTypography.system(size: 40, weight: distance == 0 ? .semibold : .regular, relativeTo: .largeTitle, digits: true))
            .foregroundStyle(distance == 0 && value != nil ? SharpitColor.foreground : SharpitColor.slate)
            .opacity(distance == 0 ? (isTyping ? 0 : (value == nil ? 0.45 : 1)) : (distance == 1 ? 0.6 : 0.3))
            .scaleEffect(distance == 0 ? 1 : 0.55)
            .animation(SharpitMotion.selection, value: distance == 0)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .onTapGesture {
                if distance == 0 {
                    typed = ""
                    isTyping = true
                } else {
                    isTouched = true
                    SharpitMotion.run(SharpitMotion.selection) { position = mark }
                }
            }
    }

    /// Each digit typed turns the wheel as soon as the figure is one it holds; the last digit
    /// the range allows closes the keyboard.
    private func read(_ text: String) {
        let digits = String(text.filter(\.isNumber).prefix(String(range.upperBound).count))
        if digits != text { typed = digits }
        guard let number = Int(digits) else { return }
        if range.contains(number) {
            isTouched = true
            value = number
            position = number
        }
        if digits.count == String(range.upperBound).count { isFocused = false }
    }
}

/// A labelled menu select in the same well as text / date fields — tap opens a native menu.
struct SharpitSelectField<Value: Hashable>: View {
    let title: String
    let placeholder: String
    @Binding var selection: Value?
    let options: [(value: Value, label: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitFieldLabel(title)
            Menu {
                ForEach(options, id: \.value) { option in
                    Button(option.label) {
                        selection = option.value
                    }
                }
            } label: {
                HStack {
                    Text(selectedLabel ?? placeholder)
                        .font(SharpitTypography.body)
                        .foregroundStyle(selectedLabel == nil ? SharpitColor.slate : SharpitColor.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(SharpitTypography.label)
                        .foregroundStyle(SharpitColor.slate)
                }
                .contentShape(.rect)
                .sharpitFieldWell()
            }
        }
    }

    private var selectedLabel: String? {
        guard let selection else { return nil }
        return options.first(where: { $0.value == selection })?.label
    }
}

/// A date in a field well, with what it means beside it (an age). A tap opens the wheel in a
/// short sheet: in place it grew the page into a scroll, and the app's tint coloured its band.
struct SharpitDateField: View {
    let title: String
    @Binding var date: Date?
    let range: ClosedRange<Date>
    /// Where the wheel opens when nothing is picked yet.
    let resting: Date
    /// What the date means, shown beside it — « 30 ans ».
    var caption: (Date) -> String? = { _ in nil }

    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: SharpitSpacing.xs) {
            SharpitFieldLabel(title)
            Button {
                isOpen = true
            } label: {
                HStack {
                    Text(date.map { $0.sharpitFormatted(.dateTime.day().month(.wide).year()) } ?? String(localized: "Choisir"))
                        .font(SharpitTypography.body)
                        .foregroundStyle(date == nil ? SharpitColor.slate : SharpitColor.foreground)
                    Spacer()
                    if let date, let caption = caption(date) {
                        Text(caption)
                            .font(SharpitTypography.meta)
                            .foregroundStyle(SharpitColor.slate)
                    }
                    Image(systemName: "calendar")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(SharpitColor.slate)
                }
                .contentShape(.rect)
                .sharpitFieldWell(isActive: isOpen)
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $isOpen) {
            VStack(spacing: SharpitSpacing.sm) {
                HStack {
                    Text(title)
                        .font(SharpitTypography.sectionTitle)
                        .foregroundStyle(SharpitColor.foreground)
                    Spacer()
                    Button("OK") {
                        if date == nil { date = resting }
                        isOpen = false
                    }
                    .font(SharpitTypography.bodyEmphasis)
                    .foregroundStyle(SharpitColor.foreground)
                }
                DatePicker(title, selection: dateBinding, in: range, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    // Neutral: the band is the system's, not the brand's green.
                    .tint(SharpitColor.foreground)
                    .environment(\.locale, AppLanguage.locale)
            }
            .padding(SharpitSpacing.pageInset)
            .presentationDetents([.height(320)])
            .presentationDragIndicator(.visible)
            .sharpitSheet()
        }
    }

    private var dateBinding: Binding<Date> {
        Binding(get: { date ?? resting }, set: { date = $0 })
    }
}

/// A round − or + on an ink plate: one step, with the notch under the finger.
struct SharpitStepButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button {
            SharpitMotion.run(SharpitMotion.selection, action)
            SharpitHaptics.play(.notch(major: false))
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(SharpitColor.foreground)
                .frame(width: SharpitSpacing.minimumTouchTarget, height: SharpitSpacing.minimumTouchTarget)
                .background(SharpitColor.tile, in: Circle())
        }
        .buttonStyle(.sharpitPressable)
        .accessibilityLabel(label)
    }
}
